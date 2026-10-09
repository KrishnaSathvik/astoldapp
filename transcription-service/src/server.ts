import Fastify, { type FastifyInstance, type FastifyRequest } from 'fastify';
import multipart from '@fastify/multipart';
import type { Config } from './config.js';
import { loggerOptions } from './observability/logger.js';
import { healthRoutes } from './routes/health.js';
import { appAttestRoutes } from './routes/appAttest.js';
import { transcribeRoutes } from './routes/transcribe.js';
import { makeVerifier, type AttestationVerifier } from './security/attestation.js';
import { makeAttestedKeyStore } from './security/attestedKeyStore.js';
import { ipLimiterKey, makeClientIpResolver, type ClientIpOrigin } from './security/clientIp.js';
import { makeDailyVoiceBudget, type DailyVoiceBudget } from './security/dailyBudget.js';
import {
  InMemoryRateLimiter,
  PER_IP_WINDOW_MS,
  type RateLimiter,
} from './security/rateLimit.js';
import { makeVoiceUsageStore, type VoiceUsageStore } from './security/voiceUsage.js';
import { macRoutes } from './routes/mac.js';
import { ChallengeStore } from './security/attestation.js';
import { SqliteDailyVoiceBudget, MemoryDailyVoiceBudget } from './security/dailyBudget.js';
import {
  loadAppleRootCertificates,
  makeAppTransactionVerifier,
  parseMacAppIdentities,
} from './security/mac/appIdentity.js';
import { AppleAppStatusSource, NoStatusSource } from './security/mac/appStatus.js';
import { MacAuthService } from './security/mac/macAuth.js';
import { SqliteMacRegistry } from './security/mac/macRegistry.js';
import { FakeTranscriptionProvider } from './services/fakeTranscription.js';
import { OpenAITranscriptionProvider } from './services/openaiTranscription.js';
import type { TranscriptionProvider } from './services/transcription.js';

declare module 'fastify' {
  interface FastifyRequest {
    /**
     * The per-IP limiter key for this request: the trusted client address (src/security/clientIp.ts),
     * IPv6 collapsed to its /64. In-memory limiter input only — never log it (RULES.md §3).
     */
    clientIpKey: string;
  }
}

/** How often (at most) each client-IP fallback reason is logged. Keeps a misconfiguration loud but
 *  bounded instead of one warning per request. */
const CLIENT_IP_FALLBACK_LOG_INTERVAL_MS = 60_000;

export interface Deps {
  config: Config;
  provider: TranscriptionProvider;
  verifier: AttestationVerifier;
  /** Transcription limiter keyed on `identity|ip`. */
  limiter: RateLimiter;
  /**
   * Per-IP limiters, each its own instance so one endpoint's traffic never spends another's budget
   * (hardening A3/A6). Injected rather than built in the route so tests can control them.
   */
  challengeLimiter: RateLimiter;
  registerLimiter: RateLimiter;
  transcribeIpLimiter: RateLimiter;
  usage: VoiceUsageStore;
  /** Relay-wide daily voice budget (hardening A5). Checked before the monthly allowance. */
  dailyBudget: DailyVoiceBudget;
  /** Mac voice (M4.2). Absent unless `MAC_VOICE_ENABLED=true`. */
  macAuth?: MacAuthService | undefined;
  macDailyBudget?: DailyVoiceBudget | undefined;
  /**
   * Where log records are written. Exists so tests can assert what the relay actually logs, while
   * still going through the configured serializers and redaction — a seam that replaced the logger
   * wholesale would quietly disable the metadata-only guarantee it is meant to verify (RULES.md §3).
   */
  logDestination?: NodeJS.WritableStream;
}

/** Wire default dependencies from config: real provider only when a key is present. */
export function makeDefaultDeps(config: Config): Deps {
  const provider: TranscriptionProvider = config.OPENAI_API_KEY
    ? new OpenAITranscriptionProvider(
        config.OPENAI_API_KEY,
        config.TRANSCRIBE_MODEL,
        config.TRANSCRIBE_PROMPT_VARIANT,
      )
    : new FakeTranscriptionProvider();

  return {
    config,
    provider,
    verifier: makeVerifier(
      config.APP_ATTEST_REQUIRED,
      config.APP_ATTEST_APP_ID,
      config.APP_ATTEST_PRODUCTION,
      makeAttestedKeyStore(config),
      config.CHALLENGE_STORE_MAX,
    ),
    limiter: new InMemoryRateLimiter(
      config.RATE_LIMIT_MAX,
      config.RATE_LIMIT_WINDOW_SECONDS * 1000,
      Date.now,
      config.RATE_LIMIT_MAX_KEYS,
    ),
    ...makePerIpLimiters(config),
    usage: makeVoiceUsageStore(config),
    dailyBudget: makeDailyVoiceBudget(config),
    ...makeMacDeps(config),
  };
}

const DAY_MS = 24 * 60 * 60 * 1000;

/**
 * Mac access wiring (docs/m4.0-mac-voice-security.md). Nothing is built while Mac voice is off, so the
 * iPhone relay behaves exactly as the hardening release when `MAC_VOICE_ENABLED=false`.
 */
export function makeMacDeps(config: Config): Pick<Deps, 'macAuth' | 'macDailyBudget'> {
  if (!config.MAC_VOICE_ENABLED) return {};
  const dbPath = config.APP_ATTEST_DB_PATH ?? ':memory:';
  const identities = parseMacAppIdentities(config.MAC_APP_IDENTITIES);
  const roots = identities.length > 0 ? loadAppleRootCertificates(config.MAC_APPLE_ROOT_CERTS.split(',')) : [];
  const iapConfigured = Boolean(config.APPLE_IAP_KEY_PATH);
  const status =
    iapConfigured && identities.length > 0
      ? new AppleAppStatusSource({
          privateKeyPath: config.APPLE_IAP_KEY_PATH!,
          keyId: config.APPLE_IAP_KEY_ID!,
          issuerId: config.APPLE_IAP_ISSUER_ID!,
          bundleId: config.APPLE_IAP_BUNDLE_ID!,
          rootCertificates: roots,
          appAppleId: identities[0]!.appAppleId,
        })
      : new NoStatusSource();
  const macAuth = new MacAuthService(
    makeAppTransactionVerifier({
      nodeEnv: config.NODE_ENV,
      identities,
      rootCertificates: roots,
      enableOnlineChecks: config.MAC_ONLINE_CERT_CHECKS,
      acceptDevelopmentIdentity: config.MAC_DEV_ACCEPT_UNSIGNED,
    }),
    status,
    new SqliteMacRegistry(dbPath, {
      maxActiveKeys: config.MAC_KEYS_PER_ACCOUNT,
      maxPerDay: config.MAC_ENROLL_PER_DAY,
      maxPer30Days: config.MAC_ENROLL_PER_30D,
      idleMs: config.MAC_KEY_IDLE_DAYS * DAY_MS,
    }),
    new ChallengeStore(300, config.CHALLENGE_STORE_MAX),
    {
      // Only reachable outside production without a pepper (loadConfig requires one there).
      pepper: config.MAC_ID_PEPPER ?? 'development-only-pepper-not-for-production',
      reverifyAfterMs: config.MAC_REVERIFY_DAYS * DAY_MS,
      statusGraceMs: config.MAC_STATUS_GRACE_DAYS * DAY_MS,
      onlineChecks: iapConfigured,
    },
  );
  const macDailyBudget = config.APP_ATTEST_DB_PATH
    ? new SqliteDailyVoiceBudget(config.APP_ATTEST_DB_PATH, config.MAC_DAILY_VOICE_SECONDS, 'mac_daily_budget')
    : new MemoryDailyVoiceBudget(config.MAC_DAILY_VOICE_SECONDS);
  return { macAuth, macDailyBudget };
}

/** The three per-IP limiters, sized from config. Exported so the test helper builds the same ones. */
export function makePerIpLimiters(
  config: Config,
): Pick<Deps, 'challengeLimiter' | 'registerLimiter' | 'transcribeIpLimiter'> {
  const perIp = (max: number) =>
    new InMemoryRateLimiter(max, PER_IP_WINDOW_MS, Date.now, config.RATE_LIMIT_MAX_KEYS);
  return {
    challengeLimiter: perIp(config.CHALLENGE_RATE_PER_IP),
    registerLimiter: perIp(config.REGISTER_RATE_PER_IP),
    transcribeIpLimiter: perIp(config.TRANSCRIBE_RATE_PER_IP),
  };
}

export async function buildServer(deps: Deps): Promise<FastifyInstance> {
  const app = Fastify({
    logger: loggerOptions(deps.config.NODE_ENV, deps.logDestination),
    bodyLimit: deps.config.MAX_AUDIO_BYTES + 1_048_576, // audio + small multipart overhead
    // No `trustProxy`: req.ip stays the TCP peer. The client address the limiters use comes from
    // req.clientIpKey, resolved below with the peer checked before any header is believed.
  });

  // Resolve the client address once per request, before the handler, so every per-IP limiter sees
  // the same value. Fallbacks are logged as a reason and nothing else — never the address.
  const resolveClientIp = makeClientIpResolver(
    deps.config.CLIENT_IP_SOURCE,
    deps.config.TRUSTED_PROXY_CIDRS,
  );
  const lastFallbackLog = new Map<ClientIpOrigin, number>();
  app.decorateRequest('clientIpKey', '');
  const resolveHook = async (req: FastifyRequest) => {
    const { ip, origin } = resolveClientIp(req.raw);
    req.clientIpKey = ipLimiterKey(ip);
    if (origin === 'untrusted_peer' || origin === 'malformed_header') {
      const now = Date.now();
      const last = lastFallbackLog.get(origin) ?? 0;
      if (now - last >= CLIENT_IP_FALLBACK_LOG_INTERVAL_MS) {
        lastFallbackLog.set(origin, now);
        req.log.warn({ reason: origin }, 'client ip fell back to socket peer');
      }
    }
  };

  await app.register(multipart, {
    limits: { fileSize: deps.config.MAX_AUDIO_BYTES, files: 1, fields: 4 },
  });

  // /health stays outside the hook: Fly's health checker is not the edge proxy, and resolving (and
  // warning about) its address every 30 s would bury the one fallback signal that matters.
  await app.register(healthRoutes);
  await app.register(async (limited) => {
    limited.addHook('onRequest', resolveHook);
    await limited.register(async (scoped) => appAttestRoutes(scoped, deps));
    await limited.register(async (scoped) => transcribeRoutes(scoped, deps));
    const { macAuth } = deps;
    if (macAuth) {
      await limited.register(async (scoped) => macRoutes(scoped, { ...deps, macAuth }));
    }
  });

  return app;
}

import Fastify, { type FastifyInstance } from 'fastify';
import multipart from '@fastify/multipart';
import type { Config } from './config.js';
import { loggerOptions } from './observability/logger.js';
import { healthRoutes } from './routes/health.js';
import { appAttestRoutes } from './routes/appAttest.js';
import { transcribeRoutes } from './routes/transcribe.js';
import { makeVerifier, type AttestationVerifier } from './security/attestation.js';
import { makeAttestedKeyStore } from './security/attestedKeyStore.js';
import { makeDailyVoiceBudget, type DailyVoiceBudget } from './security/dailyBudget.js';
import {
  InMemoryRateLimiter,
  PER_IP_WINDOW_MS,
  type RateLimiter,
} from './security/rateLimit.js';
import { makeVoiceUsageStore, type VoiceUsageStore } from './security/voiceUsage.js';
import { FakeTranscriptionProvider } from './services/fakeTranscription.js';
import { OpenAITranscriptionProvider } from './services/openaiTranscription.js';
import type { TranscriptionProvider } from './services/transcription.js';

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
  };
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
    // Hop count, never `true`: trusting every X-Forwarded-For entry would let any client pick its own
    // address and walk straight past the per-IP limits. 0 (the default) keeps the socket peer.
    ...(deps.config.TRUST_PROXY_HOPS > 0 ? { trustProxy: deps.config.TRUST_PROXY_HOPS } : {}),
  });

  await app.register(multipart, {
    limits: { fileSize: deps.config.MAX_AUDIO_BYTES, files: 1, fields: 4 },
  });

  await app.register(healthRoutes);
  await app.register(async (scoped) => appAttestRoutes(scoped, deps));
  await app.register(async (scoped) => transcribeRoutes(scoped, deps));

  return app;
}

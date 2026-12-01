import { z } from 'zod';
import { parseCidrList } from './security/clientIp.js';
import { parseMacAppIdentities } from './security/mac/appIdentity.js';

const schema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().int().positive().default(8787),
  OPENAI_API_KEY: z.string().optional(),
  // gpt-4o-transcribe was deprecated 2026-08-26 (shutdown 2027-02-26). Production default
  // moved to gpt-transcribe on 2026-11-26 without waiting on compareArms (RULES.md §2).
  // A later corpus run can still compare arms; it does not hold this default.
  TRANSCRIBE_MODEL: z.string().default('gpt-transcribe'),
  // Benchmark arm selector for the transcription instruction; see src/prompt.ts.
  TRANSCRIBE_PROMPT_VARIANT: z.string().default('punctuated'),
  MAX_AUDIO_BYTES: z.coerce.number().int().positive().default(26_214_400),
  MAX_DURATION_SECONDS: z.coerce.number().int().positive().default(300),
  RATE_LIMIT_MAX: z.coerce.number().int().positive().default(20),
  RATE_LIMIT_WINDOW_SECONDS: z.coerce.number().int().positive().default(60),
  // Monthly fair-use allowance per attested install, in seconds (60 minutes). A *soft* ceiling and a
  // different control from the two above: the rate limit stops bursts, MAX_DURATION_SECONDS stops one
  // runaway request, and this stops sustained spend over a month. Do not trade one against another
  // (RULES.md §3, docs/04-voice-transcription.md §14).
  MONTHLY_VOICE_SECONDS: z.coerce.number().int().positive().default(3600),
  // Global (relay-wide) daily voice budget, in measured audio seconds per UTC day. 180000 = 50 h.
  // PENDING OWNER APPROVAL — the value is a placeholder until the owner signs off on a daily spend.
  // This is an *estimated provider-spend* control derived from the durations the relay measured
  // before each paid call; it is NOT an absolute ceiling on the infrastructure bill (Fly, egress,
  // provider-side rounding and pricing changes all sit outside it). Soft, like the monthly one:
  // being under the budget admits the recording whole. See src/security/dailyBudget.ts.
  GLOBAL_DAILY_VOICE_SECONDS: z.coerce.number().int().positive().default(180_000),
  // Per-IP request ceilings (per minute) for the endpoints a client can reach *before* it holds an
  // attested key, plus an IP ceiling on transcription so rotating attested identities from one
  // address is still bounded. Separate from RATE_LIMIT_MAX, which keys on identity|ip (RULES.md §3).
  CHALLENGE_RATE_PER_IP: z.coerce.number().int().positive().default(30),
  REGISTER_RATE_PER_IP: z.coerce.number().int().positive().default(5),
  TRANSCRIBE_RATE_PER_IP: z.coerce.number().int().positive().default(30),
  // Hard cap on keys any one in-memory rate limiter tracks. At the cap a *new* key is refused (fail
  // closed) rather than evicting a live window — eviction would hand an attacker a reset button.
  RATE_LIMIT_MAX_KEYS: z.coerce.number().int().positive().default(50_000),
  // Hard cap on outstanding (unexpired) App Attest challenges. At the cap, after sweeping expired
  // ones, /v1/app-attest/challenge answers 503 `challenge_capacity` instead of growing the map.
  CHALLENGE_STORE_MAX: z.coerce.number().int().positive().default(10_000),
  // Where the per-IP limiters get the client address (src/security/clientIp.ts).
  //   socket — the TCP peer, headers ignored. Default; correct anywhere that is not behind Fly.
  //   fly    — Fly's `Fly-Client-IP`, but only when the TCP peer is inside TRUSTED_PROXY_CIDRS;
  //            otherwise the TCP peer. X-Forwarded-For is never read in either mode.
  // Behind Fly, `socket` makes every user share the proxy's address, so the per-IP limits become
  // relay-wide; loadConfig refuses that combination in production on Fly.
  CLIENT_IP_SOURCE: z.enum(['socket', 'fly']).default('socket'),
  // Socket peers allowed to assert `Fly-Client-IP`. Default from Fly staff's statement that the
  // proxy binds its outbound connections to the app to 172.16.x.x (HARDENING-ROLLOUT.md §Evidence).
  // Unconfirmed on this app until the staging probe — see HARDENING-ROLLOUT.md.
  TRUSTED_PROXY_CIDRS: z.string().default('172.16.0.0/16'),
  APP_ATTEST_REQUIRED: z
    .enum(['true', 'false'])
    .default('false')
    .transform((v) => v === 'true'),
  // "TEAMID.bundleId", e.g. "ABCDE12345.com.astold.app" — required when App Attest is enabled.
  APP_ATTEST_APP_ID: z.string().optional(),
  // Require the production AAGUID ("appattest"); dev builds use "appattestdevelop".
  APP_ATTEST_PRODUCTION: z
    .enum(['true', 'false'])
    .default('false')
    .transform((v) => v === 'true'),
  // File backing the attested-key registry. Must sit on a mounted volume: the assertion counter
  // only defends against replay if it survives restarts and deploys (RULES.md §3).
  APP_ATTEST_DB_PATH: z.string().optional(),
  // Deliberate, visible opt-out for a production relay that is knowingly left unprotected
  // (the pre-launch staging deploy). Never set this on a build real users can reach.
  APP_ATTEST_ALLOW_UNPROTECTED: z
    .enum(['true', 'false'])
    .default('false')
    .transform((v) => v === 'true'),

  // ---- Mac voice (docs/m4.0-mac-voice-security.md). Off unless explicitly enabled. ----
  MAC_VOICE_ENABLED: bool(),
  // `production` (the live relay) or `beta` (a TestFlight window that may accept Sandbox).
  RELAY_ROLE: z.enum(['production', 'beta']).default('production'),
  // Allowlist `Environment:bundleId:appAppleId,…` — Production/Sandbox only (appIdentity.ts).
  MAC_APP_IDENTITIES: z.string().optional(),
  MAC_APPLE_ROOT_CERTS: z.string().default('certs/AppleRootCA-G3.cer'),
  // OCSP revocation checks on Apple's signing chain. Off only for tests against the test root.
  MAC_ONLINE_CERT_CHECKS: bool('true'),
  // Local development only: accept `dev-identity:` tokens from dev-signed builds that cannot obtain
  // an AppTransaction. loadConfig refuses it in production; makeAppTransactionVerifier re-checks.
  MAC_DEV_ACCEPT_UNSIGNED: bool(),
  // Secret. Keys the account HMAC; never the raw appTransactionID (RULES.md §3).
  MAC_ID_PEPPER: z.string().optional(),
  MAC_KEYS_PER_ACCOUNT: z.coerce.number().int().positive().default(5),
  MAC_ENROLL_PER_DAY: z.coerce.number().int().positive().default(2),
  MAC_ENROLL_PER_30D: z.coerce.number().int().positive().default(6),
  MAC_KEY_IDLE_DAYS: z.coerce.number().int().positive().default(30),
  MAC_REVERIFY_DAYS: z.coerce.number().int().positive().default(7),
  MAC_STATUS_GRACE_DAYS: z.coerce.number().int().positive().default(14),
  // Approved 2026-10-09: 10 h/day for Mac beneath the 50 h/day global budget. Adjustable here,
  // without rebuilding either app. Estimated provider spend, not a bill ceiling.
  MAC_DAILY_VOICE_SECONDS: z.coerce.number().int().positive().default(36_000),
  // App Store Server API **In-App Purchase key** (Users and Access → Integrations → In-App Purchase).
  // All four or none. The key file lives in the secret store / mounted secret, never in the image.
  APPLE_IAP_KEY_PATH: z.string().optional(),
  APPLE_IAP_KEY_ID: z.string().optional(),
  APPLE_IAP_ISSUER_ID: z.string().optional(),
  APPLE_IAP_BUNDLE_ID: z.string().optional(),
});

function bool(defaultValue: 'true' | 'false' = 'false') {
  return z
    .enum(['true', 'false'])
    .default(defaultValue)
    .transform((v) => v === 'true');
}

export type Config = z.infer<typeof schema>;

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  // TRUST_PROXY_HOPS was removed: Fastify's numeric trustProxy trusts X-Forwarded-For by position
  // without checking the socket peer, and Fly appends to client-supplied XFF. Refuse to boot with it
  // set rather than silently dropping it, so a stale fly.toml cannot look like it still applies.
  if (env.TRUST_PROXY_HOPS !== undefined) {
    throw new Error(
      'TRUST_PROXY_HOPS is no longer supported (hop-count trust cannot validate the peer). ' +
        'Remove it and set CLIENT_IP_SOURCE=fly (with TRUSTED_PROXY_CIDRS) behind Fly.',
    );
  }

  const parsed = schema.parse(env);

  // Fail at boot on a malformed trust list, in every mode.
  parseCidrList(parsed.TRUSTED_PROXY_CIDRS);

  // On Fly every request's socket peer is the proxy. `socket` mode there collapses every user onto
  // one key and turns the per-IP ceilings into relay-wide ones (30 challenges/min for the world).
  // FLY_APP_NAME is set by the Fly runtime on every Machine.
  if (parsed.NODE_ENV === 'production' && env.FLY_APP_NAME && parsed.CLIENT_IP_SOURCE !== 'fly') {
    throw new Error(
      'Running on Fly (FLY_APP_NAME is set) with CLIENT_IP_SOURCE=socket would make every per-IP ' +
        'limit relay-wide. Set CLIENT_IP_SOURCE=fly.',
    );
  }

  // Safety rail: a production relay must not run without attestation. Transcription costs real
  // money per request, so an open endpoint is a standing bill for anyone who finds the URL. The
  // opt-out exists for the pre-launch staging deploy and has to be typed out on purpose.
  if (
    parsed.NODE_ENV === 'production' &&
    !parsed.APP_ATTEST_REQUIRED &&
    !parsed.APP_ATTEST_ALLOW_UNPROTECTED
  ) {
    throw new Error(
      'APP_ATTEST_REQUIRED=false in production leaves the transcription endpoint open. ' +
        'Set APP_ATTEST_REQUIRED=true, or APP_ATTEST_ALLOW_UNPROTECTED=true to accept the risk.',
    );
  }

  // Enforcing attestation with a process-local registry would drop every key on restart, which both
  // breaks replay defence and re-registers every install. Make the durable path explicit.
  validateMacConfig(parsed);

  if (parsed.APP_ATTEST_REQUIRED && !parsed.APP_ATTEST_DB_PATH) {
    throw new Error(
      'APP_ATTEST_DB_PATH is required when APP_ATTEST_REQUIRED=true — point it at a mounted volume ' +
        'so attested keys and assertion counters survive restarts.',
    );
  }

  return parsed;
}

/**
 * Mac voice rails. Every combination that would weaken the Mac path in production refuses to boot,
 * the same way an unattested production relay does (RULES.md §3).
 */
function validateMacConfig(c: Config): void {
  const iap = [c.APPLE_IAP_KEY_PATH, c.APPLE_IAP_KEY_ID, c.APPLE_IAP_ISSUER_ID, c.APPLE_IAP_BUNDLE_ID];
  const iapSet = iap.filter((v) => v !== undefined && v !== '').length;
  if (iapSet !== 0 && iapSet !== iap.length) {
    throw new Error('APPLE_IAP_KEY_PATH, _KEY_ID, _ISSUER_ID and _BUNDLE_ID must be set together or not at all.');
  }
  if (c.MAC_DAILY_VOICE_SECONDS > c.GLOBAL_DAILY_VOICE_SECONDS) {
    throw new Error('MAC_DAILY_VOICE_SECONDS cannot exceed GLOBAL_DAILY_VOICE_SECONDS.');
  }
  if (c.NODE_ENV === 'production' && c.MAC_DEV_ACCEPT_UNSIGNED) {
    throw new Error('MAC_DEV_ACCEPT_UNSIGNED=true is never allowed in production.');
  }
  if (!c.MAC_VOICE_ENABLED) return;

  const identities = parseMacAppIdentities(c.MAC_APP_IDENTITIES);
  if (c.NODE_ENV === 'production') {
    if (!c.MAC_ID_PEPPER || c.MAC_ID_PEPPER.length < 32) {
      throw new Error('MAC_ID_PEPPER (≥32 chars, a secret) is required when Mac voice is enabled in production.');
    }
    if (identities.length === 0) {
      throw new Error('MAC_APP_IDENTITIES must allowlist at least one Production identity in production.');
    }
    if (c.RELAY_ROLE === 'production') {
      // Apple's App Review runs a submitted build in the Sandbox environment, so the production relay
      // may accept Sandbox — but only as the mirror of a shipping Production identity (same bundle id,
      // same appAppleId). A Sandbox-only or different-app Sandbox entry belongs on a beta relay.
      // Every transaction is still Apple-signed and verified (appIdentity.ts); nothing unsigned passes.
      const production = identities.filter((i) => i.environment === 'Production');
      if (production.length === 0) {
        throw new Error('MAC_APP_IDENTITIES must allowlist at least one Production identity in production.');
      }
      const unpaired = identities.filter(
        (i) =>
          i.environment === 'Sandbox' &&
          !production.some((p) => p.bundleId === i.bundleId && p.appAppleId === i.appAppleId),
      );
      if (unpaired.length > 0) {
        throw new Error(
          'On a production relay a Sandbox Mac identity must mirror a Production identity (same bundle id and ' +
            'appAppleId, for App Review); other Sandbox identities need RELAY_ROLE=beta.',
        );
      }
    }
    if (iapSet === 0) {
      throw new Error('Mac voice in production requires the App Store Server API In-App Purchase key (APPLE_IAP_*).');
    }
    if (identities.some((i) => i.bundleId !== c.APPLE_IAP_BUNDLE_ID)) {
      throw new Error('Every MAC_APP_IDENTITIES bundle id must equal APPLE_IAP_BUNDLE_ID in production.');
    }
    if (!c.MAC_ONLINE_CERT_CHECKS) {
      throw new Error('MAC_ONLINE_CERT_CHECKS=false is not allowed in production.');
    }
    if (!c.APP_ATTEST_DB_PATH) {
      throw new Error('Mac voice in production needs the durable store (APP_ATTEST_DB_PATH).');
    }
  } else if (identities.length === 0 && !c.MAC_DEV_ACCEPT_UNSIGNED) {
    throw new Error('Mac voice enabled with no identity source: set MAC_APP_IDENTITIES or (dev only) MAC_DEV_ACCEPT_UNSIGNED.');
  }
}

/** Allowed uploaded audio content types (docs/04-voice-transcription.md §7). */
export const ALLOWED_AUDIO_MIME = new Set([
  'audio/m4a',
  'audio/x-m4a',
  'audio/mp4',
  'audio/aac',
  'audio/mpeg',
  'audio/wav',
]);

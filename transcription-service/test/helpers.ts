import type { Config } from '../src/config.js';
import { Writable } from 'node:stream';
import { buildServer, makePerIpLimiters, type Deps } from '../src/server.js';
import { MemoryDailyVoiceBudget } from '../src/security/dailyBudget.js';
import { DevBypassVerifier } from '../src/security/attestation.js';
import { InMemoryRateLimiter } from '../src/security/rateLimit.js';
import { MemoryVoiceUsageStore } from '../src/security/voiceUsage.js';
import { FakeTranscriptionProvider } from '../src/services/fakeTranscription.js';
import type { TranscriptionProvider } from '../src/services/transcription.js';

export function testConfig(overrides: Partial<Config> = {}): Config {
  return {
    NODE_ENV: 'test',
    PORT: 0,
    OPENAI_API_KEY: undefined,
    TRANSCRIBE_MODEL: 'gpt-transcribe',
    MAX_AUDIO_BYTES: 1024, // small, so oversized tests are cheap
    MAX_DURATION_SECONDS: 300,
    RATE_LIMIT_MAX: 3,
    RATE_LIMIT_WINDOW_SECONDS: 60,
    MONTHLY_VOICE_SECONDS: 3600,
    GLOBAL_DAILY_VOICE_SECONDS: 180_000,
    // Per-IP ceilings high enough that suites written before them never trip one; the tests that are
    // about them lower the value or inject their own limiter.
    CHALLENGE_RATE_PER_IP: 1000,
    REGISTER_RATE_PER_IP: 1000,
    TRANSCRIBE_RATE_PER_IP: 1000,
    RATE_LIMIT_MAX_KEYS: 50_000,
    CHALLENGE_STORE_MAX: 10_000,
    CLIENT_IP_SOURCE: 'socket',
    TRUSTED_PROXY_CIDRS: '172.16.0.0/16',
    APP_ATTEST_REQUIRED: false,
    APP_ATTEST_APP_ID: undefined,
    APP_ATTEST_PRODUCTION: false,
    APP_ATTEST_DB_PATH: ':memory:',
    APP_ATTEST_ALLOW_UNPROTECTED: false,
    ...overrides,
  };
}

export function buildTestServer(opts: {
  config?: Partial<Config>;
  provider?: TranscriptionProvider;
  deps?: Partial<Deps>;
} = {}) {
  const config = testConfig(opts.config);
  const deps: Deps = {
    config,
    provider: opts.provider ?? new FakeTranscriptionProvider(),
    verifier: opts.deps?.verifier ?? new DevBypassVerifier(),
    limiter:
      opts.deps?.limiter ??
      new InMemoryRateLimiter(config.RATE_LIMIT_MAX, config.RATE_LIMIT_WINDOW_SECONDS * 1000),
    ...makePerIpLimiters(config),
    ...(opts.deps?.challengeLimiter ? { challengeLimiter: opts.deps.challengeLimiter } : {}),
    ...(opts.deps?.registerLimiter ? { registerLimiter: opts.deps.registerLimiter } : {}),
    ...(opts.deps?.transcribeIpLimiter
      ? { transcribeIpLimiter: opts.deps.transcribeIpLimiter }
      : {}),
    usage: opts.deps?.usage ?? new MemoryVoiceUsageStore(config.MONTHLY_VOICE_SECONDS),
    dailyBudget:
      opts.deps?.dailyBudget ?? new MemoryDailyVoiceBudget(config.GLOBAL_DAILY_VOICE_SECONDS),
    ...(opts.deps?.logDestination ? { logDestination: opts.deps.logDestination } : {}),
    ...(opts.deps?.macAuth ? { macAuth: opts.deps.macAuth } : {}),
    ...(opts.deps?.macDailyBudget ? { macDailyBudget: opts.deps.macDailyBudget } : {}),
  };
  return buildServer(deps);
}

/**
 * Captures the relay's real log output. Records go through the production serializers and redaction
 * in `loggerOptions`, so assertions here are about what would genuinely be written to a log sink.
 */
export function captureLogs(): { records: () => Record<string, unknown>[]; raw: () => string; destination: Writable } {
  let buffer = '';
  const destination = new Writable({
    write(chunk, _encoding, callback) {
      buffer += chunk.toString();
      callback();
    },
  });

  return {
    raw: () => buffer,
    records: () =>
      buffer
        .split('\n')
        .filter((line) => line.trim().length > 0)
        .map((line) => JSON.parse(line) as Record<string, unknown>),
    destination,
  };
}

/** Build a minimal multipart body with a single audio file part. */
export function multipartAudio(
  bytes: Buffer,
  { filename = 'note.m4a', contentType = 'audio/m4a' } = {},
): { payload: Buffer; headers: Record<string, string> } {
  const boundary = '----yourlytest' + Math.random().toString(16).slice(2);
  const head =
    `--${boundary}\r\n` +
    `Content-Disposition: form-data; name="audio"; filename="${filename}"\r\n` +
    `Content-Type: ${contentType}\r\n\r\n`;
  const tail = `\r\n--${boundary}--\r\n`;
  const payload = Buffer.concat([Buffer.from(head), bytes, Buffer.from(tail)]);
  return {
    payload,
    headers: { 'content-type': `multipart/form-data; boundary=${boundary}` },
  };
}

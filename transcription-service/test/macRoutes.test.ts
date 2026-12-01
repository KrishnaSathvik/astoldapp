import { describe, expect, it, vi } from 'vitest';
import type { FastifyInstance } from 'fastify';
import { loadConfig } from '../src/config.js';
import { makeMacDeps } from '../src/server.js';
import { MemoryDailyVoiceBudget } from '../src/security/dailyBudget.js';
import { MemoryVoiceUsageStore } from '../src/security/voiceUsage.js';
import { FakeTranscriptionProvider } from '../src/services/fakeTranscription.js';
import { registerMessage, requestMessage } from '../src/security/mac/proof.js';
import { buildTestServer, captureLogs, multipartAudio, testConfig } from './helpers.js';
import { m4a } from './fixtures.js';
import { TestMacClient, signedAppTransaction } from './macSupport.js';

// End to end through Fastify: the Mac routes, the transcription route's Mac branch, budgets, and the
// iPhone path beside it. Apple verification is the real library against the TEST-ONLY root.

const MAC_CONFIG = {
  MAC_VOICE_ENABLED: true,
  MAC_APP_IDENTITIES: 'Production:com.astold.app:1234567890',
  MAC_APPLE_ROOT_CERTS: 'test/fixtures/mac/root.der',
  MAC_ONLINE_CERT_CHECKS: false,
  MAC_DEV_ACCEPT_UNSIGNED: false,
  MAC_ID_PEPPER: 'x'.repeat(32),
  MAC_KEYS_PER_ACCOUNT: 5,
  MAC_ENROLL_PER_DAY: 2,
  MAC_ENROLL_PER_30D: 6,
  MAC_KEY_IDLE_DAYS: 30,
  MAC_REVERIFY_DAYS: 7,
  MAC_STATUS_GRACE_DAYS: 14,
  MAC_DAILY_VOICE_SECONDS: 36_000,
  RELAY_ROLE: 'production' as const,
};

async function macServer(
  opts: { macDaily?: number; globalDaily?: number; monthly?: number; provider?: FakeTranscriptionProvider } = {},
) {
  const config = testConfig({ ...MAC_CONFIG, MONTHLY_VOICE_SECONDS: opts.monthly ?? 3600 });
  const logs = captureLogs();
  const provider = opts.provider ?? new FakeTranscriptionProvider();
  const app = await buildTestServer({
    config,
    provider,
    deps: {
      ...makeMacDeps(config),
      macDailyBudget: new MemoryDailyVoiceBudget(opts.macDaily ?? 36_000),
      dailyBudget: new MemoryDailyVoiceBudget(opts.globalDaily ?? 180_000),
      usage: new MemoryVoiceUsageStore(opts.monthly ?? 3600),
      logDestination: logs.destination,
    },
  });
  return { app, logs, provider };
}

async function enroll(app: FastifyInstance, client: TestMacClient, jws = signedAppTransaction()) {
  const { challenge } = (await app.inject({ method: 'POST', url: '/v1/mac/challenge' })).json();
  return app.inject({
    method: 'POST',
    url: '/v1/mac/register',
    payload: {
      signedAppTransaction: jws,
      publicKey: client.publicKeyB64,
      challenge,
      signature: client.sign(registerMessage(challenge, jws, client.publicKeyB64)),
    },
  });
}

async function macTranscribe(app: FastifyInstance, client: TestMacClient, keyId: string, audio: Buffer, signOver = audio) {
  const { challenge } = (await app.inject({ method: 'POST', url: '/v1/mac/challenge' })).json();
  const body = multipartAudio(audio);
  return app.inject({
    method: 'POST',
    url: '/v1/transcriptions',
    payload: body.payload,
    headers: {
      ...body.headers,
      'x-mac-key-id': keyId,
      'x-mac-challenge': challenge,
      'x-mac-signature': client.sign(requestMessage(challenge, signOver)),
    },
  });
}

const iphoneTranscribe = (app: FastifyInstance, seconds = 4) =>
  app.inject({ method: 'POST', url: '/v1/transcriptions', ...multipartAudio(m4a(seconds)) });

describe('Mac voice over HTTP', () => {
  it('enrolls, then transcribes with an audio-bound signature', async () => {
    const { app } = await macServer();
    const client = new TestMacClient();
    const res = await enroll(app, client);
    expect(res.statusCode).toBe(200);
    const { keyId } = res.json();

    const out = await macTranscribe(app, client, keyId, m4a(4));
    expect(out.statusCode).toBe(200);
    expect(out.json().text).toBeTypeOf('string');
  });

  it('a signature over different audio is refused before the provider is called', async () => {
    const provider = new FakeTranscriptionProvider();
    const spy = vi.spyOn(provider, 'transcribe');
    const { app } = await macServer({ provider });
    const client = new TestMacClient();
    const { keyId } = (await enroll(app, client)).json();

    const out = await macTranscribe(app, client, keyId, m4a(4), m4a(5));
    expect(out.statusCode).toBe(401);
    expect(out.json().error).toBe('mac_auth_failed');
    expect(spy).not.toHaveBeenCalled();
  });

  it('presenting App Attest and Mac credentials together is refused', async () => {
    const { app } = await macServer();
    const body = multipartAudio(m4a(2));
    const res = await app.inject({
      method: 'POST',
      url: '/v1/transcriptions',
      payload: body.payload,
      headers: { ...body.headers, 'x-mac-key-id': 'k', 'x-attest-key-id': 'k' },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error).toBe('conflicting_credentials');
  });

  it('Mac headers are refused when Mac voice is disabled, and the Mac routes do not exist', async () => {
    const app = await buildTestServer();
    const body = multipartAudio(m4a(2));
    const res = await app.inject({
      method: 'POST',
      url: '/v1/transcriptions',
      payload: body.payload,
      headers: { ...body.headers, 'x-mac-key-id': 'k', 'x-mac-challenge': 'c', 'x-mac-signature': 's' },
    });
    expect(res.statusCode).toBe(401);
    expect((await app.inject({ method: 'POST', url: '/v1/mac/challenge' })).statusCode).toBe(404);
  });

  it('a full account returns enrollment_limit with a support code, and logs neither it nor the transaction', async () => {
    const { app, logs } = await macServer();
    const jws = signedAppTransaction();
    for (let i = 0; i < 2; i++) expect((await enroll(app, new TestMacClient(), jws)).statusCode).toBe(200);
    const refused = await enroll(app, new TestMacClient(), jws); // 3rd today
    expect(refused.statusCode).toBe(429);
    const { error, supportCode } = refused.json();
    expect(error).toBe('enrollment_limit');
    expect(supportCode).toMatch(/^[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$/);
    const raw = logs.raw();
    expect(raw).not.toContain(supportCode);
    expect(raw).not.toContain(jws.slice(0, 40));
    expect(raw).not.toContain('704289572311475191');
  });
});

describe('Mac budgets never take iPhone voice with them', () => {
  it('Mac daily budget exhausted → Mac gets 503, iPhone still transcribes', async () => {
    const { app } = await macServer({ macDaily: 5 });
    const client = new TestMacClient();
    const { keyId } = (await enroll(app, client)).json();

    expect((await macTranscribe(app, client, keyId, m4a(6))).statusCode).toBe(200); // soft ceiling
    const refused = await macTranscribe(app, client, keyId, m4a(4));
    expect(refused.statusCode).toBe(503);
    expect(refused.json().error).toBe('voice_capacity');

    expect((await iphoneTranscribe(app)).statusCode).toBe(200);
  });

  it('a Mac refused by its sub-budget gives the global seconds back', async () => {
    // Global 5 s. Call 1 (2 s) passes both budgets → global used 2. Call 2 (3 s) reserves global
    // (→ 5) and is then refused by the Mac sub-budget (used 2 ≥ 1). If that refusal refunds, global
    // is back to 2 and one more second fits; if it does not, global sits at 5 and is exhausted.
    const global = new MemoryDailyVoiceBudget(5);
    const config = testConfig({ ...MAC_CONFIG });
    const app = await buildTestServer({
      config,
      deps: { ...makeMacDeps(config), macDailyBudget: new MemoryDailyVoiceBudget(1), dailyBudget: global },
    });
    const client = new TestMacClient();
    const { keyId } = (await enroll(app, client)).json();
    expect((await macTranscribe(app, client, keyId, m4a(2))).statusCode).toBe(200);
    expect((await macTranscribe(app, client, keyId, m4a(3))).statusCode).toBe(503);
    expect(global.reserve(1).allowed).toBe(true);
  });

  it('the monthly Mac allowance is per Apple Account, shared by its Macs, and separate from iPhone', async () => {
    const { app } = await macServer({ monthly: 10 });
    const jws = signedAppTransaction();
    const macA = new TestMacClient();
    const macB = new TestMacClient();
    const a = (await enroll(app, macA, jws)).json().keyId;
    const b = (await enroll(app, macB, jws)).json().keyId;

    expect((await macTranscribe(app, macA, a, m4a(10))).statusCode).toBe(200); // spends the 10 s
    const second = await macTranscribe(app, macB, b, m4a(2)); // other Mac, same account
    expect(second.statusCode).toBe(429);
    expect(second.json().error).toBe('monthly_voice_limit');

    // A different Apple Account is unaffected, and so is iPhone.
    const other = new TestMacClient();
    const c = (await enroll(app, other, signedAppTransaction({ appTransactionId: '9999' }))).json().keyId;
    expect((await macTranscribe(app, other, c, m4a(2))).statusCode).toBe(200);
    expect((await iphoneTranscribe(app, 2)).statusCode).toBe(200);
  });
});

describe('Mac configuration rails', () => {
  const base = {
    NODE_ENV: 'production',
    APP_ATTEST_REQUIRED: 'true',
    APP_ATTEST_APP_ID: 'TEAM.com.astold.app',
    APP_ATTEST_DB_PATH: ':memory:',
    MAC_VOICE_ENABLED: 'true',
    MAC_APP_IDENTITIES: 'Production:com.astold.app:1234567890',
    MAC_ID_PEPPER: 'p'.repeat(32),
    APPLE_IAP_KEY_PATH: '/secrets/iap.p8',
    APPLE_IAP_KEY_ID: 'KEYID',
    APPLE_IAP_ISSUER_ID: 'issuer',
    APPLE_IAP_BUNDLE_ID: 'com.astold.app',
  };

  it('a complete production Mac configuration boots', () => {
    expect(() => loadConfig(base)).not.toThrow();
  });

  it.each([
    ['dev identities in production', { MAC_DEV_ACCEPT_UNSIGNED: 'true' }, /never allowed in production/],
    ['no pepper', { MAC_ID_PEPPER: undefined }, /MAC_ID_PEPPER/],
    ['a short pepper', { MAC_ID_PEPPER: 'short' }, /MAC_ID_PEPPER/],
    ['no identities', { MAC_APP_IDENTITIES: '' }, /MAC_APP_IDENTITIES/],
    ['Sandbox-only on the production relay', { MAC_APP_IDENTITIES: 'Sandbox:com.astold.app:1234567890' }, /at least one Production identity/],
    ['an unpaired Sandbox app id on the production relay', { MAC_APP_IDENTITIES: 'Production:com.astold.app:1234567890,Sandbox:com.astold.app:999' }, /must mirror a Production identity/],
    ['an unpaired Sandbox bundle on the production relay', { MAC_APP_IDENTITIES: 'Production:com.astold.app:1234567890,Sandbox:com.other.app:1234567890' }, /must mirror a Production identity/],
    ['an identity for another bundle than the In-App Purchase key', { MAC_APP_IDENTITIES: 'Production:com.other.app:1234567890' }, /APPLE_IAP_BUNDLE_ID/],
    ['an Xcode identity', { MAC_APP_IDENTITIES: 'Xcode:com.astold.app:1' }, /Production or Sandbox/],
    ['no In-App Purchase key', { APPLE_IAP_KEY_PATH: undefined, APPLE_IAP_KEY_ID: undefined, APPLE_IAP_ISSUER_ID: undefined, APPLE_IAP_BUNDLE_ID: undefined }, /In-App Purchase key/],
    ['a partial In-App Purchase key', { APPLE_IAP_ISSUER_ID: undefined }, /set together/],
    ['OCSP off', { MAC_ONLINE_CERT_CHECKS: 'false' }, /MAC_ONLINE_CERT_CHECKS/],
    ['a Mac budget above the global one', { MAC_DAILY_VOICE_SECONDS: '999999' }, /cannot exceed/],
  ])('refuses %s', (_name, overrides, message) => {
    const env = { ...base, ...overrides } as Record<string, string | undefined>;
    for (const k of Object.keys(env)) if (env[k] === undefined) delete env[k];
    expect(() => loadConfig(env)).toThrow(message);
  });

  it('the production relay accepts Sandbox only as the App Review mirror of its Production identity', () => {
    expect(() =>
      loadConfig({
        ...base,
        MAC_APP_IDENTITIES: 'Production:com.astold.app:1234567890,Sandbox:com.astold.app:1234567890',
      }),
    ).not.toThrow();
  });

  it('Sandbox-only is accepted on a beta relay', () => {
    expect(() =>
      loadConfig({ ...base, RELAY_ROLE: 'beta', MAC_APP_IDENTITIES: 'Sandbox:com.astold.app:1234567890' }),
    ).not.toThrow();
  });

  it('dev identities are refused in production even with Mac voice off', () => {
    expect(() => loadConfig({ ...base, MAC_VOICE_ENABLED: 'false', MAC_DEV_ACCEPT_UNSIGNED: 'true' })).toThrow();
  });
});

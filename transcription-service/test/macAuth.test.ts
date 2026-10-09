import { describe, expect, it } from 'vitest';
import { ChallengeStore } from '../src/security/attestation.js';
import { AppleAppTransactionVerifier, accountHashFor } from '../src/security/mac/appIdentity.js';
import type { AppStatus, AppStatusSource } from '../src/security/mac/appStatus.js';
import { MacAuthError, MacAuthService, type MacAuthPolicy } from '../src/security/mac/macAuth.js';
import { SqliteMacRegistry, type EnrollmentPolicy } from '../src/security/mac/macRegistry.js';
import {
  REGISTER_DOMAIN,
  REQUEST_DOMAIN,
  UNENROLL_DOMAIN,
  registerMessage,
  requestMessage,
  sha256Hex,
  unenrollMessage,
} from '../src/security/mac/proof.js';
import { TEST_ROOT, TestMacClient, signedAppTransaction } from './macSupport.js';

const DAY = 86_400_000;
const ENROLL: EnrollmentPolicy = { maxActiveKeys: 5, maxPerDay: 2, maxPer30Days: 6, idleMs: 30 * DAY };

class Clock {
  t = Date.UTC(2026, 9, 9, 12);
  now = () => this.t;
  advance(ms: number) {
    this.t += ms;
  }
}

class ScriptedStatus implements AppStatusSource {
  verdict: AppStatus = 'ok';
  calls = 0;
  async check(): Promise<AppStatus> {
    this.calls += 1;
    return this.verdict;
  }
}

function setup(policy: Partial<MacAuthPolicy> = {}) {
  const clock = new Clock();
  const registry = new SqliteMacRegistry(':memory:', ENROLL);
  const status = new ScriptedStatus();
  const service = new MacAuthService(
    new AppleAppTransactionVerifier(
      [TEST_ROOT],
      [{ environment: 'Production', bundleId: 'com.astold.app', appAppleId: 1234567890 }],
      false,
    ),
    status,
    registry,
    new ChallengeStore(300, 10_000, clock.now),
    { pepper: 'test-pepper', reverifyAfterMs: 7 * DAY, statusGraceMs: 14 * DAY, onlineChecks: true, ...policy },
    clock.now,
  );
  return { clock, registry, status, service };
}

async function register(service: MacAuthService, client: TestMacClient, jws = signedAppTransaction()) {
  const { challenge } = service.issueChallenge();
  return service.register({
    signedAppTransaction: jws,
    publicKey: client.publicKeyB64,
    challenge,
    signature: client.sign(registerMessage(challenge, jws, client.publicKeyB64)),
  });
}

function signedRequest(service: MacAuthService, client: TestMacClient, keyId: string, audio: Buffer) {
  const { challenge } = service.issueChallenge();
  return { keyId, challenge, signature: client.sign(requestMessage(challenge, audio)) };
}

async function expectCode(p: Promise<unknown> | (() => unknown), code: string) {
  try {
    await (typeof p === 'function' ? p() : p);
  } catch (err) {
    expect(err).toBeInstanceOf(MacAuthError);
    expect((err as MacAuthError).code).toBe(code);
    return err as MacAuthError;
  }
  throw new Error(`expected ${code}`);
}

describe('Mac proof messages — pinned, shared byte-for-byte with the Mac client', () => {
  it('are domain-separated, newline-joined strings', () => {
    expect(registerMessage('C', 'JWS', 'PK')).toBe(`${REGISTER_DOMAIN}\nC\n${sha256Hex('JWS')}\nPK`);
    expect(requestMessage('C', Buffer.from('audio'))).toBe(`${REQUEST_DOMAIN}\nC\n${sha256Hex('audio')}`);
    expect(unenrollMessage('C', 'K')).toBe(`${UNENROLL_DOMAIN}\nC\nK`);
    // Independent vector (shasum -a 256) — the Swift client must produce the same digest.
    expect(sha256Hex('audio')).toBe('6ed8919ce20490a5e3ad8630a4fab69475297abd07db73918dd5f36fcfaeb11b');
  });
});

describe('Mac registration', () => {
  it('enrolls a key and is idempotent for the same key', async () => {
    const { service } = setup();
    const client = new TestMacClient();
    const first = await register(service, client);
    expect(first.enrollment).toBe('enrolled');
    const again = await register(service, client);
    expect(again).toEqual({ keyId: first.keyId, enrollment: 'existing' });
  });

  it('refuses a reused challenge, a bad signature, and a signature over a different transaction', async () => {
    const { service } = setup();
    const client = new TestMacClient();
    const jws = signedAppTransaction();
    const { challenge } = service.issueChallenge();
    const input = {
      signedAppTransaction: jws,
      publicKey: client.publicKeyB64,
      challenge,
      signature: client.sign(registerMessage(challenge, jws, client.publicKeyB64)),
    };
    await service.register(input);
    await expectCode(service.register(input), 'mac_auth_failed'); // challenge already consumed

    const c2 = service.issueChallenge().challenge;
    await expectCode(
      service.register({ ...input, challenge: c2, signature: new TestMacClient().sign(registerMessage(c2, jws, client.publicKeyB64)) }),
      'mac_auth_failed',
    );
    const c3 = service.issueChallenge().challenge;
    const other = signedAppTransaction({ appTransactionId: '42' });
    await expectCode(
      service.register({ ...input, challenge: c3, signature: client.sign(registerMessage(c3, other, client.publicKeyB64)) }),
      'mac_auth_failed',
    );
  });

  it('refuses a non-P-256 or malformed public key as invalid_request', async () => {
    const { service } = setup();
    const { challenge } = service.issueChallenge();
    await expectCode(
      service.register({ signedAppTransaction: signedAppTransaction(), publicKey: 'AAAA', challenge, signature: 'AAAA' }),
      'invalid_request',
    );
  });
});

describe('Copied-AppTransaction displacement (threat T8)', () => {
  it('a copied transaction can never remove or replace a legitimate key', async () => {
    const { service, clock, registry } = setup();
    const jws = signedAppTransaction(); // the attacker holds the very same transaction
    const legit: { client: TestMacClient; keyId: string }[] = [];
    for (let i = 0; i < 5; i++) {
      const client = new TestMacClient();
      legit.push({ client, keyId: (await register(service, client, jws)).keyId });
      clock.advance(DAY); // stay inside 2/day and 6/30d
    }

    let refused = 0;
    for (let i = 0; i < 50; i++) {
      const err = await expectCode(register(service, new TestMacClient(), jws), 'enrollment_limit');
      expect(err.status).toBe(429);
      expect(err.supportCode).toMatch(/^[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$/);
      refused += 1;
    }
    expect(refused).toBe(50);

    // Every legitimate Mac still authenticates.
    for (const { client, keyId } of legit) {
      const audio = Buffer.from(`audio-${keyId}`);
      const pre = service.preflight(signedRequest(service, client, keyId, audio));
      expect(() => service.verifyAudio(pre, audio)).not.toThrow();
    }
    expect(registry.activeKeyCount(accountHashFor('test-pepper', '704289572311475191'), clock.t)).toBe(5);
  });

  it('with free slots, a copied transaction fills at most 2 per day and never removes anyone', async () => {
    const { service } = setup();
    const jws = signedAppTransaction();
    const real = new TestMacClient();
    const realKey = (await register(service, real, jws)).keyId;

    await register(service, new TestMacClient(), jws); // attacker #1 (2nd enrollment today)
    await expectCode(register(service, new TestMacClient(), jws), 'enrollment_limit'); // 3rd today refused

    const audio = Buffer.from('still mine');
    const pre = service.preflight(signedRequest(service, real, realKey, audio));
    expect(() => service.verifyAudio(pre, audio)).not.toThrow();
  });
});

describe('Recovery when all five slots are taken', () => {
  async function fill(service: MacAuthService, clock: Clock) {
    const clients: { client: TestMacClient; keyId: string }[] = [];
    for (let i = 0; i < 5; i++) {
      const client = new TestMacClient();
      clients.push({ client, keyId: (await register(service, client)).keyId });
      clock.advance(DAY);
    }
    return clients;
  }

  it('"Forget this Mac" frees exactly that slot, and only with that key', async () => {
    const { service, clock } = setup();
    const macs = await fill(service, clock);
    const { client, keyId } = macs[0]!;

    // Someone else's key cannot unenroll it.
    const c1 = service.issueChallenge().challenge;
    await expectCode(
      () => service.unenroll({ keyId, challenge: c1, signature: new TestMacClient().sign(unenrollMessage(c1, keyId)) }),
      'mac_auth_failed',
    );

    const c2 = service.issueChallenge().challenge;
    service.unenroll({ keyId, challenge: c2, signature: client.sign(unenrollMessage(c2, keyId)) });
    expect((await register(service, new TestMacClient())).enrollment).toBe('enrolled');
  });

  it('a support reset by code clears the account and allows immediate re-enrollment', async () => {
    const { service, clock, registry } = setup();
    await fill(service, clock);
    const err = await expectCode(register(service, new TestMacClient()), 'enrollment_limit');
    expect(registry.resetAccountByPrefix(err.supportCode!)).toEqual({ removedKeys: 5 });
    expect((await register(service, new TestMacClient())).enrollment).toBe('enrolled');
  });

  it('a support reset refuses malformed or unknown codes', () => {
    const { registry } = setup();
    expect(registry.resetAccountByPrefix('nope')).toEqual({ error: 'not_found' });
    expect(registry.resetAccountByPrefix('0000-0000-0000')).toEqual({ error: 'not_found' });
  });

  it('idle keys free their slots after 30 days; active ones never expire', async () => {
    const { service, clock } = setup();
    const macs = await fill(service, clock);
    // Keep Mac #2 busy every 10 days; the others go idle.
    for (let i = 0; i < 4; i++) {
      clock.advance(10 * DAY);
      const audio = Buffer.from(`k${i}`);
      // re-verify first so the transaction is fresh
      await register(service, macs[1]!.client);
      const pre = service.preflight(signedRequest(service, macs[1]!.client, macs[1]!.keyId, audio));
      service.verifyAudio(pre, audio);
    }
    expect((await register(service, new TestMacClient())).enrollment).toBe('enrolled');
    const audio = Buffer.from('alive');
    const pre = service.preflight(signedRequest(service, macs[1]!.client, macs[1]!.keyId, audio));
    expect(() => service.verifyAudio(pre, audio)).not.toThrow();
    await expectCode(
      () => service.preflight(signedRequest(service, macs[0]!.client, macs[0]!.keyId, Buffer.from('x'))),
      'mac_auth_failed',
    );
  });
});

describe('Mac request proof', () => {
  it('binds the signature to the exact audio, and each challenge works once', async () => {
    const { service } = setup();
    const client = new TestMacClient();
    const { keyId } = await register(service, client);
    const audio = Buffer.from('the real recording');
    const headers = signedRequest(service, client, keyId, audio);

    const pre = service.preflight(headers);
    expect(() => service.verifyAudio(pre, Buffer.from('swapped audio'))).toThrow(MacAuthError);
    await expectCode(() => service.preflight(headers), 'mac_auth_failed'); // replay
  });

  it('an unknown key, missing proof, or forged signature is refused before any audio matters', async () => {
    const { service } = setup();
    const client = new TestMacClient();
    const { keyId } = await register(service, client);
    await expectCode(() => service.preflight({}), 'mac_auth_failed');
    await expectCode(
      () => service.preflight({ ...signedRequest(service, client, keyId, Buffer.from('a')), keyId: 'unknown' }),
      'mac_auth_failed',
    );
    const audio = Buffer.from('a');
    const forged = signedRequest(service, new TestMacClient(), keyId, audio);
    const pre = service.preflight(forged);
    expect(() => service.verifyAudio(pre, audio)).toThrow(MacAuthError);
  });
});

describe('App-record status refresh (§5c)', () => {
  it('Apple saying the transaction does not exist revokes the account', async () => {
    const { service, status, clock } = setup();
    const client = new TestMacClient();
    const { keyId } = await register(service, client);
    clock.advance(8 * DAY);
    status.verdict = 'invalid';
    await expectCode(register(service, client), 'app_record_invalid');
    await expectCode(
      () => service.preflight(signedRequest(service, client, keyId, Buffer.from('a'))),
      'app_record_invalid',
    );
  });

  it('a stale verification asks the Mac to re-verify, and re-registering the same key clears it', async () => {
    const { service, clock } = setup();
    const client = new TestMacClient();
    const { keyId } = await register(service, client);
    clock.advance(8 * DAY);
    await expectCode(() => service.preflight(signedRequest(service, client, keyId, Buffer.from('a'))), 'reverify_required');
    expect((await register(service, client)).enrollment).toBe('existing');
    const audio = Buffer.from('a');
    expect(() => service.verifyAudio(service.preflight(signedRequest(service, client, keyId, audio)), audio)).not.toThrow();
  });

  it('Apple unreachable: allowed within 14 days of the last good answer, refused after', async () => {
    const { service, status, clock } = setup();
    const client = new TestMacClient();
    await register(service, client); // online ok now
    status.verdict = 'unavailable';
    clock.advance(10 * DAY);
    expect((await register(service, client)).enrollment).toBe('existing');
    clock.advance(5 * DAY); // 15 days since the last good answer
    await expectCode(register(service, client), 'status_unavailable');
  });

  it('without an In-App Purchase key, enrollment rests on offline verification and never calls Apple', async () => {
    const { service, status } = setup({ onlineChecks: false });
    await register(service, new TestMacClient());
    expect(status.calls).toBe(0);
  });
});

describe('Mac registry durability', () => {
  it('keys and accounts survive closing and reopening the database', async () => {
    const { mkdtempSync } = await import('node:fs');
    const { tmpdir } = await import('node:os');
    const { join } = await import('node:path');
    const path = join(mkdtempSync(join(tmpdir(), 'mac-reg-')), 'relay.db');
    const a = new SqliteMacRegistry(path, ENROLL);
    const now = Date.now();
    a.enroll('acct', 'key-1', 'pk', now);
    a.recordVerification('acct', { status: 'ok', verifiedAt: now, onlineOkAt: now });
    a.close();
    const b = new SqliteMacRegistry(path, ENROLL);
    expect(b.getKey('key-1', now)?.accountHash).toBe('acct');
    expect(b.getAccount('acct')).toEqual({ status: 'ok', verifiedAt: now, onlineOkAt: now });
    b.close();
  });
});

import { describe, it, expect } from 'vitest';
import { buildTestServer, multipartAudio } from './helpers.js';
import { validAudio } from './fixtures.js';
import {
  AppAttestVerifier,
  ChallengeCapacityError,
  ChallengeStore,
  DevBypassVerifier,
  makeVerifier,
} from '../src/security/attestation.js';
import { InMemoryRateLimiter } from '../src/security/rateLimit.js';
import { FakeTranscriptionProvider } from '../src/services/fakeTranscription.js';

/**
 * Relay hardening A1–A3, A6: every in-memory structure an unauthenticated caller can grow is bounded,
 * and every endpoint reachable before attestation has a per-IP ceiling.
 */

describe('ChallengeStore bounds (A1)', () => {
  it('never holds more than its maximum across a 20k-issue loop', () => {
    const store = new ChallengeStore(300, 10_000); // the production default
    let refused = 0;
    for (let i = 0; i < 20_000; i++) {
      try {
        store.issue();
      } catch (err) {
        expect(err).toBeInstanceOf(ChallengeCapacityError);
        refused++;
      }
      expect(store.size).toBeLessThanOrEqual(10_000);
    }
    expect(store.size).toBe(10_000);
    expect(refused).toBe(10_000); // nothing live was evicted to make room
  });

  it('sweeps expired challenges so capacity comes back', () => {
    let now = 1_000_000;
    const store = new ChallengeStore(300, 10, () => now);
    for (let i = 0; i < 10; i++) store.issue();
    expect(() => store.issue()).toThrow(ChallengeCapacityError);

    now += 301_000; // every challenge has expired
    expect(() => store.issue()).not.toThrow();
    expect(store.size).toBe(1); // the ten expired ones were swept, not kept alongside
  });

  it('sweeps expired entries on ordinary issues, not only when full', () => {
    let now = 0;
    const store = new ChallengeStore(1, 100, () => now);
    for (let i = 0; i < 50; i++) store.issue();
    now += 2000;
    store.issue();
    expect(store.size).toBe(1);
  });

  it('still consumes a live challenge once, and rejects an expired one', () => {
    let now = 0;
    const store = new ChallengeStore(300, 10, () => now);
    const { challenge } = store.issue();
    expect(store.consume(challenge)).toBe(true);
    expect(store.consume(challenge)).toBe(false);

    const late = store.issue();
    now += 301_000;
    expect(store.consume(late.challenge)).toBe(false);
  });

  it('is shared by both verifiers built from config', () => {
    for (const v of [makeVerifier(false, undefined, false, undefined, 2),
                     makeVerifier(true, 'ABCDE12345.com.astold.app', false, undefined, 2)]) {
      v.issueChallenge();
      v.issueChallenge();
      expect(() => v.issueChallenge()).toThrow(ChallengeCapacityError);
    }
  });

  it('answers 503 challenge_capacity from the route when full', async () => {
    const verifier = new DevBypassVerifier(new ChallengeStore(300, 2));
    const app = await buildTestServer({ deps: { verifier } });

    expect((await app.inject({ method: 'POST', url: '/v1/app-attest/challenge' })).statusCode).toBe(200);
    expect((await app.inject({ method: 'POST', url: '/v1/app-attest/challenge' })).statusCode).toBe(200);
    const full = await app.inject({ method: 'POST', url: '/v1/app-attest/challenge' });
    expect(full.statusCode).toBe(503);
    expect(full.json()).toEqual({ error: 'challenge_capacity' });
    await app.close();
  });

  it('keeps the challenge success shape unchanged', async () => {
    const app = await buildTestServer({
      deps: { verifier: new AppAttestVerifier('ABCDE12345.com.astold.app') },
    });
    const body = (await app.inject({ method: 'POST', url: '/v1/app-attest/challenge' })).json();
    expect(Object.keys(body).sort()).toEqual(['challenge', 'expiresAt']);
    await app.close();
  });
});

describe('InMemoryRateLimiter bounds (A2)', () => {
  it('evicts keys whose window has fully expired', () => {
    let now = 0;
    const limiter = new InMemoryRateLimiter(5, 1000, () => now, 100);
    for (let i = 0; i < 50; i++) limiter.take(`k${i}`);
    expect(limiter.size).toBe(50);

    now += 1001;
    limiter.take('fresh'); // the amortised sweep runs once the window has elapsed
    expect(limiter.size).toBe(1);
  });

  it('does not evict a key whose window is still active', () => {
    let now = 0;
    const limiter = new InMemoryRateLimiter(1, 1000, () => now, 100);
    limiter.take('old');
    now += 600;
    limiter.take('active');
    now += 500; // 'old' expired, 'active' still inside its window
    limiter.take('trigger');
    expect(limiter.take('active')).toBe(false); // history survived the sweep
    expect(limiter.size).toBe(2);
  });

  it('fails closed for new keys at the cap, without evicting active windows', () => {
    let now = 0;
    const limiter = new InMemoryRateLimiter(1, 60_000, () => now, 3);
    expect(limiter.take('a')).toBe(true);
    expect(limiter.take('b')).toBe(true);
    expect(limiter.take('c')).toBe(true);

    expect(limiter.take('d')).toBe(false); // new key, table full of live windows
    expect(limiter.size).toBe(3);
    // Existing keys keep their history: 'a' is still over its limit, not reset by the newcomer.
    expect(limiter.take('a')).toBe(false);

    now += 5000; // past the 1s at-cap sweep gate, but every window is still live
    expect(limiter.take('e')).toBe(false);

    now += 60_000; // all windows expired: the cap frees up
    expect(limiter.take('d')).toBe(true);
  });

  it('keeps the existing take() behaviour inside the cap', () => {
    let now = 1000;
    const limiter = new InMemoryRateLimiter(2, 1000, () => now);
    expect(limiter.take('id')).toBe(true);
    expect(limiter.take('id')).toBe(true);
    expect(limiter.take('id')).toBe(false);
    now += 1001;
    expect(limiter.take('id')).toBe(true);
  });
});

describe('per-IP limits on unauthenticated endpoints (A3)', () => {
  it('rate limits challenge issuance per IP', async () => {
    const app = await buildTestServer({ config: { CHALLENGE_RATE_PER_IP: 2 } });
    const from = (remoteAddress: string) =>
      app.inject({ method: 'POST', url: '/v1/app-attest/challenge', remoteAddress });

    expect((await from('10.0.0.1')).statusCode).toBe(200);
    expect((await from('10.0.0.1')).statusCode).toBe(200);
    const limited = await from('10.0.0.1');
    expect(limited.statusCode).toBe(429);
    expect(limited.json()).toEqual({ error: 'rate_limited' });
    expect((await from('10.0.0.2')).statusCode).toBe(200); // another address is unaffected
    await app.close();
  });

  it('rate limits registration per IP, before any attestation work', async () => {
    const app = await buildTestServer({
      config: { REGISTER_RATE_PER_IP: 1 },
      deps: { verifier: new AppAttestVerifier('ABCDE12345.com.astold.app') },
    });
    const register = () =>
      app.inject({
        method: 'POST',
        url: '/v1/app-attest/register',
        remoteAddress: '10.0.0.9',
        payload: { keyId: 'k', attestationBase64: 'YQ==', challenge: 'never-issued' },
      });

    expect((await register()).statusCode).toBe(401); // reached the verifier
    const limited = await register();
    expect(limited.statusCode).toBe(429);
    expect(limited.json()).toEqual({ error: 'rate_limited' });
    await app.close();
  });

  it('uses separate limiters: challenge traffic never spends the register budget', async () => {
    const app = await buildTestServer({
      deps: {
        challengeLimiter: new InMemoryRateLimiter(1, 60_000),
        registerLimiter: new InMemoryRateLimiter(1, 60_000),
      },
    });
    await app.inject({ method: 'POST', url: '/v1/app-attest/challenge' });
    expect((await app.inject({ method: 'POST', url: '/v1/app-attest/challenge' })).statusCode).toBe(429);
    const reg = await app.inject({
      method: 'POST',
      url: '/v1/app-attest/register',
      payload: { keyId: 'k', attestationBase64: 'YQ==', challenge: 'c' },
    });
    expect(reg.statusCode).toBe(200); // dev bypass registers; its budget was untouched
    await app.close();
  });
});

describe('per-IP limit on transcription (A6)', () => {
  it('bounds an IP that rotates identities', async () => {
    const provider = new FakeTranscriptionProvider();
    // Identity|ip allows 3 per identity; the IP ceiling allows 4 in total.
    const app = await buildTestServer({ provider, config: { TRANSCRIBE_RATE_PER_IP: 4 } });

    const statuses: number[] = [];
    for (let i = 0; i < 6; i++) {
      const { payload, headers } = multipartAudio(validAudio);
      const res = await app.inject({
        method: 'POST',
        url: '/v1/transcriptions',
        payload,
        remoteAddress: '10.0.0.5',
        headers: { ...headers, 'x-attest-key-id': `rotating-${i}` }, // a fresh identity each time
      });
      statuses.push(res.statusCode);
      if (res.statusCode === 429) expect(res.json().error).toBe('rate_limited');
    }

    expect(statuses).toEqual([200, 200, 200, 200, 429, 429]);
    expect(provider.calls).toBe(4);
    await app.close();
  });

  it('keeps the identity|ip limiter in force underneath it', async () => {
    const app = await buildTestServer({ config: { RATE_LIMIT_MAX: 1 } });
    const post = () => app.inject({ method: 'POST', url: '/v1/transcriptions', ...multipartAudio(validAudio) });
    expect((await post()).statusCode).toBe(200);
    expect((await post()).statusCode).toBe(429);
    await app.close();
  });
});

describe('client address behind a proxy', () => {
  const challenge = (app: Awaited<ReturnType<typeof buildTestServer>>, client: string) =>
    app.inject({
      method: 'POST',
      url: '/v1/app-attest/challenge',
      remoteAddress: '172.16.0.1', // the edge proxy, the same for everyone
      headers: { 'x-forwarded-for': client },
    });

  it('keys per-IP limits on the forwarded client when one hop is trusted', async () => {
    const app = await buildTestServer({ config: { CHALLENGE_RATE_PER_IP: 1, TRUST_PROXY_HOPS: 1 } });
    expect((await challenge(app, '203.0.113.1')).statusCode).toBe(200);
    expect((await challenge(app, '203.0.113.2')).statusCode).toBe(200); // a different user
    expect((await challenge(app, '203.0.113.1')).statusCode).toBe(429);
    await app.close();
  });

  it('ignores X-Forwarded-For by default, so a client cannot pick its own address', async () => {
    const app = await buildTestServer({ config: { CHALLENGE_RATE_PER_IP: 1 } });
    expect((await challenge(app, '203.0.113.1')).statusCode).toBe(200);
    expect((await challenge(app, '203.0.113.2')).statusCode).toBe(429);
    await app.close();
  });
});

import { describe, it, expect } from 'vitest';
import { Buffer } from 'node:buffer';
import { createHash, generateKeyPairSync, sign as nodeSign } from 'node:crypto';
import { encode as cborEncode } from 'cbor-x';
import { buildTestServer, captureLogs, multipartAudio } from './helpers.js';
import { validAudio } from './fixtures.js';
import { loadConfig } from '../src/config.js';
import { AppAttestVerifier, ChallengeStore } from '../src/security/attestation.js';
import { MemoryAttestedKeyStore } from '../src/security/attestedKeyStore.js';
import {
  canonicalIp,
  ipLimiterKey,
  makeClientIpResolver,
  parseCidrList,
} from '../src/security/clientIp.js';
import { FakeTranscriptionProvider } from '../src/services/fakeTranscription.js';

/**
 * Hardening A8: the per-IP limiters key on a client address the relay can actually trust. Fly's
 * `Fly-Client-IP` is believed only from a socket peer inside TRUSTED_PROXY_CIDRS; X-Forwarded-For is
 * never read; anything malformed falls back to the socket peer.
 */

const PROXY = '172.16.4.7'; // inside the default trusted range
const OUTSIDER = '203.0.113.50'; // a direct caller, not Fly's proxy
const FLY = { CLIENT_IP_SOURCE: 'fly' as const, TRUSTED_PROXY_CIDRS: '172.16.0.0/16' };

type App = Awaited<ReturnType<typeof buildTestServer>>;
const challenge = (app: App, remoteAddress: string, headers: Record<string, string | string[]> = {}) =>
  app.inject({ method: 'POST', url: '/v1/app-attest/challenge', remoteAddress, headers });

describe('canonicalIp', () => {
  it('accepts exactly one IP literal and canonicalises it', () => {
    expect(canonicalIp('198.51.100.7')).toBe('198.51.100.7');
    expect(canonicalIp(' 2001:DB8:0:0::1 ')).toBe('2001:db8::1');
    expect(canonicalIp('::ffff:198.51.100.7')).toBe('198.51.100.7');
  });

  it.each([
    '',
    'not-an-ip',
    '198.51.100.7, 203.0.113.1',
    '198.51.100.7:443',
    '[2001:db8::1]',
    'fe80::1%eth0',
    '01.2.3.4',
    '999.1.1.1',
  ])('rejects %j', (raw) => {
    expect(canonicalIp(raw)).toBeNull();
  });
});

describe('parseCidrList', () => {
  it('accepts IPv4 and IPv6 CIDRs', () => {
    const list = parseCidrList('172.16.0.0/16, fdaa::/16');
    expect(list.check('172.16.9.9', 'ipv4')).toBe(true);
    expect(list.check('172.17.0.1', 'ipv4')).toBe(false);
    expect(list.check('fdaa:0:1::2', 'ipv6')).toBe(true);
  });

  it.each(['', '172.16.0.0', 'garbage/16', '0.0.0.0/0', '10.0.0.0/33', '::/0', '172.16.0.0/x'])(
    'refuses %j',
    (list) => {
      expect(() => parseCidrList(list)).toThrow(/TRUSTED_PROXY_CIDRS/);
    },
  );
});

describe('ipLimiterKey', () => {
  it('keeps IPv4 as-is and collapses IPv6 to its /64', () => {
    expect(ipLimiterKey('198.51.100.7')).toBe('198.51.100.7');
    expect(ipLimiterKey('2001:db8:1:2:aaaa::1')).toBe('2001:db8:1:2::/64');
    expect(ipLimiterKey('2001:db8:1:2:bbbb:cccc:dddd:eeee')).toBe('2001:db8:1:2::/64');
    expect(ipLimiterKey('2001:db8::1')).toBe('2001:db8:0:0::/64');
    expect(ipLimiterKey('64:ff9b::198.51.100.7')).toBe('64:ff9b:0:0::/64');
  });
});

describe('makeClientIpResolver', () => {
  const req = (remoteAddress: string | undefined, headers: Record<string, string | string[]> = {}) => ({
    socket: { remoteAddress },
    headers,
  });

  it('socket mode ignores every forwarding header', () => {
    const resolve = makeClientIpResolver('socket', '172.16.0.0/16');
    expect(
      resolve(req(PROXY, { 'fly-client-ip': '198.51.100.1', 'x-forwarded-for': '198.51.100.2' })),
    ).toEqual({ ip: PROXY, origin: 'socket' });
  });

  it('fly mode uses Fly-Client-IP only from a trusted peer', () => {
    const resolve = makeClientIpResolver('fly', '172.16.0.0/16');
    expect(resolve(req(PROXY, { 'fly-client-ip': '198.51.100.1' }))).toEqual({
      ip: '198.51.100.1',
      origin: 'fly_header',
    });
    expect(resolve(req(OUTSIDER, { 'fly-client-ip': '198.51.100.1' }))).toEqual({
      ip: OUTSIDER,
      origin: 'untrusted_peer',
    });
    // A dual-stack listener reports the proxy as IPv4-mapped IPv6; it is still the proxy.
    expect(resolve(req(`::ffff:${PROXY}`, { 'fly-client-ip': '198.51.100.1' })).origin).toBe('fly_header');
  });

  it('never reads X-Forwarded-For, even from a trusted peer', () => {
    const resolve = makeClientIpResolver('fly', '172.16.0.0/16');
    expect(resolve(req(PROXY, { 'x-forwarded-for': '198.51.100.9' }))).toEqual({
      ip: PROXY,
      origin: 'malformed_header',
    });
  });

  it('falls back to the peer for a missing socket address', () => {
    const resolve = makeClientIpResolver('fly', '172.16.0.0/16');
    expect(resolve(req(undefined, { 'fly-client-ip': '198.51.100.1' }))).toEqual({
      ip: 'unknown',
      origin: 'untrusted_peer',
    });
  });
});

describe('per-IP limits with forged headers (HTTP)', () => {
  it('a forged X-Forwarded-For from an untrusted peer does not change the limiter key', async () => {
    for (const mode of ['socket', 'fly'] as const) {
      const app = await buildTestServer({
        config: { CHALLENGE_RATE_PER_IP: 1, CLIENT_IP_SOURCE: mode },
      });
      expect((await challenge(app, OUTSIDER, { 'x-forwarded-for': '198.51.100.1' })).statusCode).toBe(200);
      expect((await challenge(app, OUTSIDER, { 'x-forwarded-for': '198.51.100.2' })).statusCode).toBe(429);
      await app.close();
    }
  });

  it('a forged Fly-Client-IP from an untrusted peer is ignored', async () => {
    const app = await buildTestServer({ config: { CHALLENGE_RATE_PER_IP: 1, ...FLY } });
    expect((await challenge(app, OUTSIDER, { 'fly-client-ip': '198.51.100.1' })).statusCode).toBe(200);
    expect((await challenge(app, OUTSIDER, { 'fly-client-ip': '198.51.100.2' })).statusCode).toBe(429);
    await app.close();
  });

  it('Fly-Client-IP is ignored in socket mode even from the proxy range', async () => {
    const app = await buildTestServer({ config: { CHALLENGE_RATE_PER_IP: 1 } });
    expect((await challenge(app, PROXY, { 'fly-client-ip': '198.51.100.1' })).statusCode).toBe(200);
    expect((await challenge(app, PROXY, { 'fly-client-ip': '198.51.100.2' })).statusCode).toBe(429);
    await app.close();
  });

  it('from a trusted peer, Fly-Client-IP is the key', async () => {
    const app = await buildTestServer({ config: { CHALLENGE_RATE_PER_IP: 1, ...FLY } });
    expect((await challenge(app, PROXY, { 'fly-client-ip': '198.51.100.1' })).statusCode).toBe(200);
    expect((await challenge(app, PROXY, { 'fly-client-ip': '198.51.100.2' })).statusCode).toBe(200);
    expect((await challenge(app, PROXY, { 'fly-client-ip': '198.51.100.1' })).statusCode).toBe(429);
    // X-Forwarded-For riding alongside cannot mint a fresh key.
    expect(
      (await challenge(app, PROXY, { 'fly-client-ip': '198.51.100.1', 'x-forwarded-for': '192.0.2.77' }))
        .statusCode,
    ).toBe(429);
    await app.close();
  });

  it('a malformed Fly-Client-IP from a trusted peer falls back to the peer, safely', async () => {
    const app = await buildTestServer({ config: { CHALLENGE_RATE_PER_IP: 1, ...FLY } });
    // Every malformed shape lands on the one peer key, so rotating garbage buys nothing.
    expect((await challenge(app, PROXY, { 'fly-client-ip': 'not-an-ip' })).statusCode).toBe(200);
    for (const bad of ['198.51.100.1, 198.51.100.2', '198.51.100.1:80', '[::1]', 'fe80::1%eth0', '']) {
      expect((await challenge(app, PROXY, { 'fly-client-ip': bad })).statusCode).toBe(429);
    }
    expect((await challenge(app, PROXY, { 'fly-client-ip': ['198.51.100.3', '198.51.100.4'] })).statusCode).toBe(429);
    // A well-formed client behind the same proxy is unaffected.
    expect((await challenge(app, PROXY, { 'fly-client-ip': '198.51.100.5' })).statusCode).toBe(200);
    await app.close();
  });

  it('an IPv6 client cannot rotate within its /64 to escape the limit', async () => {
    const app = await buildTestServer({ config: { CHALLENGE_RATE_PER_IP: 1, ...FLY } });
    expect((await challenge(app, PROXY, { 'fly-client-ip': '2001:db8:1:2::a' })).statusCode).toBe(200);
    expect((await challenge(app, PROXY, { 'fly-client-ip': '2001:db8:1:2::b' })).statusCode).toBe(429);
    expect((await challenge(app, PROXY, { 'fly-client-ip': '2001:db8:1:3::a' })).statusCode).toBe(200);
    await app.close();
  });

  it('register uses the same trusted key', async () => {
    const app = await buildTestServer({ config: { REGISTER_RATE_PER_IP: 1, ...FLY } });
    const register = (client: string) =>
      app.inject({
        method: 'POST',
        url: '/v1/app-attest/register',
        remoteAddress: PROXY,
        headers: { 'fly-client-ip': client },
        payload: { keyId: 'k', attestationBase64: 'YQ==', challenge: 'c' },
      });
    expect((await register('198.51.100.1')).statusCode).toBe(200);
    expect((await register('198.51.100.2')).statusCode).toBe(200);
    expect((await register('198.51.100.1')).statusCode).toBe(429);
    await app.close();
  });
});

describe('transcription behind the trusted proxy', () => {
  const transcribe = (app: App, client: string, keyId: string) => {
    const { payload, headers } = multipartAudio(validAudio);
    return app.inject({
      method: 'POST',
      url: '/v1/transcriptions',
      payload,
      remoteAddress: PROXY,
      headers: { ...headers, 'fly-client-ip': client, 'x-attest-key-id': keyId },
    });
  };

  it('two real clients get independent per-IP transcription limits', async () => {
    const app = await buildTestServer({ config: { TRANSCRIBE_RATE_PER_IP: 2, ...FLY } });
    // Client A spends its IP budget across two identities…
    expect((await transcribe(app, '198.51.100.1', 'a1')).statusCode).toBe(200);
    expect((await transcribe(app, '198.51.100.1', 'a2')).statusCode).toBe(200);
    expect((await transcribe(app, '198.51.100.1', 'a3')).statusCode).toBe(429);
    // …and client B, through the very same proxy socket address, is untouched.
    expect((await transcribe(app, '198.51.100.2', 'b1')).statusCode).toBe(200);
    expect((await transcribe(app, '198.51.100.2', 'b2')).statusCode).toBe(200);
    await app.close();
  });

  it('the identity|ip limiter separates the same identity on two client addresses', async () => {
    const app = await buildTestServer({ config: { RATE_LIMIT_MAX: 1, ...FLY } });
    expect((await transcribe(app, '198.51.100.1', 'same')).statusCode).toBe(200);
    expect((await transcribe(app, '198.51.100.1', 'same')).statusCode).toBe(429);
    expect((await transcribe(app, '198.51.100.2', 'same')).statusCode).toBe(200);
    await app.close();
  });
});

describe('App Attest flow is unchanged behind the trusted proxy', () => {
  const APP_ID = 'ABCDE12345.com.astold.app';
  const sha = (...parts: Buffer[]) => {
    const h = createHash('sha256');
    for (const p of parts) h.update(p);
    return h.digest();
  };

  function assertionFor(challenge: string, signCount: number, kp: ReturnType<typeof generateKeyPairSync>) {
    const tail = Buffer.alloc(5);
    tail.writeUInt32BE(signCount, 1);
    const authenticatorData = Buffer.concat([sha(Buffer.from(APP_ID)), tail]);
    const clientDataHash = sha(Buffer.from(challenge));
    const signature = nodeSign('sha256', sha(authenticatorData, clientDataHash), {
      key: kp.privateKey,
      dsaEncoding: 'der',
    });
    return Buffer.from(cborEncode({ signature, authenticatorData })).toString('base64');
  }

  it('challenge → signed assertion → 200, and an unattested request → 401', async () => {
    const kp = generateKeyPairSync('ec', { namedCurve: 'P-256' });
    const keys = new MemoryAttestedKeyStore();
    keys.put('install-1', {
      publicKeyPem: kp.publicKey.export({ type: 'spki', format: 'pem' }).toString(),
      signCount: 0,
    });
    const provider = new FakeTranscriptionProvider();
    const app = await buildTestServer({
      provider,
      config: FLY,
      deps: { verifier: new AppAttestVerifier(APP_ID, false, keys, new ChallengeStore()) },
    });
    const via = { 'fly-client-ip': '198.51.100.1' };

    for (const signCount of [1, 2]) {
      const issued = await challenge(app, PROXY, via);
      expect(issued.statusCode).toBe(200);
      const { challenge: c } = issued.json() as { challenge: string };
      const { payload, headers } = multipartAudio(validAudio);
      const res = await app.inject({
        method: 'POST',
        url: '/v1/transcriptions',
        payload,
        remoteAddress: PROXY,
        headers: {
          ...headers,
          ...via,
          'x-attest-key-id': 'install-1',
          'x-attest-challenge': c,
          'x-attest-assertion': assertionFor(c, signCount, kp),
        },
      });
      expect(res.statusCode).toBe(200);
    }

    const { payload, headers } = multipartAudio(validAudio);
    const unattested = await app.inject({
      method: 'POST',
      url: '/v1/transcriptions',
      payload,
      remoteAddress: PROXY,
      headers: { ...headers, ...via },
    });
    expect(unattested.statusCode).toBe(401);
    expect(unattested.json().error).toBe('attestation_failed');
    expect(provider.calls).toBe(2);
    await app.close();
  });
});

describe('client addresses never reach the logs (RULES.md §3)', () => {
  it('logs a fallback reason, never an address, and throttles it', async () => {
    const logs = captureLogs();
    const app = await buildTestServer({
      config: { CHALLENGE_RATE_PER_IP: 1000, ...FLY },
      deps: { logDestination: logs.destination },
    });
    await challenge(app, OUTSIDER, { 'fly-client-ip': '198.51.100.1', 'x-forwarded-for': '192.0.2.9' });
    await challenge(app, OUTSIDER, { 'fly-client-ip': '198.51.100.1' });
    await challenge(app, PROXY, { 'fly-client-ip': 'garbage' });
    await challenge(app, PROXY, { 'fly-client-ip': '198.51.100.2' });
    const { payload, headers } = multipartAudio(validAudio);
    await app.inject({
      method: 'POST',
      url: '/v1/transcriptions',
      payload,
      remoteAddress: PROXY,
      headers: { ...headers, 'fly-client-ip': '198.51.100.3' },
    });
    await app.close();

    const raw = logs.raw();
    for (const addr of [OUTSIDER, PROXY, '198.51.100.1', '198.51.100.2', '198.51.100.3', '192.0.2.9', '127.0.0.1']) {
      expect(raw).not.toContain(addr);
    }
    const fallbacks = logs.records().filter((r) => r.msg === 'client ip fell back to socket peer');
    expect(fallbacks.map((r) => r.reason)).toEqual(['untrusted_peer', 'malformed_header']);
  });
});

describe('loadConfig client-IP rails', () => {
  const base = { PORT: '8787' } as NodeJS.ProcessEnv;
  const prod = {
    ...base,
    NODE_ENV: 'production',
    APP_ATTEST_REQUIRED: 'true',
    APP_ATTEST_APP_ID: 'ABCDE12345.com.astold.app',
    APP_ATTEST_DB_PATH: '/data/app-attest.db',
  } as NodeJS.ProcessEnv;

  it('defaults to socket with the Fly proxy range pre-filled', () => {
    const config = loadConfig(base);
    expect(config.CLIENT_IP_SOURCE).toBe('socket');
    expect(config.TRUSTED_PROXY_CIDRS).toBe('172.16.0.0/16');
  });

  it('refuses the removed TRUST_PROXY_HOPS in any environment', () => {
    expect(() => loadConfig({ ...base, TRUST_PROXY_HOPS: '1' })).toThrow(/TRUST_PROXY_HOPS/);
    expect(() => loadConfig({ ...prod, TRUST_PROXY_HOPS: '0' })).toThrow(/TRUST_PROXY_HOPS/);
  });

  it('refuses socket mode for a production relay running on Fly', () => {
    expect(() => loadConfig({ ...prod, FLY_APP_NAME: 'as-told-relay' })).toThrow(/CLIENT_IP_SOURCE/);
    expect(
      loadConfig({ ...prod, FLY_APP_NAME: 'as-told-relay', CLIENT_IP_SOURCE: 'fly' }).CLIENT_IP_SOURCE,
    ).toBe('fly');
  });

  it('refuses a malformed trust list at boot', () => {
    expect(() => loadConfig({ ...base, TRUSTED_PROXY_CIDRS: '0.0.0.0/0' })).toThrow(/TRUSTED_PROXY_CIDRS/);
    expect(() => loadConfig({ ...base, CLIENT_IP_SOURCE: 'xff' })).toThrow();
  });
});

describe('/health is outside client-IP resolution', () => {
  it('does not log a fallback for the health checker', async () => {
    const logs = captureLogs();
    const app = await buildTestServer({ config: FLY, deps: { logDestination: logs.destination } });
    expect((await app.inject({ method: 'GET', url: '/health', remoteAddress: OUTSIDER })).statusCode).toBe(200);
    await app.close();
    expect(logs.records().some((r) => r.msg === 'client ip fell back to socket peer')).toBe(false);
  });
});

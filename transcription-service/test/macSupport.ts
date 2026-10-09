import { generateKeyPairSync, sign, type KeyObject } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

/**
 * Test-only helpers for Mac auth: a signed AppTransaction from the TEST-ONLY chain in
 * `fixtures/mac/` (see its README), and a Mac-like P-256 client key.
 */

const here = dirname(fileURLToPath(import.meta.url));
const fixture = (name: string) => join(here, 'fixtures', 'mac', name);

export const TEST_ROOT = readFileSync(fixture('root.der'));
export const ROGUE_ROOT = readFileSync(fixture('rogue.der'));
const LEAF_KEY = readFileSync(fixture('leaf.key'), 'utf8');

function pemToB64(path: string): string {
  return readFileSync(path, 'utf8').replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
}
const X5C = [pemToB64(fixture('leaf.pem')), pemToB64(fixture('inter.pem')), pemToB64(fixture('root.pem'))];

export interface TestAppTransaction {
  bundleId?: string;
  appAppleId?: number;
  receiptType?: string;
  appTransactionId?: string;
  [k: string]: unknown;
}

/** An Apple-shaped signed AppTransaction, signed by the test leaf with an x5c chain to TEST_ROOT. */
export function signedAppTransaction(overrides: TestAppTransaction = {}): string {
  const payload = {
    receiptType: 'Production',
    appAppleId: 1234567890,
    bundleId: 'com.astold.app',
    applicationVersion: '1.2.0',
    receiptCreationDate: Date.now() - 60_000,
    originalPurchaseDate: Date.now() - 86_400_000,
    originalApplicationVersion: '1.0',
    appTransactionId: '704289572311475191',
    ...overrides,
  };
  const header = { alg: 'ES256', x5c: X5C };
  const enc = (o: unknown) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const signingInput = `${enc(header)}.${enc(payload)}`;
  const signature = sign('sha256', Buffer.from(signingInput), { key: LEAF_KEY, dsaEncoding: 'ieee-p1363' });
  return `${signingInput}.${signature.toString('base64url')}`;
}

/** Same payload, re-encoded without re-signing — a tampered transaction. */
export function tamper(jws: string, overrides: Record<string, unknown>): string {
  const [h, p, s] = jws.split('.');
  const payload = { ...JSON.parse(Buffer.from(p!, 'base64url').toString()), ...overrides };
  return `${h}.${Buffer.from(JSON.stringify(payload)).toString('base64url')}.${s}`;
}

/** A Mac-like client: P-256 key, SPKI DER public key, DER ECDSA signatures (CryptoKit's encodings). */
export class TestMacClient {
  readonly privateKey: KeyObject;
  readonly publicKeyB64: string;

  constructor() {
    const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
    this.privateKey = privateKey;
    this.publicKeyB64 = publicKey.export({ type: 'spki', format: 'der' }).toString('base64');
  }

  sign(message: string): string {
    return sign('sha256', Buffer.from(message, 'utf8'), { key: this.privateKey, dsaEncoding: 'der' }).toString(
      'base64',
    );
  }
}

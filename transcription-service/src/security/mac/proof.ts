import { createHash, createPublicKey, verify as cryptoVerify, type KeyObject } from 'node:crypto';

/**
 * Proof-of-possession messages for Mac clients (docs/m4.0-mac-voice-security.md §5).
 *
 * The Mac signs these with a per-install P-256 key (Secure Enclave where available). Each message is
 * a domain-separated, newline-joined UTF-8 string, so one signature can never be replayed as another
 * kind: a registration signature is not a request signature, and neither is an unenroll.
 *
 * **Byte-for-byte shared with the Mac client** (`Mac/MacRelayAuth.swift`). Change both or neither;
 * `test/macProof.test.ts` pins the exact strings.
 *
 * A key proves *possession*, never genuineness — the server cannot tell a Secure Enclave key from a
 * software key (§5e). Nothing here claims otherwise.
 */

export const REGISTER_DOMAIN = 'astold-mac-register-v1';
export const REQUEST_DOMAIN = 'astold-mac-request-v1';
export const UNENROLL_DOMAIN = 'astold-mac-unenroll-v1';

export function sha256Hex(data: Buffer | string): string {
  return createHash('sha256').update(data).digest('hex');
}

/** Stable key id: base64url(SHA-256(SPKI DER)). Derived, never chosen by the client. */
export function keyIdFor(spkiDer: Buffer): string {
  return createHash('sha256').update(spkiDer).digest('base64url');
}

export function registerMessage(challenge: string, signedAppTransaction: string, publicKeyB64: string): string {
  return [REGISTER_DOMAIN, challenge, sha256Hex(signedAppTransaction), publicKeyB64].join('\n');
}

/** Binds the signature to the exact audio bytes uploaded — a captured signature cannot carry other audio. */
export function requestMessage(challenge: string, audio: Buffer): string {
  return [REQUEST_DOMAIN, challenge, sha256Hex(audio)].join('\n');
}

export function unenrollMessage(challenge: string, keyId: string): string {
  return [UNENROLL_DOMAIN, challenge, keyId].join('\n');
}

export class ProofError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'ProofError';
  }
}

/** Parse a base64 SPKI DER P-256 public key. Anything else is refused. */
export function parseP256PublicKey(publicKeyB64: string): { key: KeyObject; der: Buffer } {
  let der: Buffer;
  try {
    der = Buffer.from(publicKeyB64, 'base64');
  } catch {
    throw new ProofError('malformed public key');
  }
  if (der.byteLength < 60 || der.byteLength > 200) throw new ProofError('malformed public key');
  let key: KeyObject;
  try {
    key = createPublicKey({ key: der, format: 'der', type: 'spki' });
  } catch {
    throw new ProofError('malformed public key');
  }
  const details = key.asymmetricKeyDetails;
  if (key.asymmetricKeyType !== 'ec' || details?.namedCurve !== 'prime256v1') {
    throw new ProofError('public key is not P-256');
  }
  return { key, der };
}

/** ECDSA P-256 / SHA-256 over the UTF-8 message, DER-encoded signature (CryptoKit `derRepresentation`). */
export function verifySignature(key: KeyObject, message: string, signatureB64: string): boolean {
  let signature: Buffer;
  try {
    signature = Buffer.from(signatureB64, 'base64');
  } catch {
    return false;
  }
  if (signature.byteLength < 8 || signature.byteLength > 80) return false;
  try {
    return cryptoVerify('sha256', Buffer.from(message, 'utf8'), { key, dsaEncoding: 'der' }, signature);
  } catch {
    return false;
  }
}

import { ChallengeCapacityError, ChallengeStore } from '../attestation.js';
import {
  accountHashFor,
  AppIdentityError,
  supportCodeFor,
  type AppTransactionVerifier,
} from './appIdentity.js';
import type { AppStatusSource } from './appStatus.js';
import type { MacRegistry } from './macRegistry.js';
import {
  keyIdFor,
  parseP256PublicKey,
  ProofError,
  registerMessage,
  requestMessage,
  unenrollMessage,
  verifySignature,
} from './proof.js';
import { createPublicKey } from 'node:crypto';

/**
 * Mac transcription access (docs/m4.0-mac-voice-security.md §5) — the Mac's counterpart to App Attest,
 * and deliberately weaker: it bounds abuse per Apple Account and per day; it does not prove a genuine
 * binary. iPhone App Attest is untouched by this file.
 *
 * Order of checks is cost order: a one-time challenge and a signature (cheap) before Apple
 * verification (certificate chain, possibly OCSP), and — on transcription — the key and challenge
 * **before** the audio body is read, the audio-bound signature after it, and both before any spend.
 */

export type MacAuthErrorCode =
  | 'invalid_request'
  | 'mac_auth_failed'
  | 'app_record_invalid'
  | 'reverify_required'
  | 'enrollment_limit'
  | 'status_unavailable'
  | 'challenge_capacity';

export class MacAuthError extends Error {
  constructor(
    readonly status: number,
    readonly code: MacAuthErrorCode,
    /** Our own text, for metadata logs. Never echoes client input. */
    readonly reason: string,
    readonly supportCode?: string,
  ) {
    super(reason);
    this.name = 'MacAuthError';
  }
}

export interface MacAuthPolicy {
  pepper: string;
  /** How long a verification stays good before the Mac must re-send its signed transaction. */
  reverifyAfterMs: number;
  /** How long existing enrollments keep working while Apple's status API is unreachable. */
  statusGraceMs: number;
  /** Whether a real Apple status source is configured (In-App Purchase key present). */
  onlineChecks: boolean;
}

export interface RegisterInput {
  signedAppTransaction: string;
  publicKey: string;
  challenge: string;
  signature: string;
}

export interface MacRequestHeaders {
  keyId?: string | undefined;
  challenge?: string | undefined;
  signature?: string | undefined;
}

/** What a request has proven before its body is read. */
export interface MacPreflight {
  keyId: string;
  accountHash: string;
  challenge: string;
  signature: string;
  publicKeyB64: string;
}

export class MacAuthService {
  constructor(
    private readonly identity: AppTransactionVerifier,
    private readonly status: AppStatusSource,
    private readonly registry: MacRegistry,
    private readonly challenges: ChallengeStore,
    private readonly policy: MacAuthPolicy,
    private readonly now: () => number = Date.now,
  ) {}

  issueChallenge(): { challenge: string; expiresAt: number } {
    try {
      return this.challenges.issue();
    } catch (err) {
      if (err instanceof ChallengeCapacityError) {
        throw new MacAuthError(503, 'challenge_capacity', 'challenge store full');
      }
      throw err;
    }
  }

  async register(input: RegisterInput): Promise<{ keyId: string; enrollment: 'enrolled' | 'existing' }> {
    if (!this.challenges.consume(input.challenge)) {
      throw new MacAuthError(401, 'mac_auth_failed', 'invalid or expired challenge');
    }
    let parsed: ReturnType<typeof parseP256PublicKey>;
    try {
      parsed = parseP256PublicKey(input.publicKey);
    } catch (err) {
      throw new MacAuthError(400, 'invalid_request', err instanceof ProofError ? err.message : 'bad key');
    }
    const message = registerMessage(input.challenge, input.signedAppTransaction, input.publicKey);
    if (!verifySignature(parsed.key, message, input.signature)) {
      throw new MacAuthError(401, 'mac_auth_failed', 'registration signature invalid');
    }

    let verified;
    try {
      verified = await this.identity.verify(input.signedAppTransaction);
    } catch (err) {
      throw new MacAuthError(
        401,
        'app_record_invalid',
        err instanceof AppIdentityError ? `identity: ${err.message}` : 'identity verification failed',
      );
    }

    const now = this.now();
    const accountHash = accountHashFor(this.policy.pepper, verified.appTransactionId);
    await this.refreshStatus(accountHash, verified.appTransactionId, verified.environment, now);

    const keyId = keyIdFor(parsed.der);
    const result = this.registry.enroll(accountHash, keyId, input.publicKey, now);
    if (result.kind === 'limit') {
      throw new MacAuthError(429, 'enrollment_limit', result.reason, supportCodeFor(accountHash));
    }
    return { keyId, enrollment: result.kind };
  }

  /**
   * Apple's verdict, applied (§5c). A fresh signed transaction just verified offline; this adds the
   * online status when an In-App Purchase key is configured, inside the grace period when Apple is
   * unreachable, and refuses a transaction Apple says does not exist.
   */
  private async refreshStatus(
    accountHash: string,
    appTransactionId: string,
    environment: Parameters<AppStatusSource['check']>[1],
    now: number,
  ): Promise<void> {
    const previous = this.registry.getAccount(accountHash);
    if (!this.policy.onlineChecks || environment === 'Development') {
      this.registry.recordVerification(accountHash, {
        status: 'ok',
        verifiedAt: now,
        ...(previous?.onlineOkAt !== undefined ? { onlineOkAt: previous.onlineOkAt } : {}),
      });
      return;
    }
    const verdict = await this.status.check(appTransactionId, environment);
    if (verdict === 'invalid') {
      this.registry.recordVerification(accountHash, { status: 'revoked', verifiedAt: now });
      throw new MacAuthError(401, 'app_record_invalid', 'apple: app transaction does not exist');
    }
    if (verdict === 'ok') {
      this.registry.recordVerification(accountHash, { status: 'ok', verifiedAt: now, onlineOkAt: now });
      return;
    }
    // Apple unreachable. A known-good account rides the grace period from its last good answer; a
    // never-checked one rests on the offline verification that just passed (§5c).
    const anchor = previous?.onlineOkAt;
    if (anchor !== undefined && now - anchor > this.policy.statusGraceMs) {
      throw new MacAuthError(503, 'status_unavailable', 'apple status unavailable past grace');
    }
    this.registry.recordVerification(accountHash, {
      status: previous?.status === 'revoked' ? 'revoked' : 'ok',
      verifiedAt: now,
      ...(anchor !== undefined ? { onlineOkAt: anchor } : {}),
    });
    if (previous?.status === 'revoked') {
      throw new MacAuthError(401, 'app_record_invalid', 'account previously revoked');
    }
  }

  /** Everything checkable before the audio is read. Consumes the challenge. */
  preflight(headers: MacRequestHeaders): MacPreflight {
    const { keyId, challenge, signature } = headers;
    if (!keyId || !challenge || !signature || keyId.length > 64 || signature.length > 200) {
      throw new MacAuthError(401, 'mac_auth_failed', 'missing proof');
    }
    if (!this.challenges.consume(challenge)) {
      throw new MacAuthError(401, 'mac_auth_failed', 'invalid or expired challenge');
    }
    const now = this.now();
    const key = this.registry.getKey(keyId, now);
    if (!key) throw new MacAuthError(401, 'mac_auth_failed', 'unknown key');
    const account = this.registry.getAccount(key.accountHash);
    if (!account || account.status === 'revoked') {
      throw new MacAuthError(401, 'app_record_invalid', 'account not valid');
    }
    if (now - account.verifiedAt > this.policy.reverifyAfterMs) {
      throw new MacAuthError(401, 'reverify_required', 'verification stale');
    }
    return { keyId, accountHash: key.accountHash, challenge, signature, publicKeyB64: key.publicKeyB64 };
  }

  /** The signature over this exact audio. Call after reading the body, before any spend. */
  verifyAudio(preflight: MacPreflight, audio: Buffer): void {
    const key = createPublicKey({ key: Buffer.from(preflight.publicKeyB64, 'base64'), format: 'der', type: 'spki' });
    if (!verifySignature(key, requestMessage(preflight.challenge, audio), preflight.signature)) {
      throw new MacAuthError(401, 'mac_auth_failed', 'request signature invalid');
    }
    this.registry.touch(preflight.keyId, this.now());
  }

  /** "Forget this Mac": frees this key's slot. Signed by the key itself, so nobody else can do it. */
  unenroll(input: { keyId: string; challenge: string; signature: string }): void {
    if (!this.challenges.consume(input.challenge)) {
      throw new MacAuthError(401, 'mac_auth_failed', 'invalid or expired challenge');
    }
    const key = this.registry.getKey(input.keyId, this.now());
    if (!key) throw new MacAuthError(401, 'mac_auth_failed', 'unknown key');
    const publicKey = createPublicKey({ key: Buffer.from(key.publicKeyB64, 'base64'), format: 'der', type: 'spki' });
    if (!verifySignature(publicKey, unenrollMessage(input.challenge, input.keyId), input.signature)) {
      throw new MacAuthError(401, 'mac_auth_failed', 'unenroll signature invalid');
    }
    this.registry.removeKey(input.keyId);
  }
}

/** The quota identity for a Mac account. Distinct namespace from iPhone install ids by construction. */
export function macQuotaIdentity(accountHash: string): string {
  return `mac:${accountHash}`;
}

import { readFileSync } from 'node:fs';
import { createHmac } from 'node:crypto';
import {
  Environment,
  SignedDataVerifier,
  VerificationException,
} from '@apple/app-store-server-library';

/**
 * Which app a Mac request comes from, established from Apple's signed `AppTransaction`
 * (docs/m4.0-mac-voice-security.md §3a, §5b).
 *
 * Verification is Apple's App Store Server Library — never hand-rolled JWS or x5c checks. Two of its
 * behaviours shape this file:
 *  - For the `Xcode` and `LocalTesting` environments it **skips signature verification** and only
 *    decodes. So this module never builds a verifier for those environments; only `Production` and
 *    `Sandbox` exist here, and `loadConfig` refuses anything else.
 *  - It checks `appAppleId` only in `Production`. Sandbox identities are checked here instead.
 *
 * The allowlist is server configuration (`MAC_APP_IDENTITIES`), never a bundle id in code.
 */

export type MacEnvironment = 'Production' | 'Sandbox';

export interface MacAppIdentity {
  environment: MacEnvironment;
  bundleId: string;
  /** Apple's numeric app id. Required: a bundle id alone is not an identity. */
  appAppleId: number;
}

export interface VerifiedAppTransaction {
  appTransactionId: string;
  environment: MacEnvironment | 'Development';
  bundleId: string;
}

export interface AppTransactionVerifier {
  verify(signedAppTransaction: string): Promise<VerifiedAppTransaction>;
}

export class AppIdentityError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'AppIdentityError';
  }
}

/** `Production:com.astold.app:1234567890,Sandbox:com.astold.app:1234567890` → identities. */
export function parseMacAppIdentities(raw: string | undefined): MacAppIdentity[] {
  if (!raw || !raw.trim()) return [];
  return raw.split(',').map((entry) => {
    const [environment, bundleId, appAppleId] = entry.trim().split(':');
    if (environment !== 'Production' && environment !== 'Sandbox') {
      throw new Error(`MAC_APP_IDENTITIES: environment must be Production or Sandbox, got "${environment}"`);
    }
    if (!bundleId || !/^[A-Za-z0-9.-]+$/.test(bundleId)) {
      throw new Error(`MAC_APP_IDENTITIES: invalid bundle id "${bundleId}"`);
    }
    const id = Number(appAppleId);
    if (!Number.isSafeInteger(id) || id <= 0) {
      throw new Error(`MAC_APP_IDENTITIES: appAppleId must be a positive integer for ${bundleId}`);
    }
    return { environment, bundleId, appAppleId: id };
  });
}

/** Apple-verified identities only. One library verifier per allowlisted identity. */
export class AppleAppTransactionVerifier implements AppTransactionVerifier {
  private readonly verifiers: { identity: MacAppIdentity; verifier: SignedDataVerifier }[];

  constructor(rootCertificates: Buffer[], identities: MacAppIdentity[], enableOnlineChecks: boolean) {
    if (identities.length === 0) throw new Error('no Mac app identities configured');
    if (rootCertificates.length === 0) throw new Error('no Apple root certificates configured');
    this.verifiers = identities.map((identity) => ({
      identity,
      verifier: new SignedDataVerifier(
        rootCertificates,
        enableOnlineChecks,
        identity.environment === 'Production' ? Environment.PRODUCTION : Environment.SANDBOX,
        identity.bundleId,
        identity.appAppleId,
      ),
    }));
  }

  async verify(signedAppTransaction: string): Promise<VerifiedAppTransaction> {
    if (typeof signedAppTransaction !== 'string' || signedAppTransaction.length > 16_384) {
      throw new AppIdentityError('malformed app transaction');
    }
    let lastReason = 'no matching identity';
    for (const { identity, verifier } of this.verifiers) {
      try {
        const decoded = await verifier.verifyAndDecodeAppTransaction(signedAppTransaction);
        // The library checks appAppleId only in Production; hold Sandbox to the same allowlist when
        // the transaction carries one.
        if (decoded.appAppleId !== undefined && decoded.appAppleId !== identity.appAppleId) {
          lastReason = 'app id mismatch';
          continue;
        }
        if (!decoded.appTransactionId) throw new AppIdentityError('missing appTransactionId');
        return {
          appTransactionId: decoded.appTransactionId,
          environment: identity.environment,
          bundleId: identity.bundleId,
        };
      } catch (err) {
        if (err instanceof AppIdentityError) throw err;
        lastReason =
          err instanceof VerificationException ? `verification status ${err.status}` : 'verification failed';
      }
    }
    throw new AppIdentityError(lastReason);
  }
}

const DEV_IDENTITY = /^dev-identity:([A-Za-z0-9-]{8,64})$/;

/**
 * Local-development identity, for Mac builds that cannot obtain an `AppTransaction` at all
 * (measured 2026-10-09: a dev-signed Mac build launched outside Xcode gets `StoreKitError.unknown`).
 *
 * Accepts `dev-identity:<opaque id>` and nothing else. **Never** available in production:
 * `loadConfig` refuses `MAC_DEV_ACCEPT_UNSIGNED=true` whenever `NODE_ENV=production`, and
 * `makeAppTransactionVerifier` re-checks it so a wiring mistake cannot open it either.
 */
export class DevelopmentIdentityVerifier implements AppTransactionVerifier {
  async verify(token: string): Promise<VerifiedAppTransaction> {
    const match = (token ?? '').match(DEV_IDENTITY);
    if (!match) throw new AppIdentityError('not a development identity');
    return { appTransactionId: `dev-${match[1]}`, environment: 'Development', bundleId: 'development' };
  }
}

/** Tries Apple first, then (development only) the dev identity. */
class ChainedVerifier implements AppTransactionVerifier {
  constructor(private readonly verifiers: AppTransactionVerifier[]) {}
  async verify(token: string): Promise<VerifiedAppTransaction> {
    let last: unknown = new AppIdentityError('no verifier');
    for (const v of this.verifiers) {
      try {
        return await v.verify(token);
      } catch (err) {
        last = err;
      }
    }
    throw last instanceof AppIdentityError ? last : new AppIdentityError('verification failed');
  }
}

export function loadAppleRootCertificates(paths: string[]): Buffer[] {
  return paths.map((p) => readFileSync(p));
}

export function makeAppTransactionVerifier(options: {
  nodeEnv: string;
  identities: MacAppIdentity[];
  rootCertificates: Buffer[];
  enableOnlineChecks: boolean;
  acceptDevelopmentIdentity: boolean;
}): AppTransactionVerifier {
  if (options.acceptDevelopmentIdentity && options.nodeEnv === 'production') {
    throw new Error('development Mac identities can never be accepted in production');
  }
  const chain: AppTransactionVerifier[] = [];
  if (options.identities.length > 0) {
    chain.push(
      new AppleAppTransactionVerifier(options.rootCertificates, options.identities, options.enableOnlineChecks),
    );
  }
  if (options.acceptDevelopmentIdentity) chain.push(new DevelopmentIdentityVerifier());
  if (chain.length === 0) throw new Error('Mac voice enabled with no way to verify an app identity');
  return chain.length === 1 ? chain[0]! : new ChainedVerifier(chain);
}

/**
 * The account key used for quota and enrollment: HMAC-SHA256(pepper, appTransactionId). A plain hash
 * of a numeric id is brute-forceable; the pepper is a server secret. The raw id is never stored or logged.
 */
export function accountHashFor(pepper: string, appTransactionId: string): string {
  return createHmac('sha256', pepper).update(appTransactionId).digest('hex');
}

/** What a locked-out user reads to support: a prefix of the account hash, never the raw id. */
export function supportCodeFor(accountHash: string): string {
  const s = accountHash.slice(0, 12).toUpperCase();
  return `${s.slice(0, 4)}-${s.slice(4, 8)}-${s.slice(8, 12)}`;
}

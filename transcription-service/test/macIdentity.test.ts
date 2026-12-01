import { describe, expect, it } from 'vitest';
import {
  AppIdentityError,
  AppleAppTransactionVerifier,
  DevelopmentIdentityVerifier,
  accountHashFor,
  makeAppTransactionVerifier,
  parseMacAppIdentities,
  supportCodeFor,
  type MacAppIdentity,
} from '../src/security/mac/appIdentity.js';
import { ROGUE_ROOT, TEST_ROOT, signedAppTransaction, tamper } from './macSupport.js';

// Apple's App Store Server Library does the verifying here, for real, against a TEST-ONLY root
// (fixtures/mac/README.md). Nothing about signature or chain checking is mocked.

const PROD: MacAppIdentity = { environment: 'Production', bundleId: 'com.astold.app', appAppleId: 1234567890 };
const SANDBOX: MacAppIdentity = { environment: 'Sandbox', bundleId: 'com.astold.app', appAppleId: 1234567890 };

const verifier = (identities: MacAppIdentity[], roots = [TEST_ROOT]) =>
  new AppleAppTransactionVerifier(roots, identities, false);

describe('Mac app identity — Apple-signed AppTransaction', () => {
  it('accepts a correctly signed transaction for an allowlisted identity', async () => {
    const result = await verifier([PROD]).verify(signedAppTransaction());
    expect(result).toEqual({
      appTransactionId: '704289572311475191',
      environment: 'Production',
      bundleId: 'com.astold.app',
    });
  });

  it('rejects the provisional Mac bundle id when only com.astold.app is allowlisted, and vice versa', async () => {
    await expect(
      verifier([PROD]).verify(signedAppTransaction({ bundleId: 'com.astold.app.macos' })),
    ).rejects.toBeInstanceOf(AppIdentityError);
    const macOnly = { ...PROD, bundleId: 'com.astold.app.macos' };
    await expect(verifier([macOnly]).verify(signedAppTransaction())).rejects.toBeInstanceOf(AppIdentityError);
  });

  it('rejects a wrong Apple app id in Production', async () => {
    await expect(verifier([PROD]).verify(signedAppTransaction({ appAppleId: 999 }))).rejects.toBeInstanceOf(
      AppIdentityError,
    );
  });

  it('holds Sandbox to the app id too (the library only checks it in Production)', async () => {
    await expect(
      verifier([SANDBOX]).verify(signedAppTransaction({ receiptType: 'Sandbox', appAppleId: 999 })),
    ).rejects.toThrow(/app id mismatch/);
    await expect(
      verifier([SANDBOX]).verify(signedAppTransaction({ receiptType: 'Sandbox' })),
    ).resolves.toMatchObject({ environment: 'Sandbox' });
  });

  it('a Sandbox transaction is refused by a Production-only relay', async () => {
    await expect(
      verifier([PROD]).verify(signedAppTransaction({ receiptType: 'Sandbox' })),
    ).rejects.toBeInstanceOf(AppIdentityError);
  });

  describe('production relay allowlisting Production + its App Review Sandbox mirror', () => {
    const both = () => verifier([PROD, SANDBOX]);

    it('accepts a signed Production transaction as Production', async () => {
      await expect(both().verify(signedAppTransaction())).resolves.toMatchObject({ environment: 'Production' });
    });

    it('accepts a signed Sandbox (App Review) transaction as Sandbox, so status checks hit the Sandbox API', async () => {
      await expect(both().verify(signedAppTransaction({ receiptType: 'Sandbox' }))).resolves.toMatchObject({
        environment: 'Sandbox',
      });
    });

    it('still refuses tampered, untrusted-root, Xcode, wrong-bundle and wrong-app-id transactions', async () => {
      const refused = [
        both().verify(tamper(signedAppTransaction({ receiptType: 'Sandbox' }), { appTransactionId: '1' })),
        verifier([PROD, SANDBOX], [ROGUE_ROOT]).verify(signedAppTransaction({ receiptType: 'Sandbox' })),
        both().verify(signedAppTransaction({ receiptType: 'Xcode' })),
        both().verify(signedAppTransaction({ receiptType: 'Sandbox', bundleId: 'com.other.app' })),
        both().verify(signedAppTransaction({ receiptType: 'Sandbox', appAppleId: 999 })),
        both().verify(signedAppTransaction({ appAppleId: 999 })),
        both().verify('dev-identity:abcdefgh-1234'),
      ];
      for (const attempt of refused) await expect(attempt).rejects.toBeInstanceOf(AppIdentityError);
    });
  });

  it('a tampered payload fails signature verification', async () => {
    const forged = tamper(signedAppTransaction(), { appTransactionId: '1' });
    await expect(verifier([PROD]).verify(forged)).rejects.toBeInstanceOf(AppIdentityError);
  });

  it('a chain that does not lead to a trusted root is refused', async () => {
    await expect(verifier([PROD], [ROGUE_ROOT]).verify(signedAppTransaction())).rejects.toBeInstanceOf(
      AppIdentityError,
    );
  });

  it('an Xcode-environment transaction is refused — the library would not verify its signature', async () => {
    await expect(
      verifier([PROD, SANDBOX]).verify(signedAppTransaction({ receiptType: 'Xcode' })),
    ).rejects.toBeInstanceOf(AppIdentityError);
  });

  it('missing appTransactionId is refused', async () => {
    await expect(
      verifier([PROD]).verify(signedAppTransaction({ appTransactionId: undefined })),
    ).rejects.toBeInstanceOf(AppIdentityError);
  });

  it('garbage and oversized input are refused without throwing anything else', async () => {
    await expect(verifier([PROD]).verify('not.a.jws')).rejects.toBeInstanceOf(AppIdentityError);
    await expect(verifier([PROD]).verify('x'.repeat(20_000))).rejects.toBeInstanceOf(AppIdentityError);
  });
});

describe('Mac app identity — configuration rails', () => {
  it('parses the allowlist and refuses Xcode / LocalTesting / missing app ids', () => {
    expect(parseMacAppIdentities('Production:com.astold.app:1234567890,Sandbox:com.astold.app:1234567890')).toEqual([
      PROD,
      SANDBOX,
    ]);
    expect(() => parseMacAppIdentities('Xcode:com.astold.app:1')).toThrow();
    expect(() => parseMacAppIdentities('LocalTesting:com.astold.app:1')).toThrow();
    expect(() => parseMacAppIdentities('Production:com.astold.app')).toThrow();
    expect(() => parseMacAppIdentities('Production:com.astold.app:0')).toThrow();
  });

  it('development identities can never be accepted in production', () => {
    expect(() =>
      makeAppTransactionVerifier({
        nodeEnv: 'production',
        identities: [PROD],
        rootCertificates: [TEST_ROOT],
        enableOnlineChecks: false,
        acceptDevelopmentIdentity: true,
      }),
    ).toThrow(/never be accepted in production/);
  });

  it('refuses to build with no identity source at all', () => {
    expect(() =>
      makeAppTransactionVerifier({
        nodeEnv: 'development',
        identities: [],
        rootCertificates: [],
        enableOnlineChecks: false,
        acceptDevelopmentIdentity: false,
      }),
    ).toThrow();
  });

  it('the development identity accepts only its exact shape', async () => {
    const dev = new DevelopmentIdentityVerifier();
    await expect(dev.verify('dev-identity:3F2A9C1E-0000-4000-8000-000000000001')).resolves.toMatchObject({
      environment: 'Development',
    });
    await expect(dev.verify(signedAppTransaction())).rejects.toBeInstanceOf(AppIdentityError);
    await expect(dev.verify('dev-identity:short')).rejects.toBeInstanceOf(AppIdentityError);
  });

  it('account hashes are keyed by the pepper and never equal the raw id', () => {
    const a = accountHashFor('pepper-one', '704289572311475191');
    const b = accountHashFor('pepper-two', '704289572311475191');
    expect(a).not.toEqual(b);
    expect(a).not.toContain('704289572311475191');
    expect(supportCodeFor(a)).toMatch(/^[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$/);
  });
});

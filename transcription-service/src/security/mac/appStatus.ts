import {
  APIException,
  AppStoreServerAPIClient,
  Environment,
  SignedDataVerifier,
} from '@apple/app-store-server-library';
import { readFileSync } from 'node:fs';
import type { MacEnvironment } from './appIdentity.js';

/**
 * Whether Apple still recognises an app transaction (docs/m4.0-mac-voice-security.md §5c).
 *
 * Uses the App Store Server API **Get App Transaction Info** through Apple's library, authenticated
 * with the dedicated **In-App Purchase key** (App Store Connect → Users and Access → Integrations →
 * In-App Purchase). That key is a server secret: it lives only in the relay's secret store, never in
 * the app, the repository, logs, or documents.
 *
 * - `ok`: Apple returned a signed app transaction that verifies.
 * - `invalid`: Apple says the transaction does not exist (`AppTransactionDoesNotExist`, 4040019).
 * - `unavailable`: anything else — network, 5xx, rate limit. The caller applies the grace period;
 *   an Apple outage is not a reason to lock everyone out, and not a reason to trust forever either.
 */
export type AppStatus = 'ok' | 'invalid' | 'unavailable';

export interface AppStatusSource {
  check(appTransactionId: string, environment: MacEnvironment | 'Development'): Promise<AppStatus>;
}

/** Used when no In-App Purchase key is configured: offline signature verification only. */
export class NoStatusSource implements AppStatusSource {
  async check(): Promise<AppStatus> {
    return 'unavailable';
  }
}

const APP_TRANSACTION_DOES_NOT_EXIST = 4040019;

export interface AppleStatusConfig {
  privateKeyPath: string;
  keyId: string;
  issuerId: string;
  bundleId: string;
  rootCertificates: Buffer[];
  appAppleId: number;
}

export class AppleAppStatusSource implements AppStatusSource {
  private readonly clients = new Map<MacEnvironment, AppStoreServerAPIClient>();
  private readonly verifiers = new Map<MacEnvironment, SignedDataVerifier>();

  constructor(config: AppleStatusConfig) {
    const signingKey = readFileSync(config.privateKeyPath, 'utf8');
    for (const env of ['Production', 'Sandbox'] as const) {
      const environment = env === 'Production' ? Environment.PRODUCTION : Environment.SANDBOX;
      this.clients.set(
        env,
        new AppStoreServerAPIClient(signingKey, config.keyId, config.issuerId, config.bundleId, environment),
      );
      this.verifiers.set(
        env,
        new SignedDataVerifier(config.rootCertificates, true, environment, config.bundleId, config.appAppleId),
      );
    }
  }

  async check(appTransactionId: string, environment: MacEnvironment | 'Development'): Promise<AppStatus> {
    if (environment === 'Development') return 'ok';
    try {
      const response = await this.clients.get(environment)!.getAppTransactionInfo(appTransactionId);
      if (!response.signedAppTransactionInfo) return 'unavailable';
      await this.verifiers.get(environment)!.verifyAndDecodeAppTransaction(response.signedAppTransactionInfo);
      return 'ok';
    } catch (err) {
      if (err instanceof APIException && err.apiError === APP_TRANSACTION_DOES_NOT_EXIST) return 'invalid';
      return 'unavailable';
    }
  }
}

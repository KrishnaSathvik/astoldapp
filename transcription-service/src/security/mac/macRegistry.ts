import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { DatabaseSync } from 'node:sqlite';

/**
 * Durable registry of Mac proof-of-possession keys, enrollments, and app-record status
 * (docs/m4.0-mac-voice-security.md §5a, §5c, §5d).
 *
 * Content-free and anonymous: an account is an HMAC of the `appTransactionID` (never the id itself),
 * a key is its public key and a derived id, and timestamps. Nothing note- or audio-derived.
 *
 * **No eviction, ever.** A copied `AppTransaction` can only enroll into free slots, at a bounded rate,
 * and can never remove an existing key (threat T8). Slots free themselves only by:
 *  1. idle expiry (`idleMs` without a successful request),
 *  2. the Mac itself un-enrolling (signed by its own key — "Forget this Mac"), or
 *  3. an operator support reset (`resetAccountByPrefix`), reached from the support code the app shows.
 */

export interface MacKey {
  keyId: string;
  accountHash: string;
  publicKeyB64: string;
  enrolledAt: number;
  lastUsedAt: number;
}

export interface EnrollmentPolicy {
  maxActiveKeys: number;
  maxPerDay: number;
  maxPer30Days: number;
  idleMs: number;
}

export type EnrollResult =
  | { kind: 'enrolled'; key: MacKey }
  /** The same public key again — idempotent, no new slot, no enrollment counted. */
  | { kind: 'existing'; key: MacKey }
  | { kind: 'limit'; reason: 'slots_full' | 'too_many_enrollments' };

export type AccountStatus = 'ok' | 'revoked';

export interface AccountRecord {
  status: AccountStatus;
  /** Last successful identity verification (Apple-signed transaction re-checked). Drives re-verify. */
  verifiedAt: number;
  /** Last time Apple's *online* status answered `ok`, or `undefined` if never. Drives the grace period. */
  onlineOkAt?: number;
}

export interface MacRegistry {
  getKey(keyId: string, now?: number): MacKey | undefined;
  enroll(accountHash: string, keyId: string, publicKeyB64: string, now?: number): EnrollResult;
  touch(keyId: string, now?: number): void;
  /** Self-unenroll. Returns whether a key was removed. */
  removeKey(keyId: string): boolean;
  /** Operator support reset by support-code prefix. Refuses ambiguous prefixes. */
  resetAccountByPrefix(prefix: string): { removedKeys: number } | { error: 'not_found' | 'ambiguous' };
  activeKeyCount(accountHash: string, now?: number): number;
  getAccount(accountHash: string): AccountRecord | undefined;
  recordVerification(accountHash: string, record: AccountRecord): void;
  close(): void;
}

const DAY = 24 * 60 * 60 * 1000;

export class SqliteMacRegistry implements MacRegistry {
  private readonly db: DatabaseSync;

  constructor(
    path: string,
    private readonly policy: EnrollmentPolicy,
  ) {
    if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
    this.db = new DatabaseSync(path);
    this.run('PRAGMA journal_mode = WAL');
    this.run('PRAGMA synchronous = FULL');
    this.run('PRAGMA busy_timeout = 5000');
    this.run(`CREATE TABLE IF NOT EXISTS mac_keys (
        key_id        TEXT    PRIMARY KEY,
        account_hash  TEXT    NOT NULL,
        public_key    TEXT    NOT NULL,
        enrolled_at   INTEGER NOT NULL,
        last_used_at  INTEGER NOT NULL
      )`);
    this.run('CREATE INDEX IF NOT EXISTS mac_keys_account ON mac_keys(account_hash)');
    this.run(`CREATE TABLE IF NOT EXISTS mac_enrollments (
        account_hash  TEXT    NOT NULL,
        at            INTEGER NOT NULL
      )`);
    this.run('CREATE INDEX IF NOT EXISTS mac_enrollments_account ON mac_enrollments(account_hash, at)');
    this.run(`CREATE TABLE IF NOT EXISTS mac_accounts (
        account_hash       TEXT    PRIMARY KEY,
        status             TEXT    NOT NULL,
        verified_at        INTEGER NOT NULL,
        online_ok_at       INTEGER
      )`);
  }

  /** One statement, no results. */
  private run(sql: string, ...params: (string | number | null)[]) {
    return this.db.prepare(sql).run(...params);
  }

  private count(sql: string, ...params: (string | number)[]): number {
    return Number((this.db.prepare(sql).get(...params) as { n: number }).n);
  }

  /** Writes take the lock before they read, as the usage stores do (`voiceUsage.ts`). */
  private transaction<T>(body: () => T): T {
    this.run('BEGIN IMMEDIATE');
    try {
      const result = body();
      this.run('COMMIT');
      return result;
    } catch (err) {
      try {
        this.run('ROLLBACK');
      } catch {
        // no open transaction
      }
      throw err;
    }
  }

  private isActive(lastUsedAt: number, now: number): boolean {
    return now - lastUsedAt < this.policy.idleMs;
  }

  getKey(keyId: string, now: number = Date.now()): MacKey | undefined {
    const row = this.db.prepare('SELECT * FROM mac_keys WHERE key_id = ?').get(keyId) as
      | Record<string, unknown>
      | undefined;
    if (!row) return undefined;
    const key = rowToKey(row);
    // An idle-expired key is gone in effect: it no longer authenticates, and its slot is free.
    return this.isActive(key.lastUsedAt, now) ? key : undefined;
  }

  activeKeyCount(accountHash: string, now: number = Date.now()): number {
    return this.count(
      'SELECT COUNT(*) AS n FROM mac_keys WHERE account_hash = ? AND last_used_at > ?',
      accountHash,
      now - this.policy.idleMs,
    );
  }

  enroll(accountHash: string, keyId: string, publicKeyB64: string, now: number = Date.now()): EnrollResult {
    return this.transaction((): EnrollResult => {
      // Expired keys and old enrollment records go first, so they never count against anyone.
      this.run('DELETE FROM mac_keys WHERE account_hash = ? AND last_used_at <= ?', accountHash, now - this.policy.idleMs);
      this.run('DELETE FROM mac_enrollments WHERE at <= ?', now - 30 * DAY);

      const existing = this.db.prepare('SELECT * FROM mac_keys WHERE key_id = ?').get(keyId) as
        | Record<string, unknown>
        | undefined;
      if (existing) {
        const key = rowToKey(existing);
        // A key id is derived from its public key, so a mismatch is a forged id, never a reinstall.
        if (key.accountHash !== accountHash || key.publicKeyB64 !== publicKeyB64) {
          return { kind: 'limit', reason: 'slots_full' };
        }
        return { kind: 'existing', key };
      }

      const active = this.count('SELECT COUNT(*) AS n FROM mac_keys WHERE account_hash = ?', accountHash);
      if (active >= this.policy.maxActiveKeys) return { kind: 'limit', reason: 'slots_full' };

      const lastDay = this.count(
        'SELECT COUNT(*) AS n FROM mac_enrollments WHERE account_hash = ? AND at > ?',
        accountHash,
        now - DAY,
      );
      const last30 = this.count(
        'SELECT COUNT(*) AS n FROM mac_enrollments WHERE account_hash = ? AND at > ?',
        accountHash,
        now - 30 * DAY,
      );
      if (lastDay >= this.policy.maxPerDay || last30 >= this.policy.maxPer30Days) {
        return { kind: 'limit', reason: 'too_many_enrollments' };
      }

      this.run(
        'INSERT INTO mac_keys (key_id, account_hash, public_key, enrolled_at, last_used_at) VALUES (?, ?, ?, ?, ?)',
        keyId,
        accountHash,
        publicKeyB64,
        now,
        now,
      );
      this.run('INSERT INTO mac_enrollments (account_hash, at) VALUES (?, ?)', accountHash, now);
      return { kind: 'enrolled', key: { keyId, accountHash, publicKeyB64, enrolledAt: now, lastUsedAt: now } };
    });
  }

  touch(keyId: string, now: number = Date.now()): void {
    this.run('UPDATE mac_keys SET last_used_at = ? WHERE key_id = ?', now, keyId);
  }

  removeKey(keyId: string): boolean {
    return Number(this.run('DELETE FROM mac_keys WHERE key_id = ?', keyId).changes) > 0;
  }

  resetAccountByPrefix(prefix: string): { removedKeys: number } | { error: 'not_found' | 'ambiguous' } {
    const normalized = prefix.replace(/-/g, '').toLowerCase();
    if (!/^[0-9a-f]{12}$/.test(normalized)) return { error: 'not_found' };
    const accounts = this.db
      .prepare(
        `SELECT DISTINCT account_hash FROM mac_keys WHERE substr(account_hash, 1, 12) = ?
         UNION SELECT account_hash FROM mac_accounts WHERE substr(account_hash, 1, 12) = ?`,
      )
      .all(normalized, normalized) as { account_hash: string }[];
    if (accounts.length === 0) return { error: 'not_found' };
    if (accounts.length > 1) return { error: 'ambiguous' };
    const hash = accounts[0]!.account_hash;
    return this.transaction(() => {
      const removed = Number(this.run('DELETE FROM mac_keys WHERE account_hash = ?', hash).changes);
      // A support reset also clears the enrollment window, so the user can enroll straight away.
      this.run('DELETE FROM mac_enrollments WHERE account_hash = ?', hash);
      return { removedKeys: removed };
    });
  }

  getAccount(accountHash: string): AccountRecord | undefined {
    const row = this.db
      .prepare('SELECT status, verified_at, online_ok_at FROM mac_accounts WHERE account_hash = ?')
      .get(accountHash) as { status: string; verified_at: number; online_ok_at: number | null } | undefined;
    if (!row) return undefined;
    return {
      status: row.status === 'revoked' ? 'revoked' : 'ok',
      verifiedAt: Number(row.verified_at),
      ...(row.online_ok_at !== null ? { onlineOkAt: Number(row.online_ok_at) } : {}),
    };
  }

  recordVerification(accountHash: string, record: AccountRecord): void {
    this.run(
      `INSERT INTO mac_accounts (account_hash, status, verified_at, online_ok_at) VALUES (?, ?, ?, ?)
       ON CONFLICT(account_hash) DO UPDATE SET status = excluded.status,
         verified_at = excluded.verified_at, online_ok_at = excluded.online_ok_at`,
      accountHash,
      record.status,
      record.verifiedAt,
      record.onlineOkAt ?? null,
    );
  }

  close(): void {
    this.db.close();
  }
}

function rowToKey(row: Record<string, unknown>): MacKey {
  return {
    keyId: String(row.key_id),
    accountHash: String(row.account_hash),
    publicKeyB64: String(row.public_key),
    enrolledAt: Number(row.enrolled_at),
    lastUsedAt: Number(row.last_used_at),
  };
}

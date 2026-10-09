import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { DatabaseSync } from 'node:sqlite';

/**
 * Global daily voice budget (hardening A5) — one relay-wide counter of measured audio seconds per UTC
 * day, checked right before the per-install monthly allowance.
 *
 * What it is: an *estimated provider-spend* control. The provider bills per audio minute, and the
 * relay measures every recording's duration from the container before the paid call
 * (src/media/audioDuration.ts), so seconds-per-day is a close proxy for transcription spend per day.
 * The per-install controls (rate limit, MAX_DURATION_SECONDS, MONTHLY_VOICE_SECONDS) bound each
 * install; this bounds the *sum* — the case where many installs, or many freshly attested keys, spend
 * at once.
 *
 * What it is NOT: an absolute ceiling on the infrastructure bill. Hosting, egress, provider-side
 * rounding, retries the provider bills that we never see, and price changes all sit outside it.
 *
 * Soft ceiling, the same semantics as the monthly allowance: the question is "is today under the
 * budget?", never "does today have room for this recording?", so a recording admitted under the
 * budget finishes whole. The overshoot is therefore at most one recording past the line (each bounded
 * by MAX_DURATION_SECONDS): reservations are serialised, so only the one that crosses is admitted.
 *
 * Privacy: the table holds a UTC day, a number of seconds, and a timestamp. No identity, hashed or
 * otherwise, and nothing derived from what was said (RULES.md §3).
 */

/** UTC calendar day, e.g. `2026-10-08`. */
export type Day = string;

/** The daily ledgers that may exist. A closed list, because the name is used as a table name. */
export const DAILY_LEDGERS = ['voice_daily_budget', 'mac_daily_budget'] as const;
export type DailyLedger = (typeof DAILY_LEDGERS)[number];

export type DailyReserveResult = { allowed: true; day: Day } | { allowed: false };

export interface DailyVoiceBudget {
  /** Charge `seconds` against today unless today is already at the budget. */
  reserve(seconds: number, now?: number): DailyReserveResult;
  /** Give back a reservation that produced no transcript (or that the monthly allowance refused). */
  refund(day: Day, seconds: number): void;
  close(): void;
}

/** Rows older than this are pruned; long enough to read back a month of history while debugging. */
export const DAILY_BUDGET_RETENTION_DAYS = 40;

export function dayFor(now: number): Day {
  return new Date(now).toISOString().slice(0, 10);
}

function cutoffDay(now: number): Day {
  return dayFor(now - DAILY_BUDGET_RETENTION_DAYS * 86_400_000);
}

/** Non-durable store — tests and the dev bypass. Resets on restart, so it enforces nothing durable. */
export class MemoryDailyVoiceBudget implements DailyVoiceBudget {
  private readonly used = new Map<Day, number>();

  constructor(private readonly budgetSeconds: number) {}

  reserve(seconds: number, now: number = Date.now()): DailyReserveResult {
    const day = dayFor(now);
    const cutoff = cutoffDay(now);
    for (const key of this.used.keys()) if (key < cutoff) this.used.delete(key);

    const used = this.used.get(day) ?? 0;
    if (used >= this.budgetSeconds) return { allowed: false };
    this.used.set(day, used + seconds);
    return { allowed: true, day };
  }

  refund(day: Day, seconds: number): void {
    const used = this.used.get(day);
    if (used === undefined) return;
    this.used.set(day, Math.max(0, used - seconds));
  }

  /** Seconds charged against `day` — for tests only. */
  usedOn(day: Day): number {
    return this.used.get(day) ?? 0;
  }

  /** Days currently held — for tests only. */
  days(): Day[] {
    return [...this.used.keys()];
  }

  close(): void {
    this.used.clear();
  }
}

/**
 * SQLite-backed store in the same file as the attested-key registry and the monthly allowance — a
 * third table, not a third service. `BEGIN IMMEDIATE` takes the write lock before the read, exactly as
 * in voiceUsage.ts, so a read-then-write pair cannot interleave with another connection's.
 */
export class SqliteDailyVoiceBudget implements DailyVoiceBudget {
  private readonly db: DatabaseSync;
  /** Prune once per UTC day, not once per request. */
  private lastPrunedDay: Day | undefined;

  /**
   * `table` selects the ledger. The relay-wide budget is `voice_daily_budget`; the Mac sub-budget
   * (`docs/m4.0-mac-voice-security.md` §4) is `mac_daily_budget` in the same file, so one ledger
   * reaching its ceiling never spends the other's. Only these two names are accepted — the value is
   * interpolated into SQL.
   */
  constructor(
    path: string,
    private readonly budgetSeconds: number,
    private readonly table: DailyLedger = 'voice_daily_budget',
  ) {
    if (!DAILY_LEDGERS.includes(table)) throw new Error(`unknown daily ledger ${table}`);
    if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
    this.db = new DatabaseSync(path);
    this.db.exec('PRAGMA journal_mode = WAL');
    this.db.exec('PRAGMA synchronous = FULL');
    this.db.exec('PRAGMA busy_timeout = 5000');
    this.db.exec(`
      CREATE TABLE IF NOT EXISTS ${this.table} (
        day          TEXT    PRIMARY KEY,
        used_seconds REAL    NOT NULL,
        updated_at   INTEGER NOT NULL
      )
    `);
  }

  reserve(seconds: number, now: number = Date.now()): DailyReserveResult {
    const day = dayFor(now);

    this.db.exec('BEGIN IMMEDIATE');
    try {
      if (this.lastPrunedDay !== day) {
        this.db.prepare(`DELETE FROM ${this.table} WHERE day < ?`).run(cutoffDay(now));
      }

      const row = this.db
        .prepare(`SELECT used_seconds FROM ${this.table} WHERE day = ?`)
        .get(day) as { used_seconds: number } | undefined;
      const used = row ? Number(row.used_seconds) : 0;

      if (used >= this.budgetSeconds) {
        this.db.exec('COMMIT'); // keeps the prune; nothing else was written
        this.lastPrunedDay = day;
        return { allowed: false };
      }

      this.db
        .prepare(
          `INSERT INTO ${this.table} (day, used_seconds, updated_at)
           VALUES (?, ?, ?)
           ON CONFLICT(day) DO UPDATE SET
             used_seconds = used_seconds + excluded.used_seconds,
             updated_at   = excluded.updated_at`,
        )
        .run(day, seconds, now);

      this.db.exec('COMMIT');
      this.lastPrunedDay = day;
      return { allowed: true, day };
    } catch (err) {
      try {
        this.db.exec('ROLLBACK');
      } catch {
        // No open transaction (BEGIN itself failed); the original error is the one that matters.
      }
      throw err;
    }
  }

  refund(day: Day, seconds: number): void {
    // Clamped at zero so a refund can never mint budget, and scoped to the day the reservation was
    // made — a request straddling midnight UTC must not credit the new day.
    this.db
      .prepare(
        `UPDATE ${this.table}
            SET used_seconds = MAX(0, used_seconds - ?), updated_at = ?
          WHERE day = ?`,
      )
      .run(seconds, Date.now(), day);
  }

  /** Seconds charged against `day` — for tests only. */
  usedOn(day: Day): number {
    const row = this.db
      .prepare(`SELECT used_seconds FROM ${this.table} WHERE day = ?`)
      .get(day) as { used_seconds: number } | undefined;
    return row ? Number(row.used_seconds) : 0;
  }

  /** Days currently held — for tests only. */
  days(): Day[] {
    return (this.db.prepare(`SELECT day FROM ${this.table} ORDER BY day`).all() as {
      day: string;
    }[]).map((r) => r.day);
  }

  close(): void {
    this.db.close();
  }
}

/** Durable whenever attestation is enforced, in-process otherwise — same rule as the other stores. */
export function makeDailyVoiceBudget(config: {
  APP_ATTEST_REQUIRED: boolean;
  APP_ATTEST_DB_PATH?: string | undefined;
  GLOBAL_DAILY_VOICE_SECONDS: number;
}): DailyVoiceBudget {
  if (!config.APP_ATTEST_REQUIRED) {
    return new MemoryDailyVoiceBudget(config.GLOBAL_DAILY_VOICE_SECONDS);
  }
  if (!config.APP_ATTEST_DB_PATH) {
    throw new Error('APP_ATTEST_DB_PATH is required when APP_ATTEST_REQUIRED=true');
  }
  return new SqliteDailyVoiceBudget(config.APP_ATTEST_DB_PATH, config.GLOBAL_DAILY_VOICE_SECONDS);
}

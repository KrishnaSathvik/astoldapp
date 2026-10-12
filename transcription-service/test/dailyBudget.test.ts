import { describe, it, expect, afterEach } from 'vitest';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { buildTestServer, captureLogs, multipartAudio } from './helpers.js';
import { m4a } from './fixtures.js';
import { FakeTranscriptionProvider } from '../src/services/fakeTranscription.js';
import { EmptyTranscriptError } from '../src/services/transcription.js';
import {
  DAILY_BUDGET_RETENTION_DAYS,
  MemoryDailyVoiceBudget,
  SqliteDailyVoiceBudget,
  dayFor,
  makeDailyVoiceBudget,
  type DailyVoiceBudget,
} from '../src/security/dailyBudget.js';
import { MemoryVoiceUsageStore, SqliteVoiceUsageStore, type VoiceUsageStore } from '../src/security/voiceUsage.js';

const BUDGET = 600; // ten minutes relay-wide, so tests cross it with a few short recordings
const BIG = { MAX_AUDIO_BYTES: 1 << 20 };
const DAY = 86_400_000;
const NOON = Date.UTC(2026, 9, 8, 12); // 2026-10-08T12:00Z

type TestBudget = DailyVoiceBudget & { usedOn(day: string): number; days(): string[] };

const tempDirs: string[] = [];
function tempDb(): string {
  const dir = mkdtempSync(join(tmpdir(), 'astold-daily-'));
  tempDirs.push(dir);
  return join(dir, 'app-attest.db');
}
afterEach(() => {
  for (const dir of tempDirs.splice(0)) rmSync(dir, { recursive: true, force: true });
});

/**
 * Both implementations are held to one contract: the memory one is what dev and tests run, the
 * SQLite one is what protects the spend in production.
 */
const implementations: [string, () => TestBudget][] = [
  ['MemoryDailyVoiceBudget', () => new MemoryDailyVoiceBudget(BUDGET)],
  ['SqliteDailyVoiceBudget', () => new SqliteDailyVoiceBudget(':memory:', BUDGET)],
];

describe.each(implementations)('%s', (_name, make) => {
  it('is a soft ceiling: the crossing reservation is allowed whole, the next is refused', () => {
    const b = make();
    expect(b.reserve(540, NOON).allowed).toBe(true);
    expect(b.reserve(300, NOON).allowed).toBe(true); // 840s — admitted entire
    expect(b.reserve(1, NOON).allowed).toBe(false);
    expect(b.usedOn(dayFor(NOON))).toBe(840); // the refusal charged nothing
    b.close();
  });

  it('refunds into the day the reservation was made, clamped at zero', () => {
    const b = make();
    const r = b.reserve(120, NOON);
    if (!r.allowed) throw new Error('expected allowed');
    b.refund(r.day, 120);
    b.refund(r.day, 120); // a double refund cannot mint budget
    expect(b.usedOn(r.day)).toBe(0);
    b.close();
  });

  it('starts every UTC day fresh', () => {
    const b = make();
    expect(b.reserve(BUDGET, NOON).allowed).toBe(true);
    expect(b.reserve(1, NOON).allowed).toBe(false);
    expect(b.reserve(1, NOON + DAY).allowed).toBe(true);
    b.close();
  });

  it('prunes rows older than the retention window', () => {
    const b = make();
    b.reserve(10, NOON - (DAILY_BUDGET_RETENTION_DAYS + 5) * DAY);
    b.reserve(10, NOON - 3 * DAY);
    b.reserve(10, NOON);
    expect(b.days()).toEqual([dayFor(NOON - 3 * DAY), dayFor(NOON)]);
    b.close();
  });

  it('never lets many reservations push past the soft ceiling by more than one recording', async () => {
    const b = make();
    const results = await Promise.all(
      Array.from({ length: 200 }, () => Promise.resolve().then(() => b.reserve(7, NOON))),
    );
    const admitted = results.filter((r) => r.allowed).length;
    // 86 × 7 = 602 is the first total at or past 600; nothing after it gets in.
    expect(admitted).toBe(86);
    expect(b.usedOn(dayFor(NOON))).toBeLessThan(BUDGET + 7);
    b.close();
  });
});

describe('SqliteDailyVoiceBudget durability', () => {
  it('keeps the day\'s total across closing and reopening the file', () => {
    const path = tempDb();
    const first = new SqliteDailyVoiceBudget(path, BUDGET);
    first.reserve(400, NOON);
    first.reserve(200, NOON);
    first.close();

    const reopened = new SqliteDailyVoiceBudget(path, BUDGET);
    expect(reopened.usedOn(dayFor(NOON))).toBe(600);
    expect(reopened.reserve(1, NOON).allowed).toBe(false); // a restart is not a budget reset
    reopened.close();
  });

  it('serialises two connections on the same file', () => {
    // Two processes against one volume — the case BEGIN IMMEDIATE exists for.
    const path = tempDb();
    const a = new SqliteDailyVoiceBudget(path, BUDGET);
    const b = new SqliteDailyVoiceBudget(path, BUDGET);
    let admitted = 0;
    for (let i = 0; i < 100; i++) {
      if ((i % 2 ? a : b).reserve(50, NOON).allowed) admitted++;
    }
    expect(admitted).toBe(12); // 12 × 50 = 600, then refused on both connections
    expect(a.usedOn(dayFor(NOON))).toBe(600);
    a.close();
    b.close();
  });

  it('stores no identity — only a day, seconds and a timestamp', () => {
    const path = tempDb();
    const b = new SqliteDailyVoiceBudget(path, BUDGET);
    b.reserve(10, NOON);
    b.close();
    // Reopen raw and inspect the schema itself.
    const db = new DatabaseSync(path);
    const cols = (db.prepare('PRAGMA table_info(voice_daily_budget)').all() as { name: string }[])
      .map((c) => c.name)
      .sort();
    db.close();
    expect(cols).toEqual(['day', 'updated_at', 'used_seconds']);
  });

  it('shares the attested-key database file when attestation is enforced', () => {
    const path = tempDb();
    const b = makeDailyVoiceBudget({
      APP_ATTEST_REQUIRED: true,
      APP_ATTEST_DB_PATH: path,
      GLOBAL_DAILY_VOICE_SECONDS: BUDGET,
    });
    expect(b).toBeInstanceOf(SqliteDailyVoiceBudget);
    b.close();
    expect(
      makeDailyVoiceBudget({ APP_ATTEST_REQUIRED: false, GLOBAL_DAILY_VOICE_SECONDS: BUDGET }),
    ).toBeInstanceOf(MemoryDailyVoiceBudget);
  });
});

/** A store whose reserve throws — a full disk, a lock held past busy_timeout, a corrupt file. */
class ThrowingBudget implements DailyVoiceBudget {
  reserve(): never {
    throw new Error('SQLITE_FULL /data/app-attest.db secret-detail');
  }
  refund(): void {}
  close(): void {}
}

class ThrowingUsage implements VoiceUsageStore {
  reserve(): never {
    throw new Error('SQLITE_BUSY /data/app-attest.db secret-detail');
  }
  refund(): void {}
  close(): void {}
}

function post(app: Awaited<ReturnType<typeof buildTestServer>>, seconds: number, keyId?: string) {
  const { payload, headers } = multipartAudio(m4a(seconds));
  return app.inject({
    method: 'POST',
    url: '/v1/transcriptions',
    payload,
    headers: keyId ? { ...headers, 'x-attest-key-id': keyId } : headers,
  });
}

describe('POST /v1/transcriptions global daily budget (A5)', () => {
  const today = () => dayFor(Date.now());

  it('refuses with 503 voice_capacity once the day is spent, without calling the provider', async () => {
    const provider = new FakeTranscriptionProvider();
    const dailyBudget = new MemoryDailyVoiceBudget(BUDGET);
    dailyBudget.reserve(BUDGET);
    const app = await buildTestServer({ provider, config: BIG, deps: { dailyBudget } });

    const res = await post(app, 60);

    expect(res.statusCode).toBe(503);
    expect(res.json().error).toBe('voice_capacity');
    expect(provider.calls).toBe(0);
    await app.close();
  });

  it('never touches the monthly allowance when the daily budget refuses', async () => {
    const usage = new MemoryVoiceUsageStore(3600);
    const dailyBudget = new MemoryDailyVoiceBudget(BUDGET);
    dailyBudget.reserve(BUDGET);
    const app = await buildTestServer({ config: BIG, deps: { usage, dailyBudget } });
    await post(app, 60);
    await app.close();

    // Monthly still has its full hour: 3600s from zero is allowed whole and exhausts it exactly.
    expect(usage.reserve('dev-install', 3600)).toMatchObject({ allowed: true, exhausted: true });
  });

  it('charges a successful transcription to the day', async () => {
    const dailyBudget = new MemoryDailyVoiceBudget(BUDGET);
    const app = await buildTestServer({ config: BIG, deps: { dailyBudget } });
    expect((await post(app, 60)).statusCode).toBe(200);
    expect(dailyBudget.usedOn(today())).toBe(60);
    await app.close();
  });

  it('refunds the day when the provider fails', async () => {
    const dailyBudget = new MemoryDailyVoiceBudget(BUDGET);
    const provider = new FakeTranscriptionProvider(undefined, new Error('upstream exploded'));
    const app = await buildTestServer({ provider, config: BIG, deps: { dailyBudget } });
    expect((await post(app, 60)).statusCode).toBe(502);
    expect(dailyBudget.usedOn(today())).toBe(0);
    await app.close();
  });

  it('refunds the day when the provider returns no speech', async () => {
    const dailyBudget = new MemoryDailyVoiceBudget(BUDGET);
    const provider = new FakeTranscriptionProvider(undefined, new EmptyTranscriptError());
    const app = await buildTestServer({ provider, config: BIG, deps: { dailyBudget } });
    const res = await post(app, 60);
    expect(res.statusCode).toBe(422);
    expect(res.json().error).toBe('no_speech');
    expect(dailyBudget.usedOn(today())).toBe(0);
    await app.close();
  });

  it('refunds the day when the monthly allowance refuses', async () => {
    const dailyBudget = new MemoryDailyVoiceBudget(BUDGET);
    const usage = new MemoryVoiceUsageStore(3600);
    usage.reserve('dev-install', 3600);
    const provider = new FakeTranscriptionProvider();
    const app = await buildTestServer({ provider, config: BIG, deps: { usage, dailyBudget } });

    const res = await post(app, 60);
    expect(res.statusCode).toBe(429);
    expect(res.json().error).toBe('monthly_voice_limit'); // the existing refusal is unchanged
    expect(dailyBudget.usedOn(today())).toBe(0);
    expect(provider.calls).toBe(0);
    await app.close();
  });

  it('admits parallel requests only up to the soft ceiling', async () => {
    const provider = new FakeTranscriptionProvider();
    const dailyBudget = new MemoryDailyVoiceBudget(BUDGET);
    const app = await buildTestServer({
      provider,
      config: { ...BIG, RATE_LIMIT_MAX: 100 },
      deps: { dailyBudget },
    });

    // 20 × 60s from distinct installs at once. 600s budget → 10 admitted (the 10th lands exactly on
    // the line), and the rest refused before the provider.
    const results = await Promise.all(
      Array.from({ length: 20 }, (_, i) => post(app, 60, `install-${i}`)),
    );
    const ok = results.filter((r) => r.statusCode === 200).length;
    const refused = results.filter((r) => r.statusCode === 503).length;

    expect(ok).toBe(10);
    expect(refused).toBe(10);
    expect(provider.calls).toBe(10);
    expect(dailyBudget.usedOn(today())).toBeLessThan(BUDGET + 60); // at most one recording over
    await app.close();
  });

  it('charges duplicated identical requests each time, and refunds each one', async () => {
    const dailyBudget = new MemoryDailyVoiceBudget(BUDGET);
    const usage = new MemoryVoiceUsageStore(3600);
    const ok = await buildTestServer({ config: BIG, deps: { dailyBudget, usage } });
    for (let i = 0; i < 3; i++) expect((await post(ok, 60)).statusCode).toBe(200);
    expect(dailyBudget.usedOn(today())).toBe(180); // no dedup: three calls, three charges
    await ok.close();

    const failing = await buildTestServer({
      provider: new FakeTranscriptionProvider(undefined, new Error('down')),
      config: BIG,
      deps: { dailyBudget, usage },
    });
    for (let i = 0; i < 3; i++) expect((await post(failing, 60)).statusCode).toBe(502);
    expect(dailyBudget.usedOn(today())).toBe(180); // each failure gave back exactly its own 60s
    await failing.close();

    // And the monthly ledger agrees: 180s used, so 3420s more lands exactly on the ceiling.
    expect(usage.reserve('dev-install', 3420)).toMatchObject({ allowed: true, exhausted: true });
  });

  it('works against the SQLite store end to end, and survives a restart', async () => {
    const path = tempDb();
    const first = new SqliteDailyVoiceBudget(path, BUDGET);
    const app = await buildTestServer({
      config: { ...BIG, RATE_LIMIT_MAX: 100 },
      deps: { dailyBudget: first },
    });
    for (let i = 0; i < 2; i++) expect((await post(app, 300, `i${i}`)).statusCode).toBe(200);
    await app.close();
    first.close();

    const reopened = new SqliteDailyVoiceBudget(path, BUDGET);
    const provider = new FakeTranscriptionProvider();
    const next = await buildTestServer({ provider, config: BIG, deps: { dailyBudget: reopened } });
    expect((await post(next, 10, 'i9')).statusCode).toBe(503);
    expect(provider.calls).toBe(0);
    await next.close();
    reopened.close();
  });
});

describe('POST /v1/transcriptions when a state store fails', () => {
  it('fails closed with 503 when the daily store throws, provider not called, metadata-only log', async () => {
    const provider = new FakeTranscriptionProvider();
    const logs = captureLogs();
    const app = await buildTestServer({
      provider,
      config: BIG,
      deps: { dailyBudget: new ThrowingBudget(), logDestination: logs.destination },
    });

    const res = await post(app, 60, 'install-secret-id');
    expect(res.statusCode).toBe(503);
    expect(res.json().error).toBe('voice_capacity');
    expect(provider.calls).toBe(0);
    await app.close();

    const record = logs.records().find((r) => r.msg === 'voice accounting unavailable');
    expect(record).toMatchObject({ status: 503, ledger: 'daily', err_kind: 'Error' });
    expect(logs.raw()).not.toContain('secret-detail');
    expect(logs.raw()).not.toContain('install-secret-id');
  });

  it('fails closed when the monthly store throws, and gives the day its seconds back', async () => {
    const provider = new FakeTranscriptionProvider();
    const dailyBudget = new MemoryDailyVoiceBudget(BUDGET);
    const logs = captureLogs();
    const app = await buildTestServer({
      provider,
      config: BIG,
      deps: { usage: new ThrowingUsage(), dailyBudget, logDestination: logs.destination },
    });

    const res = await post(app, 60);
    expect(res.statusCode).toBe(503);
    expect(res.json().error).toBe('voice_capacity');
    expect(provider.calls).toBe(0);
    expect(dailyBudget.usedOn(dayFor(Date.now()))).toBe(0);
    await app.close();
    expect(logs.raw()).not.toContain('secret-detail');
  });

  it('an aborted SQLite write refuses transcription and leaves both ledgers unchanged', async () => {
    const path = tempDb();
    const dailyBudget = new SqliteDailyVoiceBudget(path, BUDGET);
    const usage = new SqliteVoiceUsageStore(path, 3600);
    const provider = new FakeTranscriptionProvider();
    const first = await buildTestServer({ provider, config: BIG, deps: { dailyBudget, usage } });
    expect((await post(first, 60)).statusCode).toBe(200);
    expect(provider.calls).toBe(1);
    await first.close();

    const side = new DatabaseSync(path);
    const apply = (statement: string) => side.prepare(statement).run();
    apply(
      `CREATE TRIGGER fail_budget_write BEFORE UPDATE ON voice_daily_budget
       BEGIN SELECT RAISE(ABORT, 'injected disk failure'); END`,
    );
    apply(
      `CREATE TRIGGER fail_usage_write BEFORE UPDATE ON voice_usage
       BEGIN SELECT RAISE(ABORT, 'injected disk failure'); END`,
    );

    const blocked = new FakeTranscriptionProvider();
    const during = await buildTestServer({
      provider: blocked,
      config: BIG,
      deps: { dailyBudget, usage },
    });
    const refused = await post(during, 60);
    expect(refused.statusCode).toBe(503);
    expect(refused.json().error).toBe('voice_capacity');
    expect(blocked.calls).toBe(0);
    await during.close();

    const day = dayFor(Date.now());
    expect(dailyBudget.usedOn(day)).toBe(60);
    const usageRow = side.prepare('SELECT used_seconds FROM voice_usage').get() as {
      used_seconds: number;
    };
    expect(usageRow.used_seconds).toBe(60);

    apply('DROP TRIGGER fail_budget_write');
    apply('DROP TRIGGER fail_usage_write');
    side.close();

    const after = new FakeTranscriptionProvider();
    const resumed = await buildTestServer({
      provider: after,
      config: BIG,
      deps: { dailyBudget, usage },
    });
    expect((await post(resumed, 60)).statusCode).toBe(200);
    expect(after.calls).toBe(1);
    expect(dailyBudget.usedOn(day)).toBe(120);
    await resumed.close();
    const check = new DatabaseSync(path);
    const afterUsage = check.prepare('SELECT used_seconds FROM voice_usage').get() as {
      used_seconds: number;
    };
    expect(afterUsage.used_seconds).toBe(120);
    check.close();
    dailyBudget.close();
    usage.close();
  });

  it('still answers the client when a refund itself throws', async () => {
    class RefundThrows extends MemoryDailyVoiceBudget {
      override refund(): void {
        throw new Error('disk gone');
      }
    }
    const app = await buildTestServer({
      provider: new FakeTranscriptionProvider(undefined, new Error('down')),
      config: BIG,
      deps: { dailyBudget: new RefundThrows(BUDGET) },
    });
    const res = await post(app, 60);
    expect(res.statusCode).toBe(502);
    expect(res.json().error).toBe('transcription_failed');
    await app.close();
  });
});

/**
 * Operator support reset for Mac voice (docs/m4.0-mac-voice-security.md §5a).
 *
 * When a user's Apple Account has all five Mac slots in use and they cannot free one themselves
 * ("Forget This Mac" on an old Mac), the app shows a support code such as `A1B2-C3D4-E5F6`. That code
 * is a prefix of the account's HMAC — never an Apple identifier — and this command clears every Mac
 * key enrolled under it, plus its enrollment window, so the user can enroll straight away.
 *
 * It removes keys only. Monthly usage, the daily budgets, and iPhone App Attest data are untouched.
 *
 *   APP_ATTEST_DB_PATH=/data/app-attest.db npx tsx scripts/mac-support-reset.ts A1B2-C3D4-E5F6
 *   (on Fly: `fly ssh console` into the one machine, then run it there.)
 */
import { SqliteMacRegistry } from '../src/security/mac/macRegistry.js';

const code = process.argv[2];
const dbPath = process.env.APP_ATTEST_DB_PATH;
if (!code || !dbPath) {
  console.error('usage: APP_ATTEST_DB_PATH=<db> npx tsx scripts/mac-support-reset.ts <SUPPORT-CODE>');
  process.exit(2);
}

// The policy is irrelevant to a reset; it only governs enrollment.
const registry = new SqliteMacRegistry(dbPath, { maxActiveKeys: 5, maxPerDay: 2, maxPer30Days: 6, idleMs: 0 });
const result = registry.resetAccountByPrefix(code);
registry.close();

if ('error' in result) {
  console.error(result.error === 'ambiguous'
    ? 'That code matches more than one account. Ask the user for a fresh code and escalate.'
    : 'No Mac enrollment matches that code.');
  process.exit(1);
}
console.log(`Cleared ${result.removedKeys} Mac key(s). The user can set up voice on this Mac now.`);

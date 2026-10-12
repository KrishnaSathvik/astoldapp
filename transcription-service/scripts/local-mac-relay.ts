// LOCAL DEVELOPMENT ONLY — the relay a Debug Mac build talks to on this machine (M4 local testing).
//
//   npm run local:mac                      # fake transcripts, $0
//   npm run local:mac -- --real            # real transcription with OPENAI_API_KEY from .env
//   defaults write com.astold.app transcribeBaseURL http://127.0.0.1:8787
//
// Lives in scripts/, outside `src`, so `tsc` and the Docker image never contain it. It refuses to run
// with NODE_ENV=production or on a Fly Machine, binds to loopback only, accepts the Debug build's
// `dev-identity:` token (MAC_DEV_ACCEPT_UNSIGNED), and caps provider spend with small budgets.
// Release-type app builds never send that token (Mac/MacRelayAuth.swift is `#if DEBUG`).
import { randomBytes } from 'node:crypto';
import { existsSync } from 'node:fs';
import { loadConfig } from '../src/config.js';
import { buildServer, makeDefaultDeps } from '../src/server.js';

if (process.env.FLY_APP_NAME) throw new Error('local-mac-relay never runs on Fly.');
if (existsSync('.env')) process.loadEnvFile('.env');
if (process.env.NODE_ENV === 'production') throw new Error('local-mac-relay refuses NODE_ENV=production.');

const real = process.argv.includes('--real');
if (!real) delete process.env.OPENAI_API_KEY;

Object.assign(process.env, {
  NODE_ENV: 'development',
  MAC_VOICE_ENABLED: 'true',
  MAC_DEV_ACCEPT_UNSIGNED: 'true',
  APP_ATTEST_REQUIRED: 'false',
  CLIENT_IP_SOURCE: 'socket',
  // A fresh pepper per run: dev enrollments are throwaway and the registry is in memory.
  MAC_ID_PEPPER: randomBytes(48).toString('base64'),
  // 30 min/day, 30 min/month: bounds what a real key can spend while testing.
  GLOBAL_DAILY_VOICE_SECONDS: '1800',
  MAC_DAILY_VOICE_SECONDS: '1800',
  MONTHLY_VOICE_SECONDS: '1800',
});
delete process.env.MAC_APP_IDENTITIES;

const config = loadConfig();
const app = await buildServer(makeDefaultDeps(config));
await app.listen({ port: config.PORT, host: '127.0.0.1' });
console.log(
  `local Mac relay on http://127.0.0.1:${config.PORT} · provider=${config.OPENAI_API_KEY ? 'openai (real, capped 30 min/day)' : 'fake'}`,
);

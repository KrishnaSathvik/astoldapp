import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { loadConfig } from '../src/config.js';

// `.env.example` is what a developer copies to run the relay locally. It drifted once: it kept
// TRUST_PROXY_HOPS after loadConfig began refusing it, so the documented local setup failed to boot.
describe('.env.example', () => {
  it('boots through loadConfig as documented', () => {
    const env: Record<string, string> = {};
    for (const line of readFileSync('.env.example', 'utf8').split('\n')) {
      const clean = line.replace(/#.*/, '').trim();
      const i = clean.indexOf('=');
      if (i > 0 && clean.slice(i + 1).trim() !== '') env[clean.slice(0, i).trim()] = clean.slice(i + 1).trim();
    }
    expect(() => loadConfig(env)).not.toThrow();
  });
});

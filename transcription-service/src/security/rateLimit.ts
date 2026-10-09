/**
 * Per-identity rate limiting. Because there is no user account, the primary key is the attested
 * install identity, with IP as a secondary signal (docs/05-architecture.md §17). Swap the in-memory
 * store for Redis in production.
 */
export interface RateLimiter {
  /** Returns true if the request is allowed; false if the identity is over the limit. */
  take(identity: string): boolean;
}

/** Fixed window for the per-IP limiters: their config values are "per minute". */
export const PER_IP_WINDOW_MS = 60_000;

/**
 * Sliding-window limiter with bounded memory.
 *
 * Memory is bounded two ways (hardening A2). Keys whose newest hit has left the window carry no
 * information and are swept, amortised — at most once per window, so a flood cannot turn every
 * request into an O(n) scan. And the number of tracked keys is capped: at the cap, after a sweep, a
 * *new* key is refused (fail closed). Active windows are never evicted to make room, because evicting
 * one would give whoever is over their limit a way to reset it by spraying fresh keys.
 */
export class InMemoryRateLimiter implements RateLimiter {
  private readonly hits = new Map<string, number[]>();
  private lastSweep: number;

  constructor(
    private readonly max: number,
    private readonly windowMs: number,
    private readonly now: () => number = Date.now,
    private readonly maxKeys: number = 50_000,
  ) {
    this.lastSweep = this.now();
  }

  take(identity: string): boolean {
    const t = this.now();
    const cutoff = t - this.windowMs;

    // Amortised: one full pass per elapsed window. A key is only ever swept when its whole window
    // has expired, so a sweep never changes what `take` would have answered.
    if (t - this.lastSweep >= this.windowMs) this.sweep(cutoff, t);

    let existing = this.hits.get(identity);
    if (existing === undefined && this.hits.size >= this.maxKeys) {
      // At the cap, allow an earlier sweep — still rate-limited (at most once a second) so a burst
      // of new keys against a full table costs one scan, not one scan per request.
      if (t - this.lastSweep >= Math.min(this.windowMs, 1000)) {
        this.sweep(cutoff, t);
        existing = this.hits.get(identity);
      }
    }
    if (existing === undefined && this.hits.size >= this.maxKeys) {
      // Full of live windows. Refuse the newcomer rather than forget someone's history.
      return false;
    }

    const recent = (existing ?? []).filter((ts) => ts > cutoff);
    if (recent.length >= this.max) {
      this.hits.set(identity, recent);
      return false;
    }
    recent.push(t);
    this.hits.set(identity, recent);
    return true;
  }

  /** Number of keys currently tracked — for tests and diagnostics only. */
  get size(): number {
    return this.hits.size;
  }

  private sweep(cutoff: number, t: number): void {
    for (const [key, stamps] of this.hits) {
      const newest = stamps[stamps.length - 1];
      if (newest === undefined || newest <= cutoff) this.hits.delete(key);
    }
    this.lastSweep = t;
  }
}

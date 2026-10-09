import { BlockList, SocketAddress, isIP } from 'node:net';

/**
 * Trusted client-address extraction for the per-IP limiters (hardening A8).
 *
 * Why not Fastify's `trustProxy`: a numeric hop count (`trustProxy: 1`) trusts the *position* of an
 * X-Forwarded-For entry without ever checking who the socket peer is, and Fly appends to — rather
 * than replaces — a client-supplied X-Forwarded-For. So this module never reads X-Forwarded-For at
 * all, and reads Fly's own `Fly-Client-IP` only when the TCP peer is inside a configured proxy range.
 *
 *   socket — the TCP peer address, always. Headers are ignored. (Default; right for local dev and
 *            for any deployment that is not behind Fly's proxy.)
 *   fly    — `Fly-Client-IP` when, and only when, the TCP peer is in TRUSTED_PROXY_CIDRS and the
 *            header is exactly one well-formed IP. Anything else falls back to the TCP peer, so a
 *            forged header from anywhere but the proxy changes nothing.
 *
 * The resolved address is used only as an in-memory limiter key. It is never logged (RULES.md §3:
 * logs carry metadata only) — the fallback diagnostics in server.ts record a *reason*, never an
 * address.
 */

export type ClientIpSource = 'socket' | 'fly';

export type ClientIpOrigin = 'socket' | 'fly_header' | 'untrusted_peer' | 'malformed_header';

export interface ClientIpResult {
  /** Canonical address (IPv4-mapped IPv6 unwrapped). Limiter input only — never log it. */
  ip: string;
  /** How the address was chosen. Safe to log: it says nothing about who the client is. */
  origin: ClientIpOrigin;
}

export interface ClientIpRequest {
  headers: Record<string, string | string[] | undefined>;
  socket: { remoteAddress?: string | undefined } | null | undefined;
}

export const FLY_CLIENT_IP_HEADER = 'fly-client-ip';

/** Placeholder when the socket has no address (it has closed). Still a stable, shared key. */
const UNKNOWN = 'unknown';

const MAPPED_V4 = /^::ffff:(\d{1,3}(?:\.\d{1,3}){3})$/i;
const TRAILING_DOTTED_QUAD = /(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/;

/**
 * Canonical form of an IP literal, or null if it is not exactly one. Rejects zone ids, brackets,
 * ports, lists and anything `net.isIP` does not accept; unwraps `::ffff:a.b.c.d` so an IPv4 client
 * gets one key whether it arrived on a v4 or a dual-stack socket.
 */
export function canonicalIp(raw: string | undefined): string | null {
  if (typeof raw !== 'string') return null;
  const value = raw.trim();
  if (value.length === 0 || value.length > 45 || value.includes('%')) return null;
  const family = isIP(value);
  if (family === 0) return null;
  let canonical: string;
  try {
    canonical = new SocketAddress({ address: value, family: family === 6 ? 'ipv6' : 'ipv4' }).address;
  } catch {
    return null;
  }
  const mapped = canonical.match(MAPPED_V4);
  return mapped ? mapped[1]! : canonical;
}

/**
 * Parse a comma-separated CIDR list ("172.16.0.0/16, fdaa::/16"). Throws on any malformed entry so
 * a typo is a boot failure, not a silently empty trust list.
 */
export function parseCidrList(list: string): BlockList {
  const blocks = new BlockList();
  const entries = list
    .split(',')
    .map((s) => s.trim())
    .filter((s) => s.length > 0);
  if (entries.length === 0) throw new Error('TRUSTED_PROXY_CIDRS must list at least one CIDR');
  for (const entry of entries) {
    const slash = entry.indexOf('/');
    if (slash === -1) throw new Error(`TRUSTED_PROXY_CIDRS entry is not a CIDR: ${entry}`);
    const base = entry.slice(0, slash);
    const prefixText = entry.slice(slash + 1);
    const family = isIP(base);
    const max = family === 4 ? 32 : 128;
    if (family === 0 || !/^\d{1,3}$/.test(prefixText)) {
      throw new Error(`TRUSTED_PROXY_CIDRS entry is not a CIDR: ${entry}`);
    }
    const prefix = Number(prefixText);
    // A very short prefix would trust most of the internet — exactly what this module prevents.
    if (prefix < 8 || prefix > max) {
      throw new Error(`TRUSTED_PROXY_CIDRS prefix out of range (8..${max}): ${entry}`);
    }
    blocks.addSubnet(base, prefix, family === 4 ? 'ipv4' : 'ipv6');
  }
  return blocks;
}

function inList(list: BlockList, ip: string): boolean {
  return list.check(ip, isIP(ip) === 6 ? 'ipv6' : 'ipv4');
}

export function makeClientIpResolver(
  source: ClientIpSource,
  trustedProxyCidrs: string,
): (req: ClientIpRequest) => ClientIpResult {
  // Parsed even in socket mode so a bad value fails at boot rather than on the day someone flips it.
  const trusted = parseCidrList(trustedProxyCidrs);

  return (req) => {
    const peer = canonicalIp(req.socket?.remoteAddress ?? undefined) ?? UNKNOWN;
    if (source === 'socket') return { ip: peer, origin: 'socket' };

    if (peer === UNKNOWN || !inList(trusted, peer)) return { ip: peer, origin: 'untrusted_peer' };

    // Node joins repeated headers into one comma-separated string (or an array); either shape is not
    // a single address and is refused rather than guessed at.
    const header = req.headers[FLY_CLIENT_IP_HEADER];
    const client = typeof header === 'string' ? canonicalIp(header) : null;
    if (client === null) return { ip: peer, origin: 'malformed_header' };
    return { ip: client, origin: 'fly_header' };
  };
}

/**
 * The key a per-IP limiter should use for an address. IPv4 is the address itself. IPv6 is its /64:
 * a single subscriber is routinely handed a whole /64, so keying on the full address would give one
 * client 2^64 fresh budgets and let it fill the limiter's key cap (which fails closed for everyone).
 */
export function ipLimiterKey(ip: string): string {
  if (isIP(ip) !== 6) return ip;
  const hextets = expandIpv6(ip);
  if (!hextets) return ip;
  return `${hextets.slice(0, 4).join(':')}::/64`;
}

function expandIpv6(ip: string): string[] | null {
  let text = ip.toLowerCase();
  // Embedded dotted quad (e.g. 64:ff9b::1.2.3.4) → two hextets.
  const dotted = text.match(TRAILING_DOTTED_QUAD);
  if (dotted && dotted.index !== undefined) {
    const [a, b, c, d] = dotted.slice(1).map(Number) as [number, number, number, number];
    text =
      text.slice(0, dotted.index) +
      `${((a << 8) | b).toString(16)}:${((c << 8) | d).toString(16)}`;
  }
  const halves = text.split('::');
  if (halves.length > 2) return null;
  const head = halves[0] ? halves[0].split(':') : [];
  const tail = halves.length === 2 && halves[1] ? halves[1].split(':') : [];
  const fill = halves.length === 2 ? 8 - head.length - tail.length : 0;
  if (fill < 0) return null;
  const all = [...head, ...Array<string>(fill).fill('0'), ...tail];
  if (all.length !== 8) return null;
  return all.map((h) => (parseInt(h, 16) || 0).toString(16));
}

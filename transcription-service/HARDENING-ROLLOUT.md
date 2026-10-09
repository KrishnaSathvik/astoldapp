# Relay hardening rollout (A1/A2/A3/A5/A6 + trusted client IP)

Scope: deploy **only** the relay hardening — bounded challenge store and limiter (A1/A2), per-IP
limits on challenge/register (A3), global daily voice budget (A5), per-IP transcription ceiling (A6),
and the trusted client-IP extraction that replaced `TRUST_PROXY_HOPS` (A8). **No Mac auth code**
(`src/security/mac/`, `@apple/app-store-server-library`, `mac_daily_budget`, `MAC_*` env) may be in
the image. Nothing here has been run; every `fly` command below is for the owner, after approval.
`DEPLOY.md` stays the general deploy guide — this is the checklist for this one release.

## How the client IP is chosen (what you are verifying)

- `CLIENT_IP_SOURCE=fly` + `TRUSTED_PROXY_CIDRS=172.16.0.0/16` (`fly.toml`).
- `Fly-Client-IP` is used **only** when the TCP peer is inside `TRUSTED_PROXY_CIDRS` and the header is
  exactly one valid IP. Otherwise the TCP peer is used. `X-Forwarded-For` is never read.
- IPv6 clients are limited per /64. Addresses are never logged; a fallback logs only
  `client ip fell back to socket peer` with `reason: untrusted_peer | malformed_header`, at most once
  a minute per reason.
- `loadConfig` refuses to boot if `TRUST_PROXY_HOPS` is set, if the CIDR list is malformed or wider
  than /8, or if `FLY_APP_NAME` is set in production with `CLIENT_IP_SOURCE=socket`.

**The failure to watch for:** if the proxy's real source address is outside `TRUSTED_PROXY_CIDRS`,
every request falls back to the proxy's address. All users then share one key, and the per-IP limits
become relay-wide (30 challenges/min, 5 registers/min for everyone). That fails closed — no spend
risk — but it breaks the app. It shows up as `reason: untrusted_peer` warnings.

## Evidence and its limits

| Fact | Source | Confidence |
|---|---|---|
| `Fly-Client-IP` is "the IP address of the client from the perspective of Fly Proxy" | [docs.fly.io/networking/request-headers](https://docs.fly.io/networking/request-headers) | Official |
| XFF "must be treated with caution to avoid spoofing"; rightmost entry is the app's own IP | same page | Official |
| Fly appends to a client-supplied XFF (`x-forwarded-for` "supports appending", the others don't) | Fly staff (Kurt), [community thread 3278](https://community.fly.io/t/why-are-clients-allowed-to-spoof-the-x-forwarded-port-header/3278) | Staff, forum |
| Client-injected `X-Forwarded-*` pass through; `Fly-Client-IP` stays accurate | [community thread 6346](https://community.fly.io/t/recommended-setting-for-trust-proxy-on-express/6346) | Community test, not docs |
| The proxy "binds our outbound connections to 172.16.x.x between our proxy and app instances" | Fly staff, [community thread 11370](https://community.fly.io/t/setting-up-trusted-proxy-between-caddy-and-fly-proxy/11370) | Staff, forum, undated against today |
| 6PN (`fdaa::/16`-prefixed) connects Machines "bypassing the Fly Proxy"; reachable by every app in the org via `.internal`; not from other orgs | [docs.fly.io/networking/private-networking](https://docs.fly.io/networking/private-networking) | Official |

The relay listens on `0.0.0.0` (IPv4 only, `src/index.ts`), so a direct 6PN (IPv6) connection from
another app in the org should not reach port 8787 at all — and if it did, its `fdaa:` peer is outside
`172.16.0.0/16`, so its headers are ignored. A Flycast address, if one is ever allocated, routes
through the proxy and is covered by the same rule.

## 1. Pre-deploy checks

- [ ] **Owner approvals recorded:** deploying the hardening, `CLIENT_IP_SOURCE=fly`, and the
      `GLOBAL_DAILY_VOICE_SECONDS` value (180000 = 50 h is a placeholder).
- [ ] **Staging confirmed the proxy source range** (§6). Do not deploy production on the forum
      evidence alone; if staging is declined, accept that §3 probe B is the first real test.
- [ ] **Build from a clean tree that contains no Mac code.** The working tree has concurrent Mac work
      (`src/security/mac/`, `certs/`, a `package.json` dependency, `dailyBudget.ts` ledger changes).
      Commit the hardening + client-IP files on their own, then deploy from a worktree of that commit:
      ```bash
      git worktree add /tmp/relay-hardening <hardening-commit>
      cd /tmp/relay-hardening/transcription-service
      test ! -e src/security/mac && echo "no mac code"
      ! grep -q app-store-server-library package.json && echo "no mac dependency"
      ! grep -q MAC_ fly.toml && echo "no mac env"
      grep -c TRUST_PROXY_HOPS fly.toml   # must print 0
      npm ci && npx tsc -p tsconfig.json --noEmit && npx vitest run   # all green
      ```
- [ ] `fly.toml [env]` boots through `loadConfig` with `FLY_APP_NAME` set (`test/clientIp.test.ts`
      covers the rails; the real file was checked locally on 2026-10-09).
- [ ] Live state per `DEPLOY.md`: `fly status` shows **exactly one** machine, volume `attest_data`
      attached; `fly secrets list` shows `OPENAI_API_KEY` and `APP_ATTEST_APP_ID` deployed.
- [ ] **Record the rollback image now:** `fly releases --app as-told-relay --image` → note the current
      image ref.
- [ ] Note today's daily-budget row (§4) so you can compare after the deploy.

## 2. Deploy (the only mutating step)

```bash
fly deploy --app as-told-relay      # from the clean worktree above, nowhere else
fly status --app as-told-relay      # one machine, started, health passing
fly releases --app as-told-relay    # a new version dated now
```

A boot refusal is a safety rail, not a deploy bug: read `fly logs` for which invariant fired.

## 3. Post-deploy probes (any shell)

```bash
R=https://as-told-relay.fly.dev
```

- **A. Health.** `curl -sS $R/health` → `200 {"status":"ok"}`.
- **B. Forged headers do not mint keys.** 31 challenges, each with a different forged
  `Fly-Client-IP` and `X-Forwarded-For`:
  ```bash
  for i in $(seq 1 31); do
    curl -s -o /dev/null -w "%{http_code}\n" -X POST $R/v1/app-attest/challenge \
      -H "Fly-Client-IP: 198.51.100.$i" -H "X-Forwarded-For: 192.0.2.$i"
  done | sort | uniq -c
  ```
  Expect **30 × 200, 1 × 429**. More than 30 × 200 means a forged header changed the key. Then,
  **within the same minute, from a second network** (phone hotspot), one challenge → **200**. That
  proves the key is the real client, not the shared proxy address. If the second network also gets
  429, the relay is falling back to the proxy address — go to §5.
- **C. Unattested request is refused** (well-formed multipart, as in `DEPLOY.md` 0b):
  ```bash
  head -c 2048 /dev/urandom > /tmp/probe.m4a
  curl -sS -i -X POST $R/v1/transcriptions -F "file=@/tmp/probe.m4a;type=audio/m4a"
  ```
  → **`401 attestation_failed`**, and `fly logs` show no `transcription ok` or `transcription failed`.
- **D. Fallback signal.** `fly logs --app as-told-relay | grep "client ip fell back"`.
  `untrusted_peer` after probes B/C means the trusted range is wrong (§5). An occasional
  `malformed_header` is acceptable. A steady stream is not.
- **E. No addresses in logs.** Scan a few minutes of `fly logs` for your own public IP: it must not
  appear.
- **F. Real device** — `DEPLOY.md` "Verify on a real device" rows 1–2 and 9: an existing install
  transcribes without re-registering.

## 4. Daily budget survives a restart

The ledger is `voice_daily_budget` in the same SQLite file as the key registry
(`APP_ATTEST_DB_PATH=/data/app-attest.db`). The image has no `sqlite3` CLI, so read it with Node:

```bash
Q='const {DatabaseSync}=require("node:sqlite");const d=new DatabaseSync("/data/app-attest.db",{readOnly:true});console.log(JSON.stringify(d.prepare("SELECT day,used_seconds FROM voice_daily_budget ORDER BY day").all()))'
fly ssh console --app as-told-relay -C "node -e '$Q'"    # 1. after one real transcription: today's row > 0
fly apps restart as-told-relay                           # 2.
fly ssh console --app as-told-relay -C "node -e '$Q'"    # 3. same used_seconds as step 1
```

Then make one more real transcription and confirm the value rises from that figure, not from 0.

## 5. What to watch (first 24 h)

- `fly logs` for `client ip fell back` (`untrusted_peer` = wrong CIDR), `voice_capacity` /
  `global daily voice budget reached`, `challenge_capacity`, and spikes in `rate_limited` 429s. A
  surge in 429s from many users usually means everyone is sharing the proxy key.
- `fly status`: still exactly one machine, and no restarts.
- The OpenAI usage dashboard compared against the daily ledger (§4). The ledger estimates spend; it is
  not a cap on the bill.

## 6. Rollback

```bash
fly releases --app as-told-relay --image                       # find the ref recorded in §1
fly deploy --app as-told-relay --image <previous-image-ref>     # previous code, current fly.toml [env]
```

- The previous image ignores the new env keys (zod drops unknown keys), so the current `fly.toml` is
  safe to deploy with it. **Never** re-add `TRUST_PROXY_HOPS`: the new image refuses to boot with it,
  and the old image never read it.
- The `voice_daily_budget` table stays on the volume, unused by the old image and harmless there.
  Do not delete the volume: it holds the App Attest key registry.
- **Wrong CIDR only** (probe B or D failed, everything else fine): rolling back puts the relay back on
  the shared proxy key, which is also broken. The better fix is to correct `TRUSTED_PROXY_CIDRS` in
  `fly.toml` and deploy again, using the range §7 measured.
- Never use `fly scale count 1` as a bring-up (`DEPLOY.md`). To close the endpoint entirely, run
  `fly scale count 0`.

## 7. Facts only a staging app can confirm (staging needs owner approval)

1. **The proxy's real socket source address** for this app's IPv4 listener. Is it inside
   `172.16.0.0/16`, and is it stable across Fly hosts and regions?
2. **Fly overwrites a client-supplied `Fly-Client-IP`.** Forum evidence says yes; the official docs
   don't say. Probe B proves this end to end.
3. **The `Fly-Client-IP` format** for IPv4 and IPv6 clients: a bare address, no port, brackets or
   zone. Anything else falls back safely, but then it would always fall back.
4. **Nothing in the org reaches :8787 without the proxy.** Check that the 6PN address is unreachable
   on a `0.0.0.0` listener. Run `fly ips list` and confirm there is no Flycast/private IP, or decide
   to keep one.
5. **The health checker's source address.** `/health` sits outside the resolver, so this is
   informational only.

### Minimal staging procedure

1. Create a throwaway app (for example `as-told-relay-staging`) in the same org and region. **No
   `OPENAI_API_KEY`**: the relay then uses the fake provider, so there is zero spend. Copy `fly.toml`
   with `app` renamed, no `[[mounts]]`, and `APP_ATTEST_DB_PATH=/tmp/attest.db`. Set
   `APP_ATTEST_APP_ID` as a secret.
2. Deploy the same clean-worktree build.
3. **Measure the peer range without the app logging any address.** Fastify keeps idle connections
   open for 72 s, so the proxy's connections are still visible right after a few requests:
   ```bash
   for i in 1 2 3; do curl -s -o /dev/null -X POST https://as-told-relay-staging.fly.dev/v1/app-attest/challenge; done
   fly ssh console --app as-told-relay-staging -C "cat /proc/net/tcp /proc/net/tcp6"
   ```
   Look at the rows whose local port is `:2253` (8787) and state `01` (ESTABLISHED), and decode the
   remote address. IPv4 fields are little-endian hex: for example `0100A8C0` → `192.168.0.1`. Run it
   from two networks, and once after the machine is replaced, to see if the range moves. Expect
   health-check connections there too; tell them apart by timing.
4. Run probes B–E against staging, with an IPv6-only client too if one is available.
5. Record the measured range here, set `TRUSTED_PROXY_CIDRS` to the narrowest range that covers it,
   then destroy the app: `fly apps destroy as-told-relay-staging`.

#!/usr/bin/env bash
# Read-only checks before enabling Mac voice on the production relay (fly.toml, Mac voice block).
# Prints secret NAMES only, never values. Deploys nothing.
set -euo pipefail
APP=as-told-relay
cd "$(dirname "$0")/.."

fail=0
names=$(fly secrets list -a "$APP" --json | python3 -c 'import sys,json;print("\n".join(s["name"] if "name" in s else s["Name"] for s in json.load(sys.stdin)))')
for s in OPENAI_API_KEY APP_ATTEST_APP_ID MAC_ID_PEPPER APPLE_IAP_KEY_ID APPLE_IAP_ISSUER_ID APPLE_IAP_KEY_P8_B64; do
  if grep -qx "$s" <<<"$names"; then echo "ok      secret $s"; else echo "MISSING secret $s"; fail=1; fi
done

# The prepared block must be uncommented as a whole: the env settings and the [[files]] mount together.
enabled=$(grep -c '^  MAC_VOICE_ENABLED = "true"' fly.toml || true)
files=$(grep -c '^\[\[files\]\]' fly.toml || true)
if [[ "$enabled" == 1 && "$files" == 1 ]]; then echo "ok      fly.toml Mac block uncommented"
else echo "PENDING fly.toml Mac block (MAC_VOICE_ENABLED=$enabled, [[files]]=$files) — uncomment both"; fail=1; fi

# Boot the exact production config shape locally (dummy secret values) so a rail failure shows here,
# not as a failed production boot.
NODE_ENV=production APP_ATTEST_REQUIRED=true APP_ATTEST_PRODUCTION=true APP_ATTEST_DB_PATH=/tmp/x.db \
APP_ATTEST_APP_ID=TEAM.com.astold.app OPENAI_API_KEY=sk-dummy CLIENT_IP_SOURCE=fly TRUSTED_PROXY_CIDRS=172.16.0.0/16 \
MAC_VOICE_ENABLED=true RELAY_ROLE=production MAC_ONLINE_CERT_CHECKS=true \
MAC_APP_IDENTITIES="Production:com.astold.app:6804007726,Sandbox:com.astold.app:6804007726" \
MAC_ID_PEPPER="$(printf 'p%.0s' {1..40})" APPLE_IAP_KEY_PATH=/run/secrets/apple-iap.p8 APPLE_IAP_KEY_ID=K \
APPLE_IAP_ISSUER_ID=I APPLE_IAP_BUNDLE_ID=com.astold.app \
node --input-type=module -e "import('./dist/config.js').then(m => { m.loadConfig(process.env); console.log('ok      production Mac config passes loadConfig') })" \
  || { echo "FAIL    loadConfig refused the production Mac config (run npm run build first)"; fail=1; }

exit $fail

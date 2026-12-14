#!/usr/bin/env bash
# Run after cargo's release WASM build and Godot's editor import.
# Only temporary profiles, test licenses and a dedicated in-memory server.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
wasm=${SMOKE_WASM:-"$PWD/server/carcombat/target/wasm32-unknown-unknown/release/carcombat.wasm"}
engine=${GODOT:-godot}
port=31582
url="http://127.0.0.1:$port"
test -s "$wasm"
work=$(mktemp -d)
export HOME="$work"
cleanup() {
    if [[ -n "${pid:-}" ]]; then
        pkill -P "$pid" 2>/dev/null || true
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
    rm -rf -- "$work"
}
trap cleanup EXIT
node server/steam/fixture.mjs "$work"
if curl -sf -o /dev/null "$url/v1/ping"; then echo "Port $port in use"; exit 2; fi
spacetime start --in-memory --data-dir "$work/lib" --listen-addr "127.0.0.1:$port" \
    --jwt-pub-key-path "$work/pub.pem" --jwt-priv-key-path "$work/priv.pem" \
    --non-interactive >"$work/server.log" 2>&1 &
pid=$!
for i in {1..80}; do
    if curl -sf -o /dev/null "$url/v1/ping"; then break; fi
    sleep .25
done
kill -0 "$pid"
cli() { spacetime --config-path "$work/owner.toml" "$@"; }
cli server add smoke --url "$url" --default >/dev/null
tok=$(curl -sf -X POST "$url/v1/identity" | python3 -c 'import json,sys;print(json.load(sys.stdin)["token"])')
cli login --token "$tok" >"$work/auth.log" 2>&1
unset tok
cli publish staging -s smoke --bin-path "$wasm" --no-config --delete-data=never --yes=migrate >"$work/publish.log"
check_account() {
    local id=$1 expected=$2 code
    code=$(printf 'Authorization: Bearer %s\n' "$(cat "$work/$id")" | curl -s -o "$work/reply" -w '%{http_code}' \
        -H @- -H 'Content-Type: application/json' -X POST "$url/v1/database/staging/call/confirm_steam" --data '[]')
    echo "Account $id HTTP $code"
    test "$code" = "$expected"
    if [[ "$expected" == 530 ]]; then grep -q 'Steam account required' "$work/reply"; fi
}
echo 'Before policy'
# No gate allows the connection but confirm_steam returns a reducer
# error (HTTP 530). A configured gate can reject at connect (403).
check_account p1 530
owner=$(cli login show | grep -Eo 'c200[a-f0-9]{60}')
cli sql staging -s smoke "INSERT INTO steam_gate (id,issuer,audience,locked,operator) VALUES (1,'https://accounts.example.test','jh:1001:staging',true,0x$owner)"
cli sql staging -s smoke "SELECT id FROM steam_gate" | grep -q '1'
echo 'After policy'
curl -sf -X POST "$url/v1/identity" | python3 -c 'import json,sys;print(json.load(sys.stdin)["token"])' > "$work/guest"
check_account guest 403
check_account p1 200
check_account p2 200
check_account other 403
check_account other_app 403
check_account expired 401
timeout 150 "$engine" --headless --path . --max-fps 36 -s tools/steam_gate_smoke.gd -- "$work" "$port" \
    2>&1 | tee "$work/godot.log"
if grep -Eq '^(SCRIPT )?ERROR:' "$work/godot.log"; then exit 1; fi
grep -q '^STEAM_GATE_DONE fails=0$' "$work/godot.log"

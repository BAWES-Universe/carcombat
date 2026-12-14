#!/usr/bin/env bash
# Concurrent, bounded Godot SDK rehearsal against an isolated local module.
#   GODOT=godot bash server/tools/rehearsal.sh ./carcombat.wasm --rooms=4 --seats=2 --seconds=45
# Each lobby has 32 seats in total. Humans are scripted independent clients.
set -euo pipefail
wasm=$(realpath "${1:?Supply the locked release WASM}")
shift
test -s "$wasm"
for arg in "$@"; do
    [[ "$arg" =~ ^--(rooms|seats|seconds)=[0-9]+$ ]] || { echo "Unknown option" >&2; exit 2; }
done
cd "$(dirname "$0")/../.."
godot=${GODOT:-godot}
command -v "$godot" >/dev/null
command -v spacetime >/dev/null
test -f .godot/global_script_class_cache.cfg || { echo "Import the project first" >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/jh-fleet.XXXXXXXX")
export HOME=$work XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache" XDG_DATA_HOME="$work/data"
unset STDB_URL
port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
url=http://127.0.0.1:$port
cleanup() {
    if [[ -n "${server:-}" ]]; then
        pkill -P "$server" 2>/dev/null || true
        kill "$server" 2>/dev/null || true
        wait "$server" 2>/dev/null || true
    fi
    rm -rf -- "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
spacetime start --in-memory --listen-addr "127.0.0.1:$port" --non-interactive --data-dir "$work/server" >"$work/log" 2>&1 &
server=$!
for _ in {1..90}; do
    curl --noproxy '*' -sf -o /dev/null "$url/v1/ping" && break
    sleep .2
done
kill -0 "$server" && curl --noproxy '*' -sf -o /dev/null "$url/v1/ping" || { echo "Loopback failed to start" >&2; exit 1; }
cli() { spacetime --config-path "$work/owner.toml" "$@"; }
cli server add localfleet --url "$url" --default >/dev/null
tok=$(curl --noproxy '*' -sf -X POST "$url/v1/identity" | python3 -c 'import json,sys;print(json.load(sys.stdin)["token"])')
cli login --token "$tok" >/dev/null 2>&1
unset tok
cli publish carcombat -s localfleet --bin-path "$wasm" --no-config --delete-data=never --yes=migrate >"$work/publish"
sha256sum "$wasm"
timeout 360 "$godot" --headless --max-fps 120 --path . -s tools/fleet_test.gd -- "--port=$port" "$@" 2>&1 | tee "$work/clients"
grep -qx 'FLEET_DONE fails=0' "$work/clients"
if grep -Eq 'SCRIPT ERROR:|^ERROR:' "$work/clients"; then
    echo "Engine or script errors invalidate this run" >&2
    exit 1
fi
for table in open_room rival_room car_state fire_event motion_debt pilot; do
    column=match_id
    case "$table" in
        motion_debt) column=mp_id ;;
    esac
    count=$(cli sql carcombat "SELECT $column FROM $table" -s localfleet 2>/dev/null | sed -n '3,$p' | wc -l)
    echo "FLEET_CLEAN $table $count"
    test "$count" -eq 0
done

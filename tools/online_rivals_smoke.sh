#!/usr/bin/env bash
# Two independent Godot processes and a disposable, loopback-only server.
# Import the project once and build the WASM first. No running database required.
#   GODOT=godot bash tools/online_rivals_smoke.sh path/to/carcombat.wasm [coop|wafra|ffa|couch|teams|bounty]
#   xvfb-run -a bash tools/online_rivals_smoke.sh module.wasm couch --shot=/tmp/live.png
# Set RIVALS_LOGS to retain client logs. The default suite runs all six cases.
set -euo pipefail
module=$(realpath "${1:?supply the compiled carcombat.wasm}")
suite=${2:-all}
shot=${3:-}
test -s "$module"
case "$suite" in
    all) cases=(coop wafra ffa couch teams bounty) ;;
    coop|wafra|ffa|couch|teams|bounty) cases=("$suite") ;;
    *) echo "Unknown case: $suite" >&2; exit 2 ;;
esac
if [[ ${RIVALS_SERIES:-0} == 1 && $suite != coop && $suite != couch ]]; then
    echo "Choose coop or couch for a Diwaniya rematch test" >&2
    exit 2
fi
if [[ -n $shot && ( $suite == all || $shot != --shot=/*.png ) ]]; then
    echo "Choose one case and an absolute --shot=/path/to/live.png" >&2
    exit 2
fi
cd "$(dirname "$0")/.."
godot=${GODOT:-godot}
command -v "$godot" >/dev/null
command -v spacetime >/dev/null
if [[ ! -f .godot/global_script_class_cache.cfg ]]; then
    echo "Import the project first with $godot --headless --import" >&2
    exit 2
fi
scratch=$(mktemp -d "${TMPDIR:-/tmp}/jh-rivals.XXXXXXXX")
logs=${RIVALS_LOGS:-"$scratch/logs"}
mkdir -p "$logs"
export HOME=$scratch XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache" XDG_DATA_HOME="$scratch/data"
export GODOT_SILENCE_ROOT_WARNING=1
port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
url=http://127.0.0.1:$port
host= guest= server=
cleanup() {
    for pid in "$host" "$guest" "$server"; do
        [[ -z $pid ]] && continue
        pkill -P "$pid" 2>/dev/null || :
        kill "$pid" 2>/dev/null || :
        wait "$pid" 2>/dev/null || :
    done
    rm -rf -- "$scratch"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
spacetime start --in-memory --listen-addr "127.0.0.1:$port" --non-interactive >"$scratch/standalone.log" 2>&1 &
server=$!
for ((i=0; i<100; ++i)); do
    curl -fs --noproxy '*' "$url/v1/ping" >/dev/null && break
    kill -0 "$server" || break
    sleep 0.2
done
if ! kill -0 "$server" || ! curl -fs --noproxy '*' "$url/v1/ping" >/dev/null; then
    tail -20 "$scratch/standalone.log"
    exit 1
fi
if ! spacetime publish carcombat -s "$url" --bin-path "$module" --delete-data=never --no-config --yes >"$scratch/publish.log" 2>&1; then
    tail -20 "$scratch/publish.log"
    exit 1
fi

host_limit=200
guest_limit=180
# RIVALS_FINISH=1 checks matching end-of-round results on the real clock.
if [[ ${RIVALS_FINISH:-0} == 1 || ${RIVALS_SERIES:-0} == 1 ]]; then host_limit=650; guest_limit=630; fi
for scenario in "${cases[@]}"; do
    echo "RIVALS_START $scenario on $url"
    sync_dir="$scratch/$scenario"
    mkdir "$sync_dir"
    host_log="$logs/$scenario-host.log"
    guest_log="$logs/$scenario-guest.log"
    render=(--headless)
    extra=()
    if [[ -n $shot ]]; then
        render=(--rendering-method gl_compatibility --audio-driver Dummy --windowed --resolution 1600x900)
        extra=("$shot")
    fi
    args=(--path . --max-fps 60 -s tools/online_rivals_client.gd -- "--port=$port" "--case=$scenario" "--sync=$sync_dir")
    : >"$host_log"  # Polling can run before the child creates or truncates the log.
    XDG_DATA_HOME="$sync_dir/host" timeout "$host_limit" "$godot" "${render[@]}" "${args[@]}" "${extra[@]}" >"$host_log" 2>&1 &
    host=$!
    code=
    for ((i=0; i<900; ++i)); do
        code=$(awk '/^RIVALS_ROOM /{print $2; exit}' "$host_log")
        [[ -n $code ]] && break
        kill -0 "$host" 2>/dev/null || break
        sleep 0.1
    done
    if [[ ! $code =~ ^[0-9]+$ ]]; then
        tail -50 "$host_log"
        exit 1
    fi
    XDG_DATA_HOME="$sync_dir/guest" timeout "$guest_limit" "$godot" --headless "${args[@]}" "--code=$code" >"$guest_log" 2>&1 &
    guest=$!
    rc=0
    wait "$host" || rc=1
    host=
    wait "$guest" || rc=1
    guest=
    for log in "$host_log" "$guest_log"; do
        grep -E '^(RIVALS|PASS |FAIL |SCRIPT ERROR:|ERROR:)' "$log" || :
        if ! grep -q '^RIVALS_DONE .*fails=0$' "$log" || grep -qE 'SCRIPT ERROR:|^ERROR:' "$log"; then
            rc=1
            tail -30 "$log"
        fi
    done
    if ((rc)); then exit 1; fi
done

#!/usr/bin/env bash
# Two game processes against an already published, loopback-only carcombat.
# PORT=3000 GODOT=godot bash tools/jal_online_smoke.sh [--map=jal|wafra] [--split] [--shot=/absolute/path.png] [--quality=performance]
# --split adds P2 to the host (three human seats + 29 bots). Default is two + 30.
# For --shot run under a display or xvfb-run. Set RIVALS_FINISH=1 for a full match.
set -euo pipefail
cd "$(dirname "$0")/.."
godot=${GODOT:-godot}
dir=$(mktemp -d "${TMPDIR:-/tmp}/jal-online.XXXXXXXX")
echo "JAL_LOGS $dir"
args=(--path . --max-fps 60 -s tools/jal_online_client.gd -- "--port=${PORT:-3000}" "--sync=$dir")
arena=jal
render=(--headless)
extra=()
for option in "$@"; do
    case "$option" in
        --map=jal|--map=wafra) arena=${option#*=} ;;
        --split|--quality=performance) args+=("$option") ;;
        --shot=/*.png)
            render=(--rendering-method gl_compatibility --audio-driver Dummy --windowed --resolution 1280x720 --disable-render-loop)
            extra+=("$option") ;;
        *) echo "Expected --map=jal|wafra, --split, --quality=performance or --shot=/absolute/path.png" >&2; exit 2 ;;
    esac
done
args+=("--map=$arena")
limit=240
if [[ ${RIVALS_FINISH:-0} == 1 ]]; then limit=660; fi
host= guest=
cleanup() {
    for pid in "$host" "$guest"; do
        if [[ -n $pid ]]; then kill "$pid" 2>/dev/null || :; wait "$pid" 2>/dev/null || :; fi
    done
}
trap cleanup EXIT
trap 'exit 130' INT TERM
: >"$dir/host.log"
XDG_DATA_HOME="$dir/host" timeout "$limit" "$godot" "${render[@]}" "${args[@]}" "${extra[@]}" >"$dir/host.log" 2>&1 &
host=$!
for ((i=0; i<1100; ++i)); do
    code=$(awk '/^RIVALS_ROOM /{print $2; exit}' "$dir/host.log")
    [[ -n $code ]] && break
    kill -0 "$host" 2>/dev/null || break
    sleep 0.1
done
if [[ ! $code =~ ^[0-9]+$ ]]; then tail -40 "$dir/host.log"; exit 1; fi
XDG_DATA_HOME="$dir/guest" timeout "$limit" "$godot" --headless "${args[@]}" "--code=$code" >"$dir/guest.log" 2>&1 &
guest=$!
rc=0
wait "$host" || rc=1
host=
wait "$guest" || rc=1
guest=
for log in "$dir/host.log" "$dir/guest.log"; do
    grep -E '^(RIVALS|JAL|WAFRA|FRONTIER|PASS |FAIL |SCRIPT ERROR:|ERROR:)' "$log" || :
    if ! grep -q "^RIVALS_DONE $arena fails=0$" "$log" || grep -qE 'SCRIPT ERROR:|^ERROR:' "$log"; then
        rc=1
        tail -30 "$log"
    fi
done
exit "$rc"

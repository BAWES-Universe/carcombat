#!/usr/bin/env bash
# Start a disposable loopback-only server and publish this checkout as carcombat.
#   GODOT=godot PORT=3000 bash tools/garage_online_smoke.sh [case]
# Optional screenshot also saves the full roster beside it with -field.png.
#   xvfb-run -a bash tools/garage_online_smoke.sh jal --shot=/tmp/jal-garage.png
set -euo pipefail
cd "$(dirname "$0")/.."
godot=${GODOT:-godot}
port=${PORT:-3000}
scenario=${1:-all}
shot=${2:-}
cases=(jal duos heatball coop teams wafra pitch ffa bounty)
if [[ $scenario != all ]]; then
    if [[ ! $scenario =~ ^[a-z]+$ || " ${cases[*]} " != *" $scenario "* ]]; then
        echo "Choose one case or all: ${cases[*]}" >&2
        exit 2
    fi
    cases=("$scenario")
fi
if [[ -n $shot && ( $scenario == all || $shot != --shot=/*.png ) ]]; then
    echo 'Choose one case and an absolute --shot=/path/to/garage.png' >&2
    exit 2
fi
tmp=$(mktemp -d)
echo "Garage logs: $tmp"
for name in "${cases[@]}"; do
    dir="$tmp/$name"
    mkdir -p "$dir"/{host,guest}
    args=(--path . --max-fps 60 -s tools/garage_online_client.gd -- "--port=$port" "--case=$name" "--sync=$dir")
    render=(--headless)
    extra=()
    if [[ -n $shot ]]; then
        render=(--rendering-method gl_compatibility --audio-driver Dummy --windowed --resolution 1600x900 --disable-render-loop)
        extra=("$shot")
    fi
    echo "GARAGE_START $name"
    : > "$dir/host.log"
    XDG_DATA_HOME="$dir/host" timeout 210 "$godot" "${render[@]}" "${args[@]}" "${extra[@]}" >"$dir/host.log" 2>&1 &
    host=$!
    code=
    for ((i=0; i<900; ++i)); do
        code=$(awk '/^GARAGE_ROOM /{print $2; exit}' "$dir/host.log")
        [[ -n $code ]] && break
        if grep -q "SCRIPT ERROR:" "$dir/host.log"; then break; fi
        kill -0 "$host" 2>/dev/null || break
        sleep 0.1
    done
    if [[ ! $code =~ ^[0-9]+$ ]]; then
        tail -40 "$dir/host.log"
        kill "$host" 2>/dev/null || true
        exit 1
    fi
    rc=0
    XDG_DATA_HOME="$dir/guest" timeout 180 "$godot" --headless "${args[@]}" "--code=$code" >"$dir/guest.log" 2>&1 || rc=1
    wait "$host" || rc=1
    for log in "$dir"/{host,guest}.log; do
        grep -E '^(GARAGE_GRID|RIVALS_DONE)' "$log" || true
        if ! grep -q '^RIVALS_DONE .*fails=0$' "$log" || grep -qE 'SCRIPT ERROR:|^ERROR:' "$log"; then
            tail -40 "$log"
            rc=1
        fi
    done
    if ((rc)); then exit 1; fi
done

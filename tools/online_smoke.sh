#!/usr/bin/env bash
# Two headless game clients in one online match against a LOCAL SpacetimeDB.
#   spacetime start                                     # separate terminal (port 3000)
#   (cd server/carcombat && spacetime publish carcombat -s local --yes)
#   bash tools/online_smoke.sh [live_seconds]
# Exit code = failed checks across both clients. Not in CI yet (needs the SpacetimeDB server).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/workspace/tools/godot4.6/Godot_v4.6.3-stable_linux.x86_64}"
LIVE="${1:-25}"
timeout $((LIVE + 120)) "$GODOT" --headless --path . -s tools/online_client.gd -- --role=host --live="$LIVE" --mode="${MODE:-deathmatch}" --map="${MAP:-junkyard}" > logs.online_host.txt 2>&1 &
H=$!
sleep 4
timeout $((LIVE + 120)) "$GODOT" --headless --path . -s tools/online_client.gd -- --role=join --live="$LIVE" --map="${MAP:-junkyard}" > logs.online_join.txt 2>&1 &
J=$!
wait $H; rh=$?
wait $J; rj=$?
grep -hE "ONLINE_|PASS|FAIL|NET " logs.online_host.txt logs.online_join.txt
echo "host exit=$rh join exit=$rj"
exit $((rh + rj))

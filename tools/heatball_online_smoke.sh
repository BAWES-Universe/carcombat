#!/usr/bin/env bash
# Run after publishing a local test database. SPLIT=1 uses three local seats
# on two independent game clients with one server bot instead of two.
# PORT=3000 DB=carcombat GODOT=godot FULL=1 bash tools/heatball_online_smoke.sh
# Set SHOT=/absolute/path.jpg to render the host on your display.
set -eu
cd "$(dirname "$0")/.."
G="${GODOT:-godot}"
url="http://127.0.0.1:${PORT:-3000}"
db="${DB:-carcombat}"
tmp="$(mktemp -d)"
echo "Heatball logs: $tmp"
opts=()
limit=180
if [[ "${FULL:-}" == 1 ]]; then opts+=(--full); limit=440; fi
if [[ "${SPLIT:-}" == 1 ]]; then opts+=(--split); fi
mkdir -p "$tmp/join" "$tmp/host"
client() {
  local role="$1"; shift
  local runner=(--headless)
  if [[ "$role" == host && -n "${SHOT:-}" ]]; then
    runner=(--rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy)
    set -- "$@" "--shot=$SHOT" --quality=performance
  fi
  HOME="$tmp/$role" timeout "$limit" "$G" "${runner[@]}" --path . -s tools/heatball_online_client.gd -- \
    "$url" "$db" "$tmp" "${opts[@]}" "$@" >"$tmp/$role.log" 2>&1
}
client host --create &
host=$!
for i in {1..650}; do
  if [[ -s "$tmp/invite" ]] || ! kill -0 "$host" 2>/dev/null; then break; fi
  sleep 0.1
done
if [[ ! -s "$tmp/invite" ]]; then cat "$tmp/host.log"; exit 1; fi
rc=0
client join "--code=$(cat "$tmp/invite")" || rc=1
wait "$host" || rc=1
grep -hE 'PASS|FAIL|DONE|FIRST_GOAL|FINAL_SCORE|ERROR|NET joined' "$tmp/"*.log || true
if grep -qE 'ERROR|FAIL' "$tmp/"*.log; then exit 1; fi
for log in "$tmp/"*.log; do grep -q 'HEATBALL_ONLINE_DONE fails=0' "$log" || exit 1; done
[[ "$(grep -h '^FIRST_GOAL ' "$tmp/"*.log | sort -u | wc -l)" -eq 1 ]] || exit 1
if [[ "${FULL:-}" == 1 ]]; then
  for log in "$tmp/"*.log; do grep -q '^FINAL_SCORE ' "$log" || exit 1; done
  [[ "$(grep -h '^FINAL_SCORE ' "$tmp/"*.log | sort -u | wc -l)" -eq 1 ]] || exit 1
fi
exit "$rc"

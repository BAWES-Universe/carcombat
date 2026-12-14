#!/usr/bin/env bash
# Local mirror of .github/workflows/verify.yml, plus the fixed-step playlist regression suite.
#
#   tools/ci_local.sh              # run the full local suite
#   tools/ci_local.sh --keep       # leave shot.png / overview.png / logs.*.txt for inspection
#
# Exit code = number of failing enforced checks (brawl is reported, not enforced — it is flaky).
set -uo pipefail

# Godot 4.6.3 stable (matches verify.yml). Shared agent box: /workspace/tools/godot4.6/.
GODOT_DEFAULT=/workspace/tools/godot4.6/Godot_v4.6.3-stable_linux.x86_64
[ -x "$GODOT_DEFAULT" ] || GODOT_DEFAULT="$HOME/tools/godot4.6/Godot_v4.6.3-stable_linux.x86_64"
GODOT="${GODOT:-$GODOT_DEFAULT}"
CAPTURE_METHOD="gl_compatibility"
CAPTURE_DRIVER="opengl3"
KEEP=0
[ "${1:-}" = "--keep" ] && KEEP=1

cd "$(dirname "$0")/.." || exit 1
[ -x "$GODOT" ] || { echo "FAIL godot binary not found: $GODOT (set GODOT=...)"; exit 1; }

fails=0
run() {  # run <label> <log> <cmd...>
	local label="$1" log="$2"; shift 2
	echo "=== $label ==="
	"$@" >"$log" 2>&1
	local rc=$?
	tail -n 3 "$log"
	if [ $rc -ne 0 ]; then
		echo "FAIL $label (exit $rc) — see $log"
		fails=$((fails + 1))
	else
		echo "PASS $label"
	fi
}

echo "godot: $("$GODOT" --version)"

# 1. import gate
"$GODOT" --headless --path . --import >logs.import.txt 2>&1
if grep -qE 'SCRIPT ERROR|Parse Error' logs.import.txt; then
	echo "FAIL import gate — see logs.import.txt"; fails=$((fails + 1))
else
	echo "PASS import gate"
fi

run "roster export" logs.roster.txt "$GODOT" --headless --path . -s server/tools/export_roster.gd -- --check

# 2-4. enforced assertion suites (exit code = failures)
run "logic_test"    logs.logic.txt    "$GODOT" --headless --path . -s tools/logic_test.gd
run "devtools_test" logs.devtools.txt "$GODOT" --headless --path . -s tools/devtools_test.gd
run "combat_test"   logs.combat.txt   "$GODOT" --headless --path . -s tools/combat_test.gd

run "pickup_test"   logs.pickup.txt   "$GODOT" --headless --path . -s tools/pickup_test.gd
run "handling_test" logs.handling.txt "$GODOT" --headless --path . -s tools/handling_test.gd
run "ui_test"       logs.ui.txt       "$GODOT" --headless --path . -s tools/ui_test.gd
run "map_test"      logs.maps.txt     "$GODOT" --headless --path . -s tools/map_test.gd
run "net_test"      logs.net.txt      "$GODOT" --headless --path . -s tools/net_test.gd
run "playlist_test" logs.playlist.txt "$GODOT" --headless --fixed-fps 60 --path . -s tools/playlist_test.gd
run "pause_test"    logs.pause.txt    "$GODOT" --headless --path . -s tools/pause_test.gd
run "bounty_test"   logs.bounty.txt   "$GODOT" --headless --fixed-fps 60 --path . -s tools/bounty_test.gd
run "clash_test"    logs.clash.txt    "$GODOT" --headless --fixed-fps 60 --path . -s tools/clash_test.gd
run "rush_test"     logs.rush.txt     "$GODOT" --headless --fixed-fps 60 --path . -s tools/rush_test.gd
run "vertical_test" logs.vertical.txt "$GODOT" --headless --fixed-fps 60 --path . -s tools/vertical_test.gd

# Desktop controls and room selection are testable without SDL hardware or a server.
for suite in controller_seats gamepad pad_prompts weapon_selector rooms online_series friends_menu rivals_ui garage garage_local find_game play_hub royale local_crown broadcast safat driver signature_show tour night_shift coachwork atlas navigation livery harbor visual takeoff flight_school weapon_rack afterburn ordnance_fx combat_sync impact deployment mouse wafra jal frontier_routes frontier_terrain frontier_height_cache frontier_stops supply fair_fight supply_run steam_diagnostics steam_progress steam_social steam_account first_drive demo_sampler driver_gallery cast_prints; do
	run "${suite}_test" "logs.$suite.txt" "$GODOT" --headless --fixed-fps 60 --path . -s "tools/${suite}_test.gd"
done

run "settings_persist_test" logs.settings.txt env GODOT="$GODOT" bash tools/controls_persistence.sh
run "audio_test" logs.audio.txt "$GODOT" --headless --fixed-fps 60 --path . -s tools/audio_test.gd -- --audio-test
run "encore_test" logs.encore.txt "$GODOT" --headless --fixed-fps 60 --path . -s tools/encore_test.gd -- --audio-test
run "driver_radio_test" logs.driver_radio.txt "$GODOT" --headless --fixed-fps 60 --path . -s tools/driver_radio_test.gd -- --audio-test

# 5. flaky soak — reported only, matching CI
echo "=== brawl_test (informational) ==="
"$GODOT" --headless --path . -s tools/brawl_test.gd >logs.brawl.txt 2>&1
grep -E 'BRAWL_SUMMARY|BRAWL_DONE' logs.brawl.txt || true

# 6. captures
for tool in shot overview; do
	echo "=== $tool ==="
	xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path . \
		--rendering-method "$CAPTURE_METHOD" --rendering-driver "$CAPTURE_DRIVER" --audio-driver Dummy -s "tools/$tool.gd" \
		> "logs.$tool.txt" 2>&1
	if grep -qE 'PROBE_SHOT|OVERVIEW_SHOT' "logs.$tool.txt"; then
		echo "PASS $tool"
	else
		echo "FAIL $tool — see logs.$tool.txt"; fails=$((fails + 1))
	fi
done

if [ $KEEP -eq 0 ]; then
	rm -f logs.*.txt
fi

echo "---"
echo "enforced failures: $fails  (brawl is informational; open the PNGs before calling it good)"
exit $fails

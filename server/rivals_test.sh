#!/usr/bin/env bash
# A fresh loopback database and isolated identities. The smoke harness owns cleanup.
# Run bash server/rivals_test.sh, optionally with PREVIOUS_WASM / RIVALS_WASM
# absolute paths. RIVALS_IDLE_SOAK=1 adds an unscaled room expiry check.
# RIVALS_SAMPLE=1 also measures a 45-second match with seven computer drivers.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  exec bash "$(dirname "$0")/smoke_test.sh" --rivals
fi

count_rows() { sql "$1" | wc -l | tr -d ' '; }
current_room() { val "SELECT current_match FROM player WHERE name = 'Alice'" | opt; }
seats() { count_rows "SELECT id FROM match_player WHERE match_id = $1"; }
check_closed() {
  local table
  for table in rival_room rival_clock pilot absent departed rival_flight rival_exposure substitute_score; do
    check "no $table left for room $1" "$(count_rows "SELECT match_id FROM $table WHERE match_id = $1")" 0
  done
}
not_equal() {
  if [[ -n "$2" && "$2" != "$3" ]]; then ok "$1"; else bad "$1"; fi
}

say "server admission policy"
mkid guest
for entry in 'alice Alice' 'bob Bob' 'guest Guest' 'owner Owner'; do
  as "${entry% *}" set_name "\"${entry#* }\"" >/dev/null
done
PROFILES=$(count_rows "SELECT name FROM player")
UNLOCKS=$(count_rows "SELECT id FROM unlock")
expect_err "bounded map key" "identifier too long" alice create_rival_match "$(printf '"%0129d"' 0)" '"deathmatch"' 4 1 false
expect_err "unknown arena rejected" "unsupported map or mode" alice create_rival_match '"void"' '"deathmatch"' 4 1 false
expect_err "unsupported playlist rejected" "unsupported map or mode" alice create_rival_match '"junkyard"' '"heatball"' 4 1 false
expect_err "no empty field" "invalid rival settings" alice create_rival_match '"junkyard"' '"deathmatch"' 1 1 false
expect_err "ordinary capacity" "invalid rival settings" alice create_rival_match '"junkyard"' '"deathmatch"' 9 1 false
expect_err "royale capacity" "invalid rival settings" alice create_rival_match '"wafra"' '"royale"' 33 1 false
expect_err "unknown skill" "invalid rival settings" alice create_rival_match '"junkyard"' '"bounty"' 4 3 false
expect_err "co-op requires teams" "invalid rival settings" alice create_rival_match '"junkyard"' '"deathmatch"' 4 1 true
expect_err "co-op requires equal halves" "invalid rival settings" alice create_rival_match '"junkyard"' '"team_deathmatch"' 5 1 true
expect_err "co-op requires four seats" "invalid rival settings" alice create_rival_match '"junkyard"' '"team_deathmatch"' 2 1 true
check "failed requests roll back" "$(count_rows 'SELECT id FROM game_match')" 0
check "failed requests reserve no seat" "$(current_room)" none
# SpacetimeDB 2.18 hides private schedulers from players. The database owner
# can reach the reducer but still cannot act as the scheduler.
CLOCK='{"scheduled_id":0,"scheduled_at":{"Time":[0]},"match_id":1,"step":0}'
expect_err "timer private to clients" "No such procedure" alice rival_tick "$CLOCK"
expect_err "database owner cannot advance simulation" "not callable by clients" owner rival_tick "$CLOCK"

say "co-op seats, countdown and drop-in"
as alice create_rival_match '"junkyard"' '"team_deathmatch"' 4 2 true >/dev/null
MID=$(current_room)
check "total field includes host" "$(seats "$MID")" 4
check "host on home team" "$(val "SELECT team FROM match_player WHERE match_id = $MID AND name = 'Alice'")" 1
check "away team full" "$(count_rows "SELECT id FROM match_player WHERE match_id = $MID AND team = 2")" 2
as bob join_match "$MID" >/dev/null
check "friend on home team" "$(val "SELECT team FROM match_player WHERE match_id = $MID AND name = 'Bob'")" 1
check "friend replaced a rival" "$(seats "$MID")" 4
expect_err "no human on opposing team" "co-op team is full" guest join_match "$MID"
as bob leave_match >/dev/null
check "lobby vacancy refilled" "$(seats "$MID")" 4
as alice set_ready "$MID" true >/dev/null
expect_err "grid closed for fresh seats" "countdown in progress" bob join_match "$MID"
sleep 3.5
check "room started" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(live = ())"
as bob join_match "$MID" >/dev/null
B=$(val "SELECT id FROM match_player WHERE match_id = $MID AND name = 'Bob'")
check "live friend on home team" "$(val "SELECT team FROM match_player WHERE id = $B")" 1
check "live friend spawned" "$(val "SELECT spawn_seq FROM car_state WHERE mp_id = $B")" 1
expect_err "server fire IDs protected" "reserved shot" bob fire_weapon "$MID" 2147483648 '"mg"' 0 0 0 0 0 -1 '{"none":[]}'

check "opening ceasefire" "$(count_rows "SELECT id FROM fire_event WHERE match_id = $MID")" 0
say "one live client, reconnect and explicit leave"
# Reducer CLI calls disconnect immediately. Hold a separate subscription on the
# host identity so the server simulates while Bob is disconnected.
spacetime --config-path "$WORK/alice.toml" subscribe -s smoke --timeout 42 "$DB" \
  "SELECT * FROM game_match WHERE id = $MID" >"$WORK/listener.log" 2>&1 &
LISTENER=$!
sleep 2
check "one real socket present" "$(val "SELECT connected FROM match_player WHERE match_id = $MID AND name = 'Alice'")" true
check "one clock for this room" "$(count_rows "SELECT match_id FROM rival_clock WHERE match_id = $MID")" 1
BEFORE=$(sql "SELECT x, z FROM car_state WHERE mp_id = $B")
sleep 6
not_equal "pilot moved disconnected car after grace" "$(sql "SELECT x, z FROM car_state WHERE mp_id = $B")" "$BEFORE"
as bob join_match "$MID" >/dev/null
check "reconnect kept same seat" "$(val "SELECT id FROM match_player WHERE match_id = $MID AND name = 'Bob'")" "$B"
check "reconnect gave no new life" "$(val "SELECT spawn_seq FROM car_state WHERE mp_id = $B")" 1
sleep 4
expect_err "server hit reports protected" "reserved shot" bob report_hit "$MID" 2147483648 "$B" 1
as bob leave_match >/dev/null
check "live vacancy refilled" "$(seats "$MID")" 4
check "departed seat retired" "$(count_rows "SELECT id FROM match_player WHERE id = $B")" 0
expect_err "no second life by leaving" "already left" bob join_match "$MID"
as guest join_match "$MID" >/dev/null
check "new arrival replaces home rival" "$(val "SELECT team FROM match_player WHERE match_id = $MID AND name = 'Guest'")" 1
DEADLINE=$((SECONDS + 15))
while (( SECONDS < DEADLINE )); do
  if [[ "$(count_rows "SELECT id FROM fire_event WHERE match_id = $MID AND shot_id >= 2147483648")" -gt 0 ]]; then break; fi
  sleep 0.5
done
not_equal "server-controlled attacks visible" "$(count_rows "SELECT id FROM fire_event WHERE match_id = $MID AND shot_id >= 2147483648")" 0
kill "$LISTENER" 2>/dev/null || true
wait "$LISTENER" 2>/dev/null || true
as guest leave_match >/dev/null
as alice leave_match >/dev/null
check "empty match closed" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(finished = ())"
check_closed "$MID"

say "royale elimination and persistent progression"
as alice create_rival_match '"safat"' '"royale"' 2 0 false >/dev/null
MID=$(current_room)
as alice set_ready "$MID" true >/dev/null
sleep 3.5
expect_err "royale cannot replace a live rival" "roster locked" guest join_match "$MID"
as alice leave_match >/dev/null
not_equal "last rival wins on forfeit" "$(val "SELECT winner_mp FROM game_match WHERE id = $MID" | opt)" none
check "forfeiting player gets no XP" "$(val "SELECT xp FROM player WHERE name = 'Alice'")" 0
check "no persistent rival accounts" "$(count_rows 'SELECT name FROM player')" "$PROFILES"
check "no rival cosmetic unlocks" "$(count_rows 'SELECT id FROM unlock')" "$UNLOCKS"
check_closed "$MID"

if [ "${RIVALS_IDLE_SOAK:-0}" = 1 ]; then
  say "idle disconnected room releases profiles"
  as alice create_rival_match '"wafra"' '"royale"' 32 1 false >/dev/null
  MID=$(current_room)
  check "full Wafra field" "$(seats "$MID")" 32
  sleep 67
  check "no abandoned seats" "$(seats "$MID")" 0
  check "disconnected profile released" "$(current_room)" none
  check_closed "$MID"
fi

if [ "${RIVALS_SAMPLE:-0}" = 1 ]; then
  say "45-second Junkyard sample, one stationary subscriber and seven hard rivals"
  as alice create_rival_match '"junkyard"' '"deathmatch"' 8 2 false >/dev/null
  MID=$(current_room)
  as alice set_ready "$MID" true >/dev/null
  spacetime --config-path "$WORK/alice.toml" subscribe -s smoke --timeout 60 "$DB" \
    "SELECT * FROM game_match WHERE id = $MID" >"$WORK/sample.log" 2>&1 &
  LISTENER=$!
  sleep 45
  # Observe the mix. Driver routes and weapon choices differ with the room seed.
  for table in fire_event kill_event damage_event rival_flight; do
    echo "$table by weapon (damage history covers only the last 10–15 seconds)"
    sql "SELECT weapon FROM $table WHERE match_id = $MID" | sort | uniq -c
  done
  echo "Room clock step"
  sql "SELECT step FROM rival_clock WHERE match_id = $MID"
  not_equal "AI fired" "$(count_rows "SELECT id FROM fire_event WHERE match_id = $MID")" 0
  kill "$LISTENER" 2>/dev/null || true
  wait "$LISTENER" 2>/dev/null || true
  as alice leave_match >/dev/null
fi

say "a deployed team field may grow beyond its initial minimum"
as alice create_rival_match '"junkyard"' '"team_deathmatch"' 2 1 false >/dev/null
MID=$(current_room)
as alice set_ready "$MID" true >/dev/null
sleep 3.5
as bob join_match "$MID" >/dev/null
as guest join_match "$MID" >/dev/null
check "extra human grows grid" "$(seats "$MID")" 3
as guest leave_match >/dev/null
check "vacancy above minimum still backfilled" "$(seats "$MID")" 3
check "vacated team still has two seats" "$(count_rows "SELECT id FROM match_player WHERE match_id = $MID AND team = 1")" 2
as bob leave_match >/dev/null
as alice leave_match >/dev/null
check_closed "$MID"


say "unplayed AI rooms do not leave orphan roster entries"
as alice create_rival_match '"wafra"' '"royale"' 32 1 false >/dev/null
MID=$(current_room)
as alice leave_match >/dev/null
check "unplayed room removed" "$(count_rows "SELECT id FROM game_match WHERE id = $MID")" 0
check "unplayed seats removed" "$(seats "$MID")" 0
check_closed "$MID"

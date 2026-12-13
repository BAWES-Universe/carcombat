# Sourced by server/smoke_test.sh --public in a throwaway local database.
# The CLI connects and disconnects on each call. This deliberately exercises reconnects.

count_rows() { sql "$1" | wc -l | tr -d ' '; }
check_cleanup() {
  local table
  for table in car_state car_upgrade map_object pickup_pad damage_event fire_event salvage_drop; do
    check "no $table for closed match $1" "$(count_rows "SELECT match_id FROM $table WHERE match_id = $1")" 0
  done
}

say "bounded profile and catalog inputs"
as alice set_name '"Alice"' >/dev/null
as bob set_name '"Bob"' >/dev/null
mkid guest
as guest set_name '"Driver"' >/dev/null
expect_err "long identifier" "identifier too long" alice create_match "$(printf '"%0129d"' 0)" '"deathmatch"' 2 120
expect_err "long profile" "name too long" alice set_name "$(printf '"%0257d"' 0)"

say "live friend drop-in, seat preservation and history isolation"
as alice create_match '"flare_field"' '"deathmatch"' 2 120 >/dev/null
MID=$(val "SELECT id FROM game_match")
check "map objects created" "$(count_rows "SELECT id FROM map_object WHERE match_id = $MID")" 8
as bob join_match "$MID" >/dev/null
as alice set_ready "$MID" true >/dev/null
as bob set_ready "$MID" true >/dev/null
expect_err "fresh seat waits for Live" "countdown in progress, retry when live" guest join_match "$MID"
as bob join_match "$MID" >/dev/null
check "original grid retained on reconnect" "$(count_rows "SELECT id FROM match_player WHERE match_id = $MID")" 2
sleep 3.5
check "started" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(live = ())"
as guest join_match "$MID" >/dev/null
GUEST=$(val "SELECT id FROM match_player WHERE match_id = $MID AND name = 'Driver'")
check "late join spawned" "$(val "SELECT spawn_seq FROM car_state WHERE mp_id = $GUEST")" 1
as guest join_match "$MID" >/dev/null
check "reconnected to one existing seat" "$(count_rows "SELECT id FROM match_player WHERE match_id = $MID AND name = 'Driver'")" 1
check "no free respawn" "$(val "SELECT spawn_seq FROM car_state WHERE mp_id = $GUEST")" 1
as guest set_name '"Road"' >/dev/null
check "live seat renamed" "$(val "SELECT name FROM match_player WHERE id = $GUEST")" Road
as guest leave_match >/dev/null
expect_err "explicit leave blocks duplicate seat" "already left" guest join_match "$MID"
expect_err "departed seat cannot send input" "not in this match" guest update_car_state "$MID" 0 0 0 0 0 0 1 0 0 0 1
as guest create_match '"wafra"' '"royale"' 0 0 >/dev/null
NEXT=$(val "SELECT id FROM game_match WHERE map_id = 'wafra'")
as guest set_name '"Dawn"' >/dev/null
as alice leave_match >/dev/null
as bob leave_match >/dev/null
check "played round retained" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(finished = ())"
check "old name unchanged" "$(val "SELECT name FROM match_player WHERE id = $GUEST")" Road
check "next room remains active" "$(val "SELECT current_match FROM player WHERE name = 'Dawn'" | opt)" "$NEXT"
check_cleanup "$MID"
as guest leave_match >/dev/null
check "unplayed room removed" "$(count_rows "SELECT id FROM game_match WHERE id = $NEXT")" 0
check_cleanup "$NEXT"

if [ "${LOBBY_SOAK:-0}" = 1 ]; then
  say "disconnected lobby expires after 180 seconds plus one housekeeping tick"
  as alice create_match '"wafra"' '"royale"' 0 0 >/dev/null
  STALE=$(val "SELECT id FROM game_match WHERE map_id = 'wafra'")
  as bob join_match "$STALE" >/dev/null
  sleep 60
  as bob join_match "$STALE" >/dev/null
  check "resumed before deadline" "$(count_rows "SELECT id FROM match_player WHERE match_id = $STALE")" 2
  sleep 130
  check "disconnected host released" "$(val "SELECT current_match FROM player WHERE name = 'Alice'" | opt)" none
  check "reconnect reset guest deadline" "$(count_rows "SELECT id FROM match_player WHERE match_id = $STALE")" 1
  sleep 60
  check "last seat released" "$(val "SELECT current_match FROM player WHERE name = 'Bob'" | opt)" none
  check "abandoned room removed" "$(count_rows "SELECT id FROM game_match WHERE id = $STALE")" 0
  check_cleanup "$STALE"
fi

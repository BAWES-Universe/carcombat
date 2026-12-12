# Sourced by server/smoke_test.sh --royale. Never run against a shared game.
# These are CLI identities with parked cars, not a load or latency benchmark.

count_rows() { sql "$1" | wc -l | tr -d ' '; }
wait_for_phase() {
  local mid=$1 phase=$2 max_seconds=$3 deadline status
  deadline=$((SECONDS + max_seconds))
  while (( SECONDS < deadline )); do
    status=$(val "SELECT state FROM game_match WHERE id = $mid")
    if [ "$status" = "($phase = ())" ]; then
      ok "match $mid reached $phase"
      return
    fi
    sleep 0.25
  done
  bad "match $mid stuck at $status, expected $phase"
  exit 1
}

say "Dust Crown on Safat, 16 seats and 1 reserve"
as alice set_name '"Alice"' >/dev/null
as bob set_name '"Bob"' >/dev/null
as alice create_match '"safat"' '"royale"' 1 24 >/dev/null
MID=$(val "SELECT id FROM game_match")
check "cap" "$(val "SELECT max_players FROM game_match WHERE id = $MID")" 16
check "no kill target" "$(val "SELECT kill_target FROM game_match WHERE id = $MID")" 0
as bob join_match "$MID" >/dev/null
for i in $(seq 3 16); do
  mkid "seat$i"
  as "seat$i" join_match "$MID" >/dev/null
done
expect_err "17th blocked" "match is full" owner join_match "$MID"
as alice set_ready "$MID" true >/dev/null
as bob set_ready "$MID" true >/dev/null
for i in $(seq 3 15); do as "seat$i" set_ready "$MID" true >/dev/null; done
check "waiting for last ready" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(lobby = ())"
as seat16 set_ready "$MID" true >/dev/null
check "everyone on a different start" "$(sql "SELECT spawn_id FROM match_player WHERE match_id = $MID" | sort -u | wc -l | tr -d ' ')" 16
expect_err "countdown lock" "roster locked" owner join_match "$MID"
wait_for_phase "$MID" live 8

say "single life, explicit forfeit and reconnect"
A=$(val "SELECT id FROM match_player WHERE match_id = $MID AND name = 'Alice'")
B=$(val "SELECT id FROM match_player WHERE match_id = $MID AND name = 'Bob'")
as alice report_self_destruct "$MID" >/dev/null
as bob leave_match >/dev/null
check "first wreck" "$(val "SELECT score FROM match_player WHERE id = $A")" -16
check "forfeit takes 15th place" "$(val "SELECT score FROM match_player WHERE id = $B")" -15
expect_err "quitter cannot take second life" "roster locked" bob join_match "$MID"
expect_err "late join blocked" "roster locked" owner join_match "$MID"
as alice join_match "$MID" >/dev/null
expect_err "spectators cannot fire" "dead cars" alice fire_weapon "$MID" 1 '"mg"' 0 0 0 0 0 -1 '{"none":[]}'
expect_err "spectators cannot collect" "dead cars" alice claim_pickup "$MID" '"heat_1"'
expect_err "spectators cannot upgrade" "eliminated drivers" alice buy_upgrade "$MID" '"armor"'
sleep 2.4
check "no respawn after normal delay" "$(val "SELECT alive FROM match_player WHERE id = $A")" false
check "spawn sequence unchanged" "$(val "SELECT spawn_seq FROM car_state WHERE mp_id = $A")" 1
check "reconnect did not add a seat" "$(count_rows "SELECT id FROM match_player WHERE match_id = $MID")" 16

say "parked cars take storm damage even with no updates"
wait_for_phase "$MID" results 32
if [ "$(count_rows "SELECT id FROM kill_event WHERE match_id = $MID AND weapon = 'storm'")" -gt 0 ]; then
  ok "storm eliminations recorded"
else
  bad "missing storm KO"
fi
WINNER=$(val "SELECT winner_mp FROM game_match WHERE id = $MID" | opt)
check "first place wins" "$(val "SELECT id FROM match_player WHERE match_id = $MID AND score = -1")" "$WINNER"
check "all placements are unique" "$(sql "SELECT score FROM match_player WHERE match_id = $MID" | sort -n | xargs)" "$(seq -16 -1 | xargs)"
check "no double eliminations" "$(count_rows "SELECT id FROM match_player WHERE match_id = $MID AND deaths > 1")" 0

say "abandoned countdown, then last driver standing"
as bob create_match '"furnace"' '"royale"' 0 0 >/dev/null
MID=$(val "SELECT id FROM game_match WHERE map_id = 'furnace'")
check "default duration" "$(val "SELECT time_limit_s FROM game_match WHERE id = $MID")" 150
as owner join_match "$MID" >/dev/null
as owner set_ready "$MID" true >/dev/null
as bob set_ready "$MID" true >/dev/null
as owner leave_match >/dev/null
wait_for_phase "$MID" lobby 3
as owner join_match "$MID" >/dev/null
as owner set_ready "$MID" true >/dev/null
check "ready reset for remaining driver" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(lobby = ())"
as bob set_ready "$MID" true >/dev/null
wait_for_phase "$MID" live 8
B=$(val "SELECT id FROM match_player WHERE match_id = $MID AND name = 'Bob'")
as owner leave_match >/dev/null
check "last driver ends match" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(results = ())"
check "last driver wins" "$(val "SELECT winner_mp FROM game_match WHERE id = $MID" | opt)" "$B"
check "survivor rank" "$(val "SELECT score FROM match_player WHERE id = $B")" -1

say "timeout orders surviving cars by health then kills then seat"
as alice leave_match >/dev/null
as alice create_match '"junkyard"' '"royale"' 0 10 >/dev/null
MID=$(val "SELECT id FROM game_match WHERE map_id = 'junkyard'")
as owner join_match "$MID" >/dev/null
for driver in alice owner; do
  as "$driver" choose_car "$MID" '"armor"' >/dev/null
  as "$driver" set_ready "$MID" true >/dev/null
done
wait_for_phase "$MID" results 20
check "two surviving armored cars" "$(count_rows "SELECT id FROM match_player WHERE match_id = $MID AND alive = true")" 2
EXPECTED=$(sql "SELECT id, health, kills FROM match_player WHERE match_id = $MID" | sort -t'|' -k2,2nr -k3,3nr -k1,1n | head -1 | cut -d'|' -f1)
check "timeout winner" "$(val "SELECT winner_mp FROM game_match WHERE id = $MID" | opt)" "$EXPECTED"
check "timeout ranks" "$(sql "SELECT score FROM match_player WHERE match_id = $MID" | sort -n | xargs)" "-2 -1"

say "Wafra Frontier, full 32-driver field and a reserve"
# Fresh identities keep this independent of previous Results clean-up timers.
for i in $(seq 1 33); do mkid "w$i"; done
as w1 set_name '"WafraOne"' >/dev/null
as w1 create_match '"wafra"' '"royale"' 0 0 >/dev/null
MID=$(val "SELECT id FROM game_match WHERE map_id = 'wafra'")
check "Wafra capacity" "$(val "SELECT max_players FROM game_match WHERE id = $MID")" 32
check "seven-minute storm" "$(val "SELECT time_limit_s FROM game_match WHERE id = $MID")" 420
check "roaming loot" "$(count_rows "SELECT id FROM pickup_pad WHERE match_id = $MID AND ready = true")" 119
for i in $(seq 2 32); do as "w$i" join_match "$MID" >/dev/null; done
expect_err "33rd blocked" "match is full" w33 join_match "$MID"
for i in $(seq 1 32); do as "w$i" set_ready "$MID" true >/dev/null; done
check "32 unique FFA starts" "$(sql "SELECT spawn_id FROM match_player WHERE match_id = $MID" | sort -u | grep -c 'ffa_')" 32
wait_for_phase "$MID" live 8
WAFRA_START=$SECONDS
A=$(val "SELECT id FROM match_player WHERE match_id = $MID AND name = 'WafraOne'")
read -r X Y Z <<<"$(sql "SELECT x, y, z FROM car_state WHERE mp_id = $A" | tr '|' ' ')"
sleep 13
expect_err "Wafra truce outlasts the sprint" "opening truce" w1 fire_weapon "$MID" 1 '"mg"' "$X" "$Y" "$Z" 0 0 -1 '{"none":[]}'
sleep 7.3
as w1 fire_weapon "$MID" 1 '"mg"' "$X" "$Y" "$Z" 0 0 -1 '{"none":[]}' >/dev/null
check "all 32 left to hunt" "$(count_rows "SELECT id FROM match_player WHERE match_id = $MID AND alive = true")" 32


# Optional real-time storm control. This measures a parked field from Live
# until Results, with no driving, damage claims, pickups or time scaling.
if [ "${WAFRA_SOAK:-0}" = 1 ]; then
  say "observing default Wafra storm until Results"
  count=32
  while (( SECONDS - WAFRA_START < 435 )); do
    state=$(val "SELECT state FROM game_match WHERE id = $MID")
    alive=$(count_rows "SELECT id FROM match_player WHERE match_id = $MID AND alive = true")
    if [ "$alive" != "$count" ] || [ "$state" = "(results = ())" ]; then
      ok "Live +$((SECONDS - WAFRA_START))s, $alive alive, $state"
      count=$alive
    fi
    if [ "$state" = "(results = ())" ]; then break; fi
    sleep 2
  done
  check "storm ended the round" "$state" "(results = ())"
  check "all 32 placements" "$(sql "SELECT score FROM match_player WHERE match_id = $MID" | sort -n | xargs)" "$(seq -32 -1 | xargs)"
fi

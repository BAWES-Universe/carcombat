# Sourced by server/smoke_test.sh --launch, disposable loopback only.
count() { sql "$1" | wc -l | tr -d ' '; }
host() { as "$1" create_match '"junkyard"' '"deathmatch"' 10 120 >/dev/null; }
new_allies() { as "$1" create_rival_match '"wafra"' '"royale"' 32 1 false >/dev/null; }

if [[ -n ${PREVIOUS_WASM:-} ]]; then
  say "existing pre-publish lobby becomes searchable on the first sweep"
  for _ in {1..20}; do
    if [[ $(count 'SELECT * FROM open_room') == 1 ]]; then break;fi
    sleep 0.4
  done
  check "migrated lobby" "$(val 'SELECT playlist FROM open_room')" deathmatch
  as owner leave_match >/dev/null
fi
say "database owner controls total and bot-backed rooms independently"
# A user must not be able to disable admission control.
insert='INSERT INTO fleet_limits (slot,max_rooms,max_ai_rooms) VALUES (1,1,0)'
if spacetime --config-path "$WORK/alice.toml" sql "$DB" "$insert" -s smoke >/dev/null 2>&1; then
  bad "player changed fleet policy"
else
  ok "player cannot insert fleet policy"
fi
sql "$insert" >/dev/null
expect_err "AI ceiling" "rival capacity reached" alice create_rival_match '"wafra"' '"royale"' 32 1 false
check "no partial Wafra" "$(count 'SELECT id FROM pickup_pad')" 0
host alice
MID=$(val 'SELECT match_id FROM open_room')
check "one listing" "$(count 'SELECT game_match.* FROM game_match JOIN open_room ON game_match.id = open_room.match_id')" 1
expect_err "lobby counts" "room capacity reached" bob create_match '"junkyard"' '"deathmatch"' 10 120
mkid third
as alice set_name '"Alice"' >/dev/null
as bob set_name '"Bob"' >/dev/null
as third set_name '"Third"' >/dev/null
as bob join_match "$MID" >/dev/null
as third join_match "$MID" >/dev/null
for name in alice bob third; do as "$name" set_ready "$MID" true >/dev/null; done
check "retired on countdown" "$(count 'SELECT match_id FROM open_room')" 0
sleep 3.5
check "prior joins work despite full service" "$(val "SELECT state FROM game_match WHERE id=$MID")" '(live = ())'
mkid fourth
expect_err "live counts" "room capacity reached" fourth create_match '"junkyard"' '"deathmatch"' 10 120

say "one impact per car and a shared MG budget across targets"
# Stage the three cars via real movement submissions. No server clock changes.
start=$SECONDS
stage() {
  local who=$1 id=$2 dest=$3 seq=0
  local from
  from=$(sql "SELECT x,y,z FROM car_state WHERE mp_id=$id")
  while read -r x y z; do
    seq=$((seq+1))
    as "$who" update_car_state "$MID" "$x" "$y" "$z" 0 0 0 1 0 0 0 "$seq" >/dev/null
    sleep 0.085
  done < <(python3 - "$from" "$dest" <<'PY'
import math,sys
a=list(map(float,sys.argv[1].split("|")))
b=list(map(float,sys.argv[2].split("|")))
steps=max(1, math.ceil(math.dist(a,b)/5))
for i in range(1,steps+1):
    print(*(round(p+(q-p)*i/steps,4) for p,q in zip(a,b)))
PY
)
}
driver() { val "SELECT id FROM match_player WHERE match_id=$MID AND name='$1'"; }
A=$(driver Alice)
B=$(driver Bob)
C=$(driver Third)
stage alice "$A" '0|1|0'
stage bob "$B" '0|1|-12'
stage third "$C" '2|1|-14'
if (( SECONDS < start+13 ));then sleep "$((start+13-SECONDS))";fi
as alice fire_weapon "$MID" 1 '"rocket"' 0 1 0 0 0 -1 '{"none":[]}' >/dev/null
as alice report_hit "$MID" 1 "$B" 46 >/dev/null
expect_err "one contact only" "NothingLeft" alice report_hit "$MID" 1 "$B" 1
expect_err "one direct bonus" "direct impact already spent" alice report_hit "$MID" 1 "$C" 46
as alice report_hit "$MID" 1 "$C" 10 >/dev/null
check "splash still damages nearby cars" "$(val "SELECT health FROM match_player WHERE id=$C")" 90
as alice fire_weapon "$MID" 2 '"mg"' 0 1 0 0 0 -1 '{"none":[]}' >/dev/null
expect_err "tiny hit spam" "invalid burst damage" alice report_hit "$MID" 2 "$B" 0.01
as alice report_hit "$MID" 2 "$B" 15 >/dev/null
as alice report_hit "$MID" 2 "$C" 15 >/dev/null
expect_err "spent burst" "NothingLeft" alice report_hit "$MID" 2 "$B" 1.5
check "17 across both cars" "$(val "SELECT health FROM match_player WHERE id=$C")" 88
check "two fresh events" "$(count 'SELECT id FROM fire_event')" 2
sleep 16
check "expired events swept" "$(count 'SELECT id FROM fire_event')" 0
check "expired ledger swept" "$(count 'SELECT id FROM hit_ledger')" 0
check "live room unaffected" "$(val "SELECT state FROM game_match WHERE id=$MID")" '(live = ())'
for name in alice bob third;do as "$name" leave_match >/dev/null;done
sql 'DELETE FROM fleet_limits WHERE slot=1' >/dev/null
new_allies fourth
NEW=$(val 'SELECT match_id FROM open_room')
check "closed rooms release capacity" "$(count "SELECT id FROM match_player WHERE match_id=$NEW AND ready=true")" 31
as fourth leave_match >/dev/null
check "empty directory" "$(count 'SELECT match_id FROM open_room')" 0

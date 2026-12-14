#!/usr/bin/env bash
# End-to-end smoke test for the carcombat SpacetimeDB module, driven only through the `spacetime`
# CLI against a throwaway local standalone server.
#
#   server/smoke_test.sh               # starts its own in-memory server on 127.0.0.1:3077
#   server/smoke_test.sh --rivals      # room lifecycle, server authority and co-op on :3107
#   server/smoke_test.sh --public      # drop-in, admission and cleanup suite on :3087
#   LOBBY_SOAK=1 server/smoke_test.sh --public  # include 3-minute disconnected lobby expiry
#   server/smoke_test.sh --launch      # operator caps, public directory and combat limits on :3117
#   server/smoke_test.sh --royale      # separate 16- and 32-driver Dust Crown suite on :3097
#   PREVIOUS_WASM=/absolute/path/old.wasm server/smoke_test.sh  # preserve a profile across publish
#   STDB_URL=http://127.0.0.1:3000 server/smoke_test.sh   # use a server that is already running
#
# Two fake players (alice, bob) each get their own identity (own CLI config). Covers: join, ready,
# countdown -> live, position updates + teleport rejection, a pickup race (one winner), the pad
# respawning, a kill with score / kill feed / salvage, a respawn, a salvage upgrade, the match
# ending at the kill target with XP granted, and the results -> finished close.
set -euo pipefail
cd "$(dirname "$0")/carcombat"
export PATH="$HOME/.cargo/bin:$HOME/.local/bin:$PATH"

PORT=3077
if [ "${1:-}" = --launch ]; then
  PORT=3117
  if [ -n "${STDB_URL:-}" ]; then echo "The launch suite needs its own local server." >&2; exit 2; fi
fi
if [ "${1:-}" = --rivals ]; then
  PORT=3107
  if [ -n "${STDB_URL:-}" ]; then
    echo "The rivals suite needs its own local server. Unset STDB_URL." >&2
    exit 2
  fi
fi
if [ "${1:-}" = --public ]; then PORT=3087; fi
if [ "${1:-}" = --royale ]; then PORT=3097; fi
URL="${STDB_URL:-http://127.0.0.1:$PORT}"
DB="carcombat-smoke-$$"
WORK="$(mktemp -d)"
FAILS=0
SERVER_PID=""
cleanup() {
  # `spacetime start` runs spacetimedb-standalone as a child: stop both.
  if [ -n "$SERVER_PID" ]; then pkill -P "$SERVER_PID" 2>/dev/null || true; kill "$SERVER_PID" 2>/dev/null || true; fi
  rm -rf "$WORK"
}
trap cleanup EXIT

say()  { printf '\n== %s\n' "$*"; }
ok()   { printf '  ok   %s\n' "$*"; }
bad()  { printf '  FAIL %s\n' "$*"; FAILS=$((FAILS + 1)); }
check() { # check "<label>" "<actual>" "<expected>"
  if [ "$2" = "$3" ]; then ok "$1 = $2"; else bad "$1: got '$2', expected '$3'"; fi
}

if [ -z "${STDB_URL:-}" ]; then
  if curl -sf -o /dev/null "$URL/v1/ping"; then echo "port $PORT is busy: stop that server or set STDB_URL" >&2; exit 2; fi
  say "starting local in-memory SpacetimeDB on :$PORT"
  # Standalone locks its data directory even in memory. Isolate both ports
  # from one another and from an already running local game.
  spacetime start --in-memory --data-dir "$WORK/server-data" --listen-addr "127.0.0.1:$PORT" --non-interactive >"$WORK/server.log" 2>&1 &
  SERVER_PID=$!
  for _ in $(seq 1 50); do curl -sf -o /dev/null "$URL/v1/ping" && break; sleep 0.2; done
  if ! curl -sf -o /dev/null "$URL/v1/ping"; then
    echo "Local smoke server on port $PORT failed to start." >&2
    exit 2
  fi
fi

# One CLI config per identity. Tokens come from the local server's identity endpoint.
mkid() {
  local cfg="$WORK/$1.toml" tok
  tok=$(curl -sf -X POST "$URL/v1/identity" | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])')
  spacetime --config-path "$cfg" server add smoke --url "$URL" --default >/dev/null
  # Do not echo the login command, token or login response, even on failure.
  if ! spacetime --config-path "$cfg" login --token "$tok" >/dev/null 2>&1; then
    echo "CLI could not sign in the isolated $1 identity on the local server." >&2
    exit 2
  fi
}
as()  { local who=$1 out rc=0; shift; out=$(spacetime --config-path "$WORK/$who.toml" call -s smoke -- "$DB" "$@" 2>&1) || rc=$?; echo "$out"; [ $rc -eq 0 ] || echo "  [$who $1 failed: $(echo "$out" | grep -v WARNING | tr '\n' ' ')]" >&2; return $rc; }
# expect_err "<label>" "<error text>" <who> <reducer> args...: the call must fail with that message
expect_err() {
  local label=$1 want=$2 out; shift 2
  if out=$(as "$@" 2>/dev/null); then bad "$label: call succeeded"; return; fi
  if grep -q "$want" <<<"$out"; then ok "$label ($want)"; else bad "$label: wrong error: $(grep -o 'Response text: [^C]*' <<<"$out")"; fi
}
sql() { spacetime --config-path "$WORK/owner.toml" sql "$DB" "$1" -s smoke 2>/dev/null | sed -n '3,$p' | sed 's/ *| */|/g; s/^ *//; s/ *$//'; }
# first row, column N (1-based) of a query
val() { sql "$1" | head -n 1 | cut -d'|' -f"${2:-1}" | tr -d '"'; }
opt() { sed -E 's/^\(some = (.*)\)$/\1/; s/^\(none = \(\)\)$/none/'; }

say "build + publish"
mkid owner; mkid alice; mkid bob
BUILD_ARGS=()
# CI already compiled the locked release. Exercise precisely that binary
# in every local suite. A standalone invocation still builds from source.
MODULE_WASM=${SMOKE_WASM:-}
if [ "${1:-}" = --rivals ]; then MODULE_WASM=${RIVALS_WASM:-$MODULE_WASM}; fi
if [ -n "$MODULE_WASM" ]; then
  test -s "$MODULE_WASM" || { echo "Missing smoke-test WASM" >&2; exit 2; }
  BUILD_ARGS=(--bin-path "$MODULE_WASM" --no-config)
else
  spacetime build
fi
if [ -n "${PREVIOUS_WASM:-}" ]; then
  spacetime --config-path "$WORK/owner.toml" publish "$DB" -s smoke --bin-path "$PREVIOUS_WASM" --no-config --delete-data=never --yes=migrate >/dev/null
  as owner set_name '"BeforeUpdate"' >/dev/null
  if [ "${1:-}" = --launch ]; then
    as owner create_match '"junkyard"' '"deathmatch"' 10 120 >/dev/null
  fi
fi
spacetime --config-path "$WORK/owner.toml" publish "$DB" -s smoke "${BUILD_ARGS[@]}" --delete-data=never --yes=migrate >/dev/null
ok "published $DB to $URL"
if [ -n "${PREVIOUS_WASM:-}" ]; then
  check "player profile survives upgrade" "$(val "SELECT name FROM player WHERE name = 'BeforeUpdate'")" BeforeUpdate
fi

if [ "${1:-}" = --royale ]; then
  # Reuse the private server, isolated CLI identities and cleanup trap above.
  source ../tools/royale_smoke.sh
  echo "ROYALE_SMOKE_DONE fails=$FAILS"
  exit "$FAILS"
fi

if [ "${1:-}" = --rivals ]; then
  source ../rivals_test.sh
  echo "RIVALS_SMOKE_DONE fails=$FAILS"
  exit "$FAILS"
fi

if [ "${1:-}" = --public ]; then
  source ../tools/public_smoke.sh
  echo "PUBLIC_SMOKE_DONE fails=$FAILS"
  exit "$FAILS"
fi

if [ "${1:-}" = --launch ]; then
  source ../tools/launch_smoke.sh
  echo "LAUNCH_SMOKE_DONE fails=$FAILS"
  exit "$FAILS"
fi

say "players and lobby"
as alice set_name '"Alice"' >/dev/null
as bob set_name '"Bob"' >/dev/null
as alice create_match '"junkyard"' '"deathmatch"' 2 120 >/dev/null
MID=$(val "SELECT id FROM game_match")
check "match state" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(lobby = ())"
as bob join_match "$MID" >/dev/null
check "players seated" "$(sql "SELECT id FROM match_player WHERE match_id = $MID" | wc -l | tr -d ' ')" "2"
check "pads created" "$(sql "SELECT id FROM pickup_pad WHERE match_id = $MID" | wc -l | tr -d ' ')" "13"
as alice choose_car "$MID" '"armor"' >/dev/null
expect_err "unknown car rejected" "unknown car" alice choose_car "$MID" '"tank9000"'
as alice set_ready "$MID" true >/dev/null
A=$(val "SELECT id FROM match_player WHERE match_id = $MID AND name = 'Alice'")
as alice choose_car "$MID" '"police"' >/dev/null
check "switching drivers clears ready" "$(val "SELECT ready FROM match_player WHERE id = $A")" false
as alice set_ready "$MID" true >/dev/null
as alice choose_car "$MID" '"police_night"' >/dev/null
check "switching finish clears ready" "$(val "SELECT ready FROM match_player WHERE id = $A")" false
expect_err "noncanonical finish rejected" "unknown car" alice choose_car "$MID" '"armor_night"'
check "exact choice retained" "$(val "SELECT car_variant FROM match_player WHERE id = $A")" police_night
as alice set_ready "$MID" true >/dev/null
check "one ready -> still lobby" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(lobby = ())"
as bob set_ready "$MID" true >/dev/null
check "all ready -> countdown" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(countdown = ())"
expect_err "cannot swap on the grid" "chosen in the lobby" alice choose_car "$MID" '"toxic_pearl"'
check "night finish keeps armor class" "$(val "SELECT health FROM match_player WHERE id = $A")" 125
check "night finish keeps Whiteout" "$(val "SELECT variant FROM signature_state WHERE mp_id = $A")" police
B=$(val "SELECT id FROM match_player WHERE match_id = $MID AND name = 'Bob'")
check "both spawned alive" "$(sql "SELECT alive FROM match_player WHERE match_id = $MID AND alive = true" | wc -l | tr -d ' ')" "2"
expect_err "no firing during countdown" "not live" alice fire_weapon "$MID" 1 '"mg"' 0 0 0 0 0 -1 '{"none":[]}'
as alice update_car_state "$MID" 0 0 0 0 0 0 1 0 0 0 1 >/dev/null
check "countdown grid stays parked" "$(val "SELECT client_tick FROM car_state WHERE mp_id = $A")" 0
sleep 3.4
check "countdown -> live" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(live = ())"

say "opening rollout locks combat and loot, including claims sent by old clients"
ARMED_AT=$((SECONDS + 13))
expect_err "firing locked" "opening truce" alice fire_weapon "$MID" 1 '"mg"' 0 0 0 0 0 -1 '{"none":[]}'
expect_err "hits locked" "opening truce" alice report_hit "$MID" 1 "$B" 100
expect_err "rams locked" "opening truce" alice report_ram "$MID" "$B" 88
expect_err "signature locked" "opening truce" alice activate_signature "$MID" 1
expect_err "pad locked" "opening truce" alice claim_pickup "$MID" '"heat_1"'
expect_err "salvage locked" "opening truce" alice collect_salvage "$MID" 1
expect_err "environment locked" "opening truce" alice hit_object "$MID" '"test"' 1

# ---- movement -------------------------------------------------------------------------------
TICK_A=0; TICK_B=0
pos() { val "SELECT x, y, z FROM car_state WHERE mp_id = $1" 1; }
getpos() { sql "SELECT x, y, z FROM car_state WHERE mp_id = $1" | head -n 1 | tr '|' ' '; }
send() { # send <who> <mp> <x> <y> <z> [vz]
  local who=$1 t
  if [ "$who" = alice ]; then TICK_A=$((TICK_A + 1)); t=$TICK_A; else TICK_B=$((TICK_B + 1)); t=$TICK_B; fi
  as "$who" update_car_state "$MID" "$3" "$4" "$5" 0 0 0 1 0 0 "${6:-0}" "$t" >/dev/null
}
drive() { # drive <who> <mp> <x> <y> <z>: 5 m steps at ~15 Hz, like a real client
  local who=$1 mp=$2 tx=$3 ty=$4 tz=$5 step
  while :; do
    step=$(getpos "$mp" | python3 -c "
import sys,math
x,y,z=map(float,sys.stdin.read().split()); tx,ty,tz=$tx,$ty,$tz
d=math.dist((x,y,z),(tx,ty,tz))
if d<0.5: print('done')
else:
  t=min(1.0,5.0/d); print(f'{x+(tx-x)*t:.3f} {y+(ty-y)*t:.3f} {z+(tz-z)*t:.3f}')")
    [ "$step" = done ] && break
    # shellcheck disable=SC2086
    send "$who" "$mp" $step
    sleep 0.07
  done
}
near() { getpos "$1" | python3 -c "import sys,math; p=list(map(float,sys.stdin.read().split())); print('yes' if math.dist(p,[$2,$3,$4])<1.0 else 'no')"; }

say "movement"
drive alice "$A" 0 0.8 30
drive bob "$B" 3 0.8 37
check "alice reached the heat pad area" "$(near "$A" 0 0.8 30)" "yes"
check "bob reached the heat pad area" "$(near "$B" 3 0.8 37)" "yes"
CS=$(val "SELECT correction_seq FROM car_state WHERE mp_id = $A")
send alice "$A" 0 0.8 -500
check "teleport rejected (car stays put)" "$(near "$A" 0 0.8 30)" "yes"
check "teleport bumps correction_seq" "$(val "SELECT correction_seq FROM car_state WHERE mp_id = $A")" "$((CS + 1))"

if (( SECONDS < ARMED_AT )); then sleep "$((ARMED_AT - SECONDS))"; fi
say "balanced car into armor, both travelling at 44 m/s"
sleep 0.08
send alice "$A" 0 0.8 30 44
send bob "$B" 0 0.8 34 -44
as bob report_ram "$MID" "$A" 88 >/dev/null
as bob report_ram "$MID" "$A" 88 >/dev/null
check "single mass-adjusted contact during cooldown" "$(LC_ALL=C printf '%.2f' "$(val "SELECT health FROM match_player WHERE id = $A")")" 103.37

say "pickup race on heat_1"
expect_err "claim from 37 m away rejected" "too far" bob claim_pickup "$MID" '"power_1"'
drive alice "$A" 0 0.8 33.5
drive bob "$B" 1 0.8 34.5
( if as alice claim_pickup "$MID" '"heat_1"' >"$WORK/race_a" 2>&1; then echo 0; else echo 1; fi >"$WORK/race_a.rc" ) & RA=$!
( if as bob   claim_pickup "$MID" '"heat_1"' >"$WORK/race_b" 2>&1; then echo 0; else echo 1; fi >"$WORK/race_b.rc" ) & RB=$!
wait "$RA" "$RB"
WINS=$(( ( $(cat "$WORK/race_a.rc") == 0 ) + ( $(cat "$WORK/race_b.rc") == 0 ) ))
check "exactly one claim won" "$WINS" "1"
check "pad taken" "$(val "SELECT ready FROM pickup_pad WHERE match_id = $MID AND pad_id = 'heat_1'")" "false"
WINNER=$(val "SELECT last_taken_by FROM pickup_pad WHERE match_id = $MID AND pad_id = 'heat_1'" | opt)
if [ "$WINNER" = "$A" ] || [ "$WINNER" = "$B" ]; then ok "winner recorded: mp $WINNER"; else bad "winner '$WINNER'"; fi
grep -q "pad not ready" "$WORK/race_a" "$WORK/race_b" && ok "loser told 'pad not ready'" || bad "loser error text"

HEAT_READY=$((SECONDS + 11))
say "alice takes the power missile on the Crown"
drive alice "$A" 0 3.4 2
as alice claim_pickup "$MID" '"power_1"' >/dev/null
check "alice power ammo" "$(val "SELECT ammo_power FROM match_player WHERE id = $A")" "1"
expect_err "partial charge cannot activate" "signature not ready" alice activate_signature "$MID" 1
check "Power charge survives failed activation" "$(val "SELECT charge FROM signature_state WHERE mp_id = $A")" 25
drive bob "$B" -60.6 0.8 42.4
as bob claim_pickup "$MID" '"repair_1"' >/dev/null
check "full-health driver leaves repair armed" "$(val "SELECT ready FROM pickup_pad WHERE match_id = $MID AND pad_id = 'repair_1'")" true
drive bob "$B" 0 0.8 30

say "pad respawn (heat_1 re-arms after 10 s)"
if (( SECONDS < HEAT_READY )); then sleep "$((HEAT_READY - SECONDS))"; fi
check "heat_1 ready again" "$(val "SELECT ready FROM pickup_pad WHERE match_id = $MID AND pad_id = 'heat_1'")" "true"

# ---- combat ---------------------------------------------------------------------------------
aim() { # aim <from mp> <to mp> -> "ox oy oz dx dy dz"
  python3 - "$(getpos "$1")" "$(getpos "$2")" <<'PY'
import sys
a=list(map(float,sys.argv[1].split())); b=list(map(float,sys.argv[2].split()))
o=[a[0],a[1]+0.9,a[2]]; d=[b[i]-o[i] for i in range(3)]
n=sum(v*v for v in d)**0.5; d=[v/n for v in d]
o=[o[i]+d[i]*2.4 for i in range(3)]
print(" ".join(f"{v:.3f}" for v in o+d))
PY
}
fire() { # fire <who> <shot> <weapon> <from mp> <to mp>
  # shellcheck disable=SC2046
  as "$1" fire_weapon "$MID" "$2" "\"$3\"" $(aim "$4" "$5") '{"none":[]}'
}

say "combat: alice kills bob"
# Keep consecutive fire calls adjacent. A CLI round-trip checking ammo can consume the cooldown.
fire alice 1 power "$A" "$B" >/dev/null
expect_err "rapid re-fire rejected" "cooling down" alice fire_weapon "$MID" 2 '"power"' 0 4 0 0 0 1 '{"none":[]}'
check "power ammo spent" "$(val "SELECT ammo_power FROM match_player WHERE id = $A")" "0"
sleep 1.0
# shellcheck disable=SC2046
expect_err "empty weapon rejected" "no power ammo" alice fire_weapon "$MID" 2 '"power"' $(aim "$A" "$B") '{"none":[]}'
expect_err "hit with someone else's shot rejected" "unknown shot" bob report_hit "$MID" 1 "$A" 50.0
as alice report_hit "$MID" 1 "$B" 500.0 >/dev/null
check "bob health after power missile (capped at 72)" "$(val "SELECT health FROM match_player WHERE id = $B")" "28"
check "validated damage fills one charge" "$(val "SELECT charge FROM signature_state WHERE mp_id = $A")" 65
expect_err "per-shot damage cap enforced" "NothingLeft" alice report_hit "$MID" 1 "$B" 10.0
fire alice 3 rocket "$A" "$B" >/dev/null
as alice report_hit "$MID" 3 "$B" 48.0 >/dev/null
check "bob destroyed" "$(val "SELECT alive FROM match_player WHERE id = $B")" "false"
SEQ=$(val "SELECT spawn_seq FROM car_state WHERE mp_id = $B")
check "alice kills" "$(val "SELECT kills FROM match_player WHERE id = $A")" "1"
check "alice score" "$(val "SELECT score FROM match_player WHERE id = $A")" "1"
check "bob deaths" "$(val "SELECT deaths FROM match_player WHERE id = $B")" "1"
check "kill feed row" "$(val "SELECT weapon FROM kill_event WHERE match_id = $MID AND victim_mp = $B")" "rocket"
check "still live below kill target" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(live = ())"
SALV=$(val "SELECT id FROM salvage_drop WHERE match_id = $MID")
[ -n "$SALV" ] && ok "wreck dropped salvage #$SALV" || bad "no salvage drop"

say "salvage + upgrade"
SPOS=$(sql "SELECT x, y, z FROM salvage_drop WHERE id = $SALV" | head -n 1 | tr '|' ' ')
# shellcheck disable=SC2086
drive alice "$A" $SPOS
as alice collect_salvage "$MID" "$SALV" >/dev/null
check "alice salvage" "$(val "SELECT salvage FROM match_player WHERE id = $A")" "2"
as alice buy_upgrade "$MID" '"armor"' >/dev/null
check "armor level 1" "$(val "SELECT armor FROM car_upgrade WHERE mp_id = $A")" "1"
check "salvage spent" "$(val "SELECT salvage FROM match_player WHERE id = $A")" "0"

say "respawn"
sleep 2.3
check "bob respawned" "$(val "SELECT alive FROM match_player WHERE id = $B")" "true"
check "bob health reset" "$(val "SELECT health FROM match_player WHERE id = $B")" "100"
check "wreck clears ram charge" "$(val "SELECT charge FROM signature_state WHERE mp_id = $B")" 0
check "respawn teleport (spawn_seq)" "$(val "SELECT spawn_seq FROM car_state WHERE mp_id = $B")" "$((SEQ + 1))"

say "second kill ends the match (kill target 2)"
sleep 4.1   # Includes fallback protection when every start is exposed.
fire alice 4 rocket "$A" "$B" >/dev/null; as alice report_hit "$MID" 4 "$B" 48.0 >/dev/null
fire alice 5 mg "$A" "$B" >/dev/null;     as alice report_hit "$MID" 5 "$B" 39.0 >/dev/null
check "old 39 point MG burst is capped at 17" "$(val "SELECT health FROM match_player WHERE id = $B")" "35"
sleep 0.65
fire alice 6 rocket "$A" "$B" >/dev/null; as alice report_hit "$MID" 6 "$B" 48.0 >/dev/null
check "alice kills" "$(val "SELECT kills FROM match_player WHERE id = $A")" "2"
check "match -> results" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(results = ())"
check "winner" "$(val "SELECT winner_mp FROM game_match WHERE id = $MID" | opt)" "$A"
check "alice XP (100 + 2 kills + win)" "$(val "SELECT xp FROM player WHERE name = 'Alice'")" "600"
check "bob XP (participation)" "$(val "SELECT xp FROM player WHERE name = 'Bob'")" "100"
expect_err "no firing in results" "not live" alice fire_weapon "$MID" 7 '"mg"' 0 0 0 0 0 -1 '{"none":[]}'

say "results -> finished"
sleep 8.3
check "match finished" "$(val "SELECT state FROM game_match WHERE id = $MID")" "(finished = ())"
check "players freed" "$(val "SELECT current_match FROM player WHERE name = 'Alice'" | opt)" "none"
check "transient rows cleaned" "$(sql "SELECT mp_id FROM car_state WHERE match_id = $MID" | wc -l | tr -d ' ')" "0"
check "signature rows cleaned" "$(sql "SELECT mp_id FROM signature_state WHERE match_id = $MID" | wc -l | tr -d ' ')" "0"
check "scoreboard kept" "$(sql "SELECT id FROM match_player WHERE match_id = $MID" | wc -l | tr -d ' ')" "2"

echo
if [ "$FAILS" -eq 0 ]; then echo "SMOKE_DONE fails=0"; else echo "SMOKE_DONE fails=$FAILS"; exit 1; fi

extends RefCounted
class_name MatchState

## The match state machine every mode runs on (multiplayer plan step 2). Same phases as the
## server's game_match.state: Lobby -> Countdown -> Live -> Results (-> Countdown for a rematch).
## Values are ints so HUD code can compare them (see AGENTS.md: never `match` floats).

signal changed(from: int, to: int)

const LOBBY := 0
const COUNTDOWN := 1
const LIVE := 2
const RESULTS := 3

const NAMES := ["Lobby", "Countdown", "Live", "Results"]

## Allowed moves. Countdown/Live -> Countdown is a restart (R key); Results -> Countdown a rematch;
## anything -> Lobby is "back to the menu". A countdown of 0 goes Lobby -> Live directly.
const EDGES := {
	LOBBY: [COUNTDOWN, LIVE],
	COUNTDOWN: [LIVE, COUNTDOWN, LOBBY],
	LIVE: [RESULTS, COUNTDOWN, LIVE, LOBBY],
	RESULTS: [COUNTDOWN, LIVE, LOBBY],
}

var state := LOBBY
## Seconds spent in the current state (advanced by tick()).
var time_in_state := 0.0
var history: Array[int] = [LOBBY]


func can_go(to: int) -> bool:
	return EDGES.get(state, []).has(to)


## Move to `to`. Returns false (and stays put) for a transition the machine does not allow.
func go(to: int) -> bool:
	if not can_go(to):
		push_warning("MatchState: illegal %s -> %s" % [name_of(state), name_of(to)])
		return false
	var from := state
	state = to
	time_in_state = 0.0
	history.append(to)
	changed.emit(from, to)
	return true


func tick(delta: float) -> void:
	time_in_state += delta


static func name_of(s: int) -> String:
	return NAMES[s] if s >= 0 and s < NAMES.size() else "?"

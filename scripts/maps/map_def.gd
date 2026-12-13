extends Resource
class_name MapDef

## One arena, described as data (#33). A map is a script that `extends MapDef`: it fills the data
## below in `_init()` and builds its geometry in `build()`. Everything gameplay needs (spawns,
## pickup pads, bot hints, zones, bounds, environment) is read from here, never hardcoded in the
## game mode, the bots or the pickup field.
##
## Network-ready (SpacetimeDB later): the map, every spawn, pad, waypoint and zone has a stable
## string id; geometry is built from an explicit `seed`, so two machines building the same id get
## the same arena and a server can own pad state by pad id.
##
## Mode-agnostic: `modes` lists the mode ids the map supports; optional `zones` carry the data a
## mode needs (hill, flags, battle-royale ring, soccer goals + ball spawn). Modes read zones by
## name or type; a map without a zone simply does not support that mode.

## Zone types a mode can look up with zones_of_type().
const ZONE_HILL := "hill"            ## king of the hill: pos + radius
const ZONE_FLAG := "flag"            ## capture the flag: pos + team
const ZONE_RING := "ring"            ## battle royale: pos (centre) + radius (start radius)
const ZONE_GOAL := "goal"            ## car soccer: pos + size (box) + team
const ZONE_BALL := "ball_spawn"      ## car soccer: pos
## Spawn groups. "ffa" spawns are used by free-for-all modes; team modes use team_a / team_b.
const GROUP_FFA := "ffa"
const GROUP_TEAM_A := "team_a"
const GROUP_TEAM_B := "team_b"

@export var id := ""                         ## stable id: CLI --map=<id>, registry key, net id
@export var display_name := ""
@export var description := ""
@export var thumbnail := ""                  ## res:// path to a 16:9 image for a map-select screen
@export var seed := 1                        ## all build-time randomness comes from this
@export var bounds_radius := 98.0            ## circular containment wall (ArenaBounds)
@export var kill_floor_y := -5.0             ## below this a car is put back inside (clamp_body)
@export var modes: PackedStringArray = PackedStringArray(["deathmatch"])
@export var world_node_name := "World"       ## name of the built world node under main

## [{id, pos: Vector3, group: String}]  (ffa spawns face the centre on respawn)
var spawns: Array = []
## Where the player car sits before the first round: {pos: Vector3, yaw: float (radians)}
var player_start := {"pos": Vector3(0.0, 1.2, 0.0), "yaw": 0.0}
## [{id, kind, pos: Vector3}]  kind is a PickupField.KINDS key
var pads: Array = []
## Bot wander/navigation hints: [{id, pos: Vector3}]. Empty = wander in a ring (wander_ring).
var waypoints: Array = []
var wander_ring := Vector2(10.0, 45.0)       ## min/max radius when there are no waypoints
## High ground bots climb to on purpose (roofs, decks): [{id, pos: Vector3}]. route() must be able to
## reach every perch from street level. Bots go up to ambush, snipe and camp, then drop back in.
var perches: Array = []
## name -> {type, pos: Vector3, radius?: float, size?: Vector3, team?: String}
var zones := {}
## Environment / lighting overrides read by main.gd (keys: see main._build_environment).
var env := {}


## Build geometry + colliders under `parent`. Deterministic: use `seed` for any randomness.
func build(_parent: Node3D) -> void:
	pass


## Bot navigation hint: the point to steer at this tick to reach `goal` from `pos` (e.g. go to a
## ramp foot first, or around a rock). Default: straight at the goal.
func route(_pos: Vector3, goal: Vector3) -> Vector3:
	return goal


## Initial (pre-round) position for bot i. Rounds re-place everyone on spawns anyway.
func bot_start(i: int) -> Transform3D:
	var ffa := spawns_in(GROUP_FFA)
	var p: Vector3 = ffa[(i + 1) % ffa.size()].pos
	var to_c := -Vector3(p.x, 0.0, p.z).normalized()
	return Transform3D(Basis(Vector3.UP, atan2(-to_c.x, -to_c.z)), p)


func supports(mode_id: String) -> bool:
	return ("royale" if mode_id == "duos" else mode_id) in modes


func spawns_in(group: String = GROUP_FFA) -> Array:
	return spawns.filter(func(s): return s.get("group", GROUP_FFA) == group)


func spawn_points(group: String = GROUP_FFA) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for s in spawns_in(group):
		out.append(s.pos)
	return out


func zone(zone_name: String) -> Dictionary:
	return zones.get(zone_name, {})


func zones_of_type(type: String) -> Array:
	var out: Array = []
	for k in zones:
		if zones[k].get("type", "") == type:
			var z: Dictionary = zones[k].duplicate()
			z["id"] = k
			out.append(z)
	return out


func pad(pad_id: String) -> Dictionary:
	for p in pads:
		if p.id == pad_id:
			return p
	return {}


## Data sanity, no scene needed. Returns a list of problems (empty = valid).
func validate(pickup_kinds: Array = []) -> PackedStringArray:
	var errs := PackedStringArray()
	if id.is_empty() or id != id.to_lower() or " " in id:
		errs.append("id must be a non-empty lowercase string without spaces: '%s'" % id)
	if display_name.is_empty():
		errs.append("display_name is empty")
	if modes.is_empty():
		errs.append("modes is empty")
	var seen := {}
	for list_name in ["spawns", "pads", "waypoints", "perches"]:
		for e in get(list_name):
			var eid: String = e.get("id", "")
			if eid.is_empty():
				errs.append("%s entry without id" % list_name)
			elif seen.has(eid):
				errs.append("duplicate id '%s'" % eid)
			seen[eid] = true
			var p: Vector3 = e.get("pos", Vector3.INF)
			if Vector2(p.x, p.z).length() > bounds_radius - 3.0:
				errs.append("%s '%s' outside bounds (r=%.1f)" % [list_name, eid, Vector2(p.x, p.z).length()])
	if spawns_in(GROUP_FFA).size() < 6:
		errs.append("needs at least 6 ffa spawns (has %d)" % spawns_in(GROUP_FFA).size())
	for p in pads:
		if not pickup_kinds.is_empty() and not (p.get("kind", "") in pickup_kinds):
			errs.append("pad '%s' has unknown kind '%s'" % [p.id, p.get("kind", "")])
	for k in zones:
		var z: Dictionary = zones[k]
		if not z.has("type") or not z.has("pos"):
			errs.append("zone '%s' needs type and pos" % k)
	return errs

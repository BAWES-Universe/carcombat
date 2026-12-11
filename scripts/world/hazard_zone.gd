extends Node3D
class_name HazardZone

## An interactive arena hazard (V8 Hoover Dam switch / TM 2012 pressure plate style): idle ->
## warning (telegraph) -> active (hurts and can launch whatever is inside) -> cooldown -> idle.
## Anyone can fire it: drive onto one of its trigger plates or put an explosion next to one; the
## trigger gets kill credit. The map supplies the volume as a Callable `inside(pos) -> bool` and
## the visuals (warn / active / lamp nodes). Online (step 8) the server owns the phase: with
## `net_driven` set, plates and explosions only request (net_trigger -> trigger_hazard) and
## OnlineMode applies the map_object rows through net_apply().

signal triggered(by)
signal activated(by)
signal net_trigger(by, by_explosion: bool)

var net_driven := false
var net_key := ""

const IDLE := 0
const WARN := 1
const ACTIVE := 2
const COOLDOWN := 3

var inside: Callable                ## (Vector3) -> bool, world position of a car
var warn_s := 1.5
var active_s := 1.0
var cooldown_s := 10.0
var hit_damage := 30.0              ## once per car per activation, at the moment it is caught
var dps := 0.0                      ## while active
var launch := Vector3(0.0, 11000.0, 0.0)   ## impulse on the first catch
var weapon_name := "Hazard"
var warn_sfx := "freeze_fire"
var active_sfx := "explosion_small"
var test_point := Vector3.INF      ## a car position inside the volume (map_test)
var triggers: Array = []            ## [{pos: Vector3 (world), radius: float}]
var warn_nodes: Array = []          ## shown (flickering) during WARN
var active_nodes: Array = []        ## shown during ACTIVE
var lamp_nodes: Array = []          ## MeshInstance3D: green when ready, red otherwise
var state := IDLE
var by = null
var _t := 0.0
var _clock := 0.0
var _caught := {}
var _ready_mat: Material
var _busy_mat: Material


func _ready() -> void:
	add_to_group("explosion_listener")
	add_to_group("map_hazard")
	add_to_group("map_hazard_zone")
	_ready_mat = ArenaKit.glow(Color(0.2, 1.0, 0.35), 4.0)
	_busy_mat = ArenaKit.glow(Color(1.0, 0.15, 0.1), 4.0)
	_apply_state.call_deferred()   # maps fill warn/active/lamp nodes after add_child


func _apply_state() -> void:
	_show(warn_nodes, state == WARN)
	_show(active_nodes, state == ACTIVE)
	_lamps()


func _show(nodes: Array, v: bool) -> void:
	for n in nodes:
		if is_instance_valid(n):
			n.visible = v


func _lamps() -> void:
	for l in lamp_nodes:
		if is_instance_valid(l):
			l.material_override = _ready_mat if state == IDLE else _busy_mat


## Start the warning (no-op unless idle). `instant` skips the telegraph (e.g. a blown wellhead).
func trigger(who = null, instant := false) -> bool:
	if state != IDLE:
		return false
	by = who if who != null and is_instance_valid(who) else null
	_caught.clear()
	triggered.emit(by)
	if instant or warn_s <= 0.0:
		_activate()
	else:
		state = WARN
		_t = warn_s
		if warn_sfx != "":
			AudioDirector.play_sfx(warn_sfx, global_position, -2.0, 0.6)
	_lamps()
	return true


var _req_t := -10.0

func _request(who, by_explosion: bool) -> void:
	if not net_driven:
		trigger(who)
	elif _clock - _req_t > 0.5:
		_req_t = _clock
		net_trigger.emit(who, by_explosion)


## Apply the server's phase (map_object row). Local timers keep animating between rows.
func net_apply(s: int, who) -> void:
	if s == state:
		return
	match s:
		WARN:
			state = IDLE
			trigger(who)
		ACTIVE:
			if state == IDLE:
				trigger(who, true)
			else:
				by = who if who != null and is_instance_valid(who) else by
				_activate()
		COOLDOWN:
			state = COOLDOWN
			_t = cooldown_s
			_show(warn_nodes, false)
			_show(active_nodes, false)
			_lamps()
		IDLE:
			state = IDLE
			_show(warn_nodes, false)
			_show(active_nodes, false)
			_lamps()


func _activate() -> void:
	state = ACTIVE
	_t = active_s
	_show(warn_nodes, false)
	_show(active_nodes, true)
	if active_sfx != "":
		AudioDirector.play_sfx(active_sfx, global_position, 0.0, 0.8)
	activated.emit(by)


func on_explosion(pos: Vector3, _fx_scale: float, shooter) -> void:
	for tr in triggers:
		if pos.distance_to(tr.pos) <= float(tr.radius) + 3.0:
			_request(shooter, true)
			return


func _physics_process(delta: float) -> void:
	_clock += delta
	match state:
		IDLE:
			for tr in triggers:
				var near := ArenaKit.combatants_near(get_tree(), tr.pos, float(tr.radius), true)
				for c in near:
					if absf(c.car.global_position.y - tr.pos.y) < 2.5:
						_request(c, false)
						return
		WARN:
			_t -= delta
			var on := fmod(_clock * (4.0 + 10.0 * (1.0 - _t / maxf(warn_s, 0.01))), 1.0) < 0.5
			_show(warn_nodes, on)
			if _t <= 0.0:
				_activate()
		ACTIVE:
			_t -= delta
			_hurt(delta)
			for n in active_nodes:   # crackle
				if is_instance_valid(n) and n is Node3D:
					n.scale = Vector3(1.0, 0.6 + 0.8 * absf(sin(_clock * 37.0 + n.position.x)), 1.0)
			if _t <= 0.0:
				state = COOLDOWN
				_t = cooldown_s
				_show(active_nodes, false)
		COOLDOWN:
			_t -= delta
			if _t <= 0.0:
				state = IDLE
				_lamps()


func _hurt(delta: float) -> void:
	if not inside.is_valid():
		return
	for c in get_tree().get_nodes_in_group("combatant"):
		if not c.alive or c.car == null:
			continue
		var p: Vector3 = c.car.global_position
		if not inside.call(p):
			continue
		var attacker = by if by != null and is_instance_valid(by) else null
		if not _caught.has(c):
			_caught[c] = true
			var dir := (launch + Vector3(0.0, 1.0, 0.0)).normalized()
			c.take_hit({"attacker": attacker, "amount": hit_damage, "point": p, "normal": Vector3.UP,
				"dir": dir, "impulse": launch, "weapon": weapon_name, "central": true, "env_key": net_key})
		elif dps > 0.0:
			c.take_hit({"attacker": attacker, "amount": dps * delta, "point": p, "normal": Vector3.UP,
				"dir": Vector3.UP, "impulse": Vector3.ZERO, "weapon": weapon_name, "env_key": net_key})

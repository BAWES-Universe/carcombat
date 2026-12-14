extends SceneTree
# Map system test (#33). For every registered map: data validates, it loads by id, it has >= 6
# free-for-all spawns, spawns and pads are clear of solid geometry, the pickup field placed every
# pad under its stable id, the build is deterministic, and a short 5-car bot brawl runs with
# nobody leaving the arena and no bot stuck.
# Usage: godot --headless --path . -s tools/map_test.gd [-- --map=<id>] [-- --brawl=20]
# Exit code = number of failed checks.

const BRAWL_S := 20.0

var _fails := 0
var _ids: PackedStringArray
var _i := -1
var _scene = null
var _game = null
var _t := 0.0
var _frames := 0
var _phase := 0
var _brawl := BRAWL_S
var _max_r := 0.0
var _dist := {}
var _last := {}
var _still := {}
var _still_max := {}
var _hits := 0
var _weapons := {}
var _caught_by := {}
var _hz_queue: Array = []
var _hz_step := 0
var _hz_t := 0.0
var _hz_victim = null
var _hz_other = null


func _check(label: String, ok: bool) -> void:
	print(("  PASS " if ok else "  FAIL ") + label)
	if not ok:
		_fails += 1


func _initialize() -> void:
	seed(20261211)
	var cache_size := MapRegistry._by_id.size()
	_ids = MapRegistry.ids()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			_ids = PackedStringArray([a.substr(6)])
		elif a.begins_with("--brawl="):
			_brawl = float(a.substr(8))
	print("MAP_TEST maps=", ", ".join(_ids))
	_check("registry lists at least 2 maps", MapRegistry.ids().size() >= 2)
	_check("default map is registered", MapRegistry.has(MapRegistry.DEFAULT_ID))
	_check("select() rejects an unknown id", not MapRegistry.select("no_such_map"))
	_check("ids are unique", _unique(MapRegistry.ids()))
	_check("registered ids reject paths", MapRegistry.get_def("../maps/jal") == null)
	_check("enumeration does not load world assets", MapRegistry._by_id.size() == cache_size)
	_next()


func _unique(arr: PackedStringArray) -> bool:
	var seen := {}
	for x in arr:
		if seen.has(x):
			return false
		seen[x] = true
	return true


func _next() -> void:
	if _scene:
		_scene.queue_free()
		_scene = null
	Engine.time_scale = 1.0
	_i += 1
	if _i >= _ids.size():
		_phase = 99
		return
	var id := _ids[_i]
	print("== map: ", id)
	var expected_size := MapRegistry._by_id.size() + int(not MapRegistry._by_id.has(id))
	var def := MapRegistry.get_def(id)
	_check("[%s] loads only the requested map" % id, MapRegistry._by_id.size() == expected_size)
	_check("[%s] registered" % id, def != null)
	if def == null:
		_next()
		return
	_check("[%s] canonical map id and instance" % id, def.id == id and def == MapRegistry.get_def(id))
	var errs := def.validate(PickupField.KINDS.keys())
	for e in errs:
		print("    ", e)
	_check("[%s] data validates (%d problems)" % [id, errs.size()], errs.is_empty())
	_check("[%s] >= 6 ffa spawns (%d)" % [id, def.spawns_in(MapDef.GROUP_FFA).size()], def.spawns_in(MapDef.GROUP_FFA).size() >= 6)
	_check("[%s] supports deathmatch" % id, def.supports("deathmatch"))
	_check("[%s] has pads" % id, def.pads.size() > 0)
	_check("[%s] build is deterministic" % id, _signature(def) == _signature(def))
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"map": id, "bots": 4, "autostart": true, "countdown": 0.0, "hitstop": false,
		"player_autopilot": true, "kill_target": 99, "round_time": 999.0}
	root.add_child(_scene)
	_game = null
	_t = 0.0
	_frames = 0
	_phase = 1
	_max_r = 0.0
	_dist.clear()
	_last.clear()
	_still.clear()
	_still_max.clear()
	_hits = 0


func _signature(def: MapDef) -> String:
	var holder := Node3D.new()
	def.build(holder)
	var parts := PackedStringArray()
	_walk(holder, Transform3D.IDENTITY, parts)
	holder.free()
	return "%d|%s" % [parts.size(), str(hash("".join(parts)))]


func _walk(n: Node, xf: Transform3D, out: PackedStringArray) -> void:
	for c in n.get_children():
		var cx := xf
		if c is Node3D:
			cx = xf * c.transform
			out.append(str(cx.origin.snapped(Vector3(0.01, 0.01, 0.01))))
		_walk(c, cx, out)


func _blocked(space: PhysicsDirectSpaceState3D, p: Vector3, r: float) -> String:
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = r
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, p)
	q.collision_mask = 1
	for hit in space.intersect_shape(q, 8):
		var col = hit.collider
		if col is StaticBody3D and col.name != "Ground":
			return String(col.name)
	return ""


func _process(delta: float) -> bool:
	if _phase == 99:
		print("MAP_TEST_DONE fails=", _fails)
		quit(_fails)
		return true
	if _phase == 1:
		_frames += 1
		_game = _scene.get_node_or_null("Game")
		if _game == null or _game.bots.is_empty() or _frames < 3:
			return false
		var def: MapDef = MapRegistry.current
		var id := _ids[_i]
		_check("[%s] loaded map is current" % id, def != null and def.id == id)
		_check("[%s] world node carries the map id" % id, _scene.get_node_or_null(def.world_node_name) != null
			and _scene.get_node(def.world_node_name).get_meta("map_id", "") == id)
		_check("[%s] bounds radius applied" % id, is_equal_approx(ArenaBounds.radius, def.bounds_radius))
		var markers = _scene.get_node_or_null(def.world_node_name + "/Markers")
		var ok_markers := markers != null
		if ok_markers:
			for s in def.spawns:
				ok_markers = ok_markers and markers.get_node_or_null(NodePath(s.id)) != null
			for p in def.pads:
				ok_markers = ok_markers and markers.get_node_or_null(NodePath(p.id)) != null
		_check("[%s] every spawn/pad has an id'd Marker3D" % id, ok_markers)
		var field = _game.pickups
		var ids_ok: bool = field.slots.size() == def.pads.size()
		for p in def.pads:
			var s: Dictionary = field.slot_by_id(p.id)
			ids_ok = ids_ok and not s.is_empty() and s.kind == p.kind and s.position.is_equal_approx(p.pos)
		_check("[%s] pickup field placed every pad by id (%d)" % [id, field.slots.size()], ids_ok)
		_check("[%s] game mode uses the map's ffa spawns" % id, _game._spawn_points.size() == def.spawns_in(MapDef.GROUP_FFA).size())
		var space: PhysicsDirectSpaceState3D = _scene.get_world_3d().direct_space_state
		var bad := PackedStringArray()
		for s in def.spawns:
			var b := _blocked(space, s.pos + Vector3(0.0, 0.4, 0.0), 1.8)
			if b != "":
				bad.append("%s(%s)" % [s.id, b])
		for p in def.pads:
			var b := _blocked(space, p.pos + Vector3(0.0, 1.6, 0.0), 1.2)
			if b != "":
				bad.append("%s(%s)" % [p.id, b])
		for w in def.waypoints:
			var b := _blocked(space, w.pos + Vector3(0.0, 1.0, 0.0), 2.5)
			if b != "":
				bad.append("%s(%s)" % [w.id, b])
		if bad.size() > 0:
			print("    blocked: ", ", ".join(bad))
		_check("[%s] spawns, pads and waypoints are clear of solid geometry" % id, bad.is_empty())
		for c in _game.combatants:
			_dist[c] = 0.0
			_last[c] = c.car.global_position
			_still[c] = 0.0
			_still_max[c] = 0.0
			c.hit_taken.connect(func(info):
				_hits += 1
				var weapon := str(info.get("weapon", ""))
				_weapons[weapon] = true
				if _phase == 3 and info.get("victim") == _hz_victim and info.get("amount", 0.0) > 0:
					_caught_by[weapon] = true)
		_phase = 2
		return false
	if _phase == 2:
		_t += delta
		for c in _game.combatants:
			var p: Vector3 = c.car.global_position
			_max_r = maxf(_max_r, Vector2(p.x, p.z).length())
			if c.alive:
				if p.distance_to(_last[c]) < 5.0:   # ignore respawn teleports
					_dist[c] += p.distance_to(_last[c])
				if c.car.linear_velocity.length() < 1.0:
					_still[c] += delta
					_still_max[c] = maxf(_still_max[c], _still[c])
				else:
					_still[c] = 0.0
			else:
				_still[c] = 0.0
			_last[c] = p
		if _t >= _brawl:
			var id := _ids[_i]
			var def: MapDef = MapRegistry.current
			var line := ""
			var all_moved := true
			var worst := 0.0
			for c in _game.combatants:
				line += " %s=%.0fm/%.1fs/k%d" % [c.display_name, _dist[c], _still_max[c], c.kills]
				all_moved = all_moved and _dist[c] > 60.0
				worst = maxf(worst, _still_max[c])
			print("    BRAWL[%s] t=%.0f max_r=%.1f hits=%d%s" % [id, _t, _max_r, _hits, line])
			_check("[%s] nobody leaves the arena (max r %.1f < %.1f)" % [id, _max_r, def.bounds_radius + 1.0], _max_r < def.bounds_radius + 1.0)
			_check("[%s] every car drove > 60 m" % id, all_moved)
			_check("[%s] no car stuck > 9 s (worst %.1f s)" % [id, worst], worst < 9.0)
			print("    (info) hits landed: ", _hits)
			# The driving and combat assertions above use the full live match.
			# Isolate the subsequent plate-and-victim fixture. A bot otherwise
			# has the whole 1.5 s Surge warning to kill or move the test car.
			for c in _game.combatants:
				var brain := c.car.get_node_or_null("Brain") as BotDriver
				if brain:
					brain.enabled = false
				var rack := SpecialWeapons.of(c)
				if rack:
					rack.cancel_signature()
			for shot in get_nodes_in_group(&"round_ordnance"):
				shot.queue_free()
			_hz_queue = _scene.get_tree().get_nodes_in_group("map_destructible") + _scene.get_tree().get_nodes_in_group("map_hazard_zone").filter(func(z): return not z.triggers.is_empty())
			_check("[%s] map hazards: %d" % [id, _hz_queue.size()], true)
			_hz_step = 0
			_phase = 3
		return false
	if _phase == 3:
		if _hazard_step(delta):
			_next()
	return false


func _place(c, p: Vector3) -> void:
	c.car.global_transform = Transform3D(Basis.IDENTITY, p)
	c.car.linear_velocity = Vector3.ZERO
	c.car.angular_velocity = Vector3.ZERO


## Hazard checks (TM/V8 maps): every Destructible breaks, hurts a car next to it with its own
## weapon name and restores; every triggered HazardZone fires when a car drives onto its plate
## and catches a car inside its volume. Returns true when all hazards of this map are done.
func _hazard_step(delta: float) -> bool:
	var id := _ids[_i]
	if _hz_queue.is_empty():
		return true
	var h = _hz_queue[0]
	var live: Array = _game.combatants.filter(func(c): return c.alive)
	if live.size() < 2:
		return false
	if _hz_step == 0:
		_hz_victim = live[0]
		_hz_other = live[1]
		_weapons.clear()
		if h is Destructible:
			_place(_hz_victim, h.global_position + Vector3(h.catch_radius + 1.5, 1.2, 0.0))
			_hz_t = 0.0
			_hz_step = 1
		else:
			if h.state != HazardZone.IDLE:   # fired during the brawl: wait for it to recharge
				return false
			_place(_hz_other, h.triggers[0].pos + Vector3(0.0, 0.8, 0.0))
			_hz_t = 0.0
			_hz_step = 10
		return false
	_hz_t += delta
	if _hz_step == 1 and _hz_t > 0.1:
		_hz_victim = live[0]
		_hz_other = live[1]
		_place(_hz_victim, h.global_position + Vector3(h.catch_radius + 1.5, 1.2, 0.0))
		if h.is_broken:   # a bot may have blown it up during the brawl
			h.restore()
		h.hit(99.0, _hz_other)
		_check("[%s] %s breaks" % [id, h.name], h.is_broken)
		_hz_step = 2
		_hz_t = 0.0
	elif _hz_step == 2 and _hz_t > 0.2:
		_check("[%s] %s blast hits a car next to it (%s)" % [id, h.name, h.weapon_name], _weapons.has(h.weapon_name))
		h.restore()
		_check("[%s] %s restores" % [id, h.name], not h.is_broken)
		_hz_queue.pop_front()
		_hz_step = 0
	elif _hz_step == 10 and _hz_t > 0.15:
		_check("[%s] %s triggers when a car drives onto its plate" % [id, h.name], h.state != HazardZone.IDLE)
		_hz_step = 11
	elif _hz_step == 11 and _hz_t > h.warn_s - 0.15:
		# Use a live, unshielded driver even if a previous blast or fall
		# finished the driver originally selected before the warning.
		_hz_victim = live[0]
		_hz_victim.shield = 0.0
		_hz_victim.health = _hz_victim.max_health
		_caught_by.clear()
		_place(_hz_victim, h.test_point)
		_hz_step = 12
	elif _hz_step == 12 and _hz_t > h.warn_s + 0.4:
		_check("[%s] %s catches a car inside it (%s)" % [id, h.name, h.weapon_name], h._caught.has(_hz_victim) and _caught_by.has(h.weapon_name))
		_hz_queue.pop_front()
		_hz_step = 0
	return false

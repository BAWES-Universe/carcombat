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


func _check(label: String, ok: bool) -> void:
	print(("  PASS " if ok else "  FAIL ") + label)
	if not ok:
		_fails += 1


func _initialize() -> void:
	seed(20261211)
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
	var def := MapRegistry.get_def(id)
	_check("[%s] registered" % id, def != null)
	if def == null:
		_next()
		return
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
			c.hit_taken.connect(func(_i): _hits += 1)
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
			_next()
	return false

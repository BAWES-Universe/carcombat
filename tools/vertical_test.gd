extends SceneTree
## Vertical play probe. Bots on Shuwaikh Port and Souq After Dark must spend real time on the
## roofs / upper decks; Mutla Ridge spawns must sit on solid ground; the Bounty crown must sit
## just above the crowned car's roof.
## godot --headless --fixed-fps 60 --path . -s tools/vertical_test.gd [-- --soak=60] [-- --report]
## Exit code = failures. --report prints numbers without enforcing the roof threshold.

const MAPS := {"shuwaikh": 6.5, "souq": 6.0}
const MIN_ROOF_SHARE := 0.07   # share of bot-seconds up high (before perches: Shuwaikh 5.6%, Souq 0.7%)

var _fails := 0
var _soak := 45.0
const SEEDS := [11, 23, 37, 51]
var _report := false
var _trace := false


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--soak="):
			_soak = float(a.substr(7))
		elif a == "--trace":
			_trace = true
		elif a == "--report":
			_report = true
	_run.call_deferred()


func _scene(opts: Dictionary) -> Node:
	var scene = load("res://main.tscn").instantiate()
	scene.game_options = opts
	root.add_child(scene)
	var ad = scene.get_node_or_null("AudioDirector")
	if ad:
		ad.queue_free()
	return scene


func _run() -> void:
	for id in MAPS.keys():
		var up := 0.0
		var total := 0.0
		var visits := 0
		for s in SEEDS:
			var r: Array = await _soak_map(id, MAPS[id], s)
			up += r[0]
			total += r[1]
			visits += r[2]
		var share := up / maxf(total, 0.001)
		print("  [%s] TOTAL bots up high %.1f s of %.1f bot-s (%.1f%%), %d bot visits over %d seeds" % [id, up,
			total, share * 100.0, visits, SEEDS.size()])
		if not _report:
			_check(share >= MIN_ROOF_SHARE, "[%s] bots use the upper level (%.1f%% >= %.0f%%)" % [id,
				share * 100.0, MIN_ROOF_SHARE * 100.0])
			_check(visits >= SEEDS.size() * 3 / 2, "[%s] bots went up in every match (%d visits)" % [id, visits])
	await _mutla_spawns()
	await _crown()
	print("VERTICAL_DONE fails=", _fails)
	quit(_fails)


func _soak_map(id: String, high: float, match_seed: int) -> Array:
	var scene = _scene({"map": id, "bots": 4, "seed": match_seed, "autostart": true, "countdown": 0.0,
		"hitstop": false, "player_autopilot": true, "kill_target": 99, "round_time": 999.0})
	await process_frame
	await process_frame
	var game = scene.get_node("Game")
	var up := 0.0
	var total := 0.0
	var visitors := {}
	var t := 0.0
	var dt := 1.0 / 60.0
	while t < _soak:
		await physics_frame
		t += dt
		if _trace and int(t * 60) % 60 == 0:
			for b in game.bots:
				var br = b.car.get_node_or_null("Brain")
				print("    t=%.0f %s %s y=%.1f %s pt=%.1f g=%s" % [t, b.display_name, br.state, b.car.global_position.y,
					br._perch.get("id", "-"), br._perch_t, br.dbg_goal.snapped(Vector3.ONE)])
		for b in game.bots:
			if not b.alive:
				continue
			total += dt
			if b.car.global_position.y > high:
				up += dt
				visitors[b] = true
	var share := up / maxf(total, 0.001)
	var climbs := 0
	var tops := 0
	for b in game.bots:
		var br = b.car.get_node_or_null("Brain")
		climbs += br.perch_climbs
		tops += br.perch_tops
	print("  [%s seed %d] climbs %d, topped out %d" % [id, match_seed, climbs, tops])
	print("  [%s seed %d] bots up high %.1f s of %.1f bot-s (%.1f%%), %d/%d bots visited" % [id, match_seed, up,
		total, share * 100.0, visitors.size(), game.bots.size()])
	scene.queue_free()
	await process_frame
	return [up, total, visitors.size()]


func _mutla_spawns() -> void:
	var scene = _scene({"map": "mutla", "bots": 1, "seed": 3, "autostart": true, "countdown": 0.0,
		"hitstop": false, "kill_target": 99, "round_time": 999.0})
	await process_frame
	await process_frame
	var def: MapDef = MapRegistry.current
	var space: PhysicsDirectSpaceState3D = scene.get_world_3d().direct_space_state
	var worst := 0.0
	var highest := 0.0
	for s in def.spawns:
		var p: Vector3 = s.pos
		highest = maxf(highest, p.y)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 30.0, 1)
		var hit := space.intersect_ray(q)
		var gap: float = p.y - hit.position.y if not hit.is_empty() else 99.0
		worst = maxf(worst, gap)
		if gap > 2.0:
			print("  mutla spawn %s floats %.1f m" % [s.id, gap])
	print("  [mutla] highest spawn y=%.2f, worst ground gap %.2f m" % [highest, worst])
	_check(worst < 2.0, "[mutla] every spawn sits on solid ground (worst gap %.2f m)" % worst)
	scene.queue_free()
	await process_frame


func _crown() -> void:
	var scene = _scene({"mode": "bounty", "map": "junkyard", "bots": 3, "seed": 73, "autostart": true,
		"countdown": 0.0, "kill_target": 9, "hitstop": false})
	await process_frame
	var game = scene.get_node("Game")
	var a = game.bots[0]
	game.bots[1]._die(a, "RAM")
	for i in 30:
		await physics_frame
	await process_frame
	var crown = game.hud._crown
	var top := _roof(a.car)
	var gap: float = crown.global_position.y - top
	print("  [bounty] crown base %.2f m above the car roof" % gap)
	_check(crown.visible and gap > 0.05 and gap < 0.9, "[bounty] crown rides on the roof (gap %.2f m)" % gap)
	scene.queue_free()
	await process_frame


func _roof(car: Node3D) -> float:
	var top := -INF
	# Only bodywork belongs in the roof measurement. A muzzle flare can
	# briefly extend a metre above the roof, especially on the first kill.
	var body := car.get_node_or_null("Visual")
	if body == null:
		body = car  # Primitive fallback cars have no Visual subtree.
	for m in body.find_children("*", "MeshInstance3D", true, false):
		if not m.is_visible_in_tree() or m.name == "BountyCrown":
			continue
		var bb: AABB = m.global_transform * m.get_aabb()
		if bb.size.length() > 12.0:
			continue
		top = maxf(top, bb.end.y)
	return top

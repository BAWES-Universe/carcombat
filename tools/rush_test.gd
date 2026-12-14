extends SceneTree
## Run with --headless --fixed-fps 60 -s tools/rush_test.gd
## A driver that only sees the next two gates. Exercise the whole tour with
## real car inputs and the production collision meshes. Never touch real PBs.
const BOOK = preload("res://scripts/game/rush_records.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _drive(g) -> void:
	var car = g.player_car
	var gate: Vector3 = g.gates[g.index]
	var dest: Vector3 = gate - car.global_position
	dest.y = 0
	var fwd: Vector3 = -car.global_basis.z
	fwd.y = 0
	var yaw := fwd.signed_angle_to(dest, Vector3.UP)
	var limit := clampf(dest.length() * 0.42 + 9, 12.0, 32.0) if absf(yaw) < 0.4 else 10.0
	if g.index + 1 < g.gates.size():
		var ahead: Vector3 = g.gates[g.index + 1] - gate
		ahead.y = 0
		if ahead.angle_to(dest) < 0.48:
			limit = 33
	var accel := clampf((limit - car.linear_velocity.dot(fwd)) * 1.2, -1.0, 1.0)
	car.override_in = {"throttle": accel, "steer": clampf(yaw * 2.0, -1.0, 1.0)}


func _run() -> void:
	BOOK.directory = "user://test_rush_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(BOOK.directory)
	MatchMenu.launch(self, {"mode": "rush", "map": "shuwaikh", "autostart": true})
	var stage := 0
	for id in BOOK.COURSES:
		for n in 4:
			await process_frame
		var g = current_scene.game
		_check(g.mode_id() == "rush" and g.map.id == id and g.tour.size() == stage, "%s stage and tour history" % id)
		_check(g.state == g.COUNTDOWN and not g.player_car.input_enabled, "grid held")
		g.player_car.use_override = true
		if stage == 0:
			# At the same x/z a driver in the warehouse must miss the gate.
			g._begin_fight()
			g._last = Vector3(-56, 1, 16)
			g.player_car.position = Vector3(-56, 1, 4)
			g._physics_process(1.0 / 60)
			_check(g.index == 0, "cannot claim the warehouse roof from below")
			g.start_round()
		for frame in 60 * 52:
			if g.state == g.ENDED:
				break
			_drive(g)
			await physics_frame
		_check(
			g.index == g.gates.size() and g.state == g.ENDED,
			"%s completed on wheels at %.3f, gate %d" % [id, g.elapsed, g.index]
		)
		if g.state != g.ENDED:
			break
		_check(g.improved and BOOK.best_time(id) == g.elapsed, "best persisted")
		_check(not BOOK.save_best(id, g.elapsed + 0.2, g._tape, g.splits), "slower replay rejected")
		if stage == 2:
			g.start_round()
			_check(g.tour.size() == 2 and g.index == 0, "retry holds earlier stages")
			_check(
				g._ghost != null and g._ghost.find_children("*", "CollisionObject3D", true, false).is_empty(),
				"non-solid ghost"
			)
			for n in 198:
				await physics_frame
			_check(g._ghost.visible and g._ghost.position.distance_to(g.start) > 5.0, "recording replays at speed")
		else:
			g.advance()
		stage += 1
	await _split()
	for id in BOOK.COURSES:
		var file := BOOK._file(id)
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(BOOK.directory)
	print("RUSH_DONE fails=", failures)
	quit(failures)


func _split() -> void:
	var best := BOOK.best_time("shuwaikh")
	MatchMenu.launch(self, {"mode": "rush", "seats": "duel", "map": "shuwaikh", "countdown": 0.0})
	for n in 6:
		await process_frame
	var g = current_scene.game
	_check(g.cameras[0].get_viewport() != g.cameras[1].get_viewport()
		and g.cameras[0].cull_mask != g.cameras[1].cull_mask, "each driver sees their own gates")
	for gate in g.gates:
		g.cars[1].global_position = gate + Vector3.UP
		g._physics_process(1.0 / 60)
	_check(g.indexes == [0, g.gates.size()] and g.state == g.PLAYING, "P2 finishes while P1 continues")
	g._physics_process(21.0)
	_check(g.state == g.ENDED and g.missed == [true, false] and g.times[0] > g.times[1], "finish grace expires")
	_check(BOOK.best_time("shuwaikh") == best, "split time leaves solo record untouched")
	g.advance()
	for n in 6:
		await process_frame
	g = current_scene.game
	_check(g.tour.size() == 1 and g.indexes == [0, 0] and g.totals()[1] < g.totals()[0],
		"two independent totals carry into the next stage")

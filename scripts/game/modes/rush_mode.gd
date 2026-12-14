extends GameMode

## 965 Rush. All routes run on the real arenas, with the stock car. Finish
## three stages starting at any venue, or replay a leg to improve its split.
const BOOK := preload("res://scripts/game/rush_records.gd")
const DISPLAY := preload("res://scripts/ui/rush_display.gd")
const GATE_RADIUS := 8.0
var gates: Array
var start: Vector3
var elapsed := 0.0
var index := 0
var split_delta := 0.0
var last_gate_time := -10.0
var record := {}
var improved := false
var tour: Array = []
var splits := PackedFloat32Array()
var _tape := PackedVector3Array()
var _ghost: Node3D
var _last: Vector3
var _lights: Array[Node3D] = []
var _audio := AudioStreamPlayer.new()


func mode_id() -> String:
	return "rush"


func _ready() -> void:
	NetIds.clear()
	MatchRng.reseed(int(options.get("seed", 0)))
	main.hud.hide()
	dress_seat(player_car, 0)
	var route: Dictionary = BOOK.COURSES[map.id]
	gates = route.gates
	start = route.start
	tour = options.get("tour", [])
	add_child(_audio)
	_audio.bus = "SFX"
	_audio.volume_db = -4.0
	hud = DISPLAY.new()
	hud.game = self
	main.add_child(hud)
	for i in 2:
		var flag := _make_gate(i == 0)
		main.add_child(flag)
		_lights.append(flag)
	start_round()


func start_round() -> void:
	round_index += 1
	index = 0
	elapsed = 0.0
	last_gate_time = -10.0
	splits = PackedFloat32Array()
	_tape = PackedVector3Array()
	record = BOOK.read(map.id)
	improved = false
	_reset_at(start)
	player_car.input_enabled = false
	player_car.heat = 0.0
	_show_gates()
	_spawn_ghost()
	countdown_left = float(options.get("countdown", 2.5))
	flow.go(COUNTDOWN)
	if countdown_left <= 0:
		_begin_fight()


func _reset_at(p: Vector3) -> void:
	var d: Vector3 = gates[index] - p
	d.y = 0
	player_car.global_transform = Transform3D(Basis.looking_at(d), p + Vector3.UP * 1.1)
	player_car.linear_velocity = Vector3.ZERO
	player_car.angular_velocity = Vector3.ZERO
	player_car.sleeping = false
	# A leg can start far from the arena's default viewpoint. Frame
	# the chosen car immediately on the grid and after a fall.
	cam.snap_to_target()
	_last = player_car.global_position


func _cue(id: String, pitch := 1.0) -> void:
	if not AudioDirector.playback_enabled():
		return
	_audio.stream = AudioDirector.load_stream(id)
	_audio.pitch_scale = pitch
	_audio.play()


func _begin_fight() -> void:
	flow.go(PLAYING)
	player_car.input_enabled = true
	player_car.heat = 60.0
	_last = player_car.global_position
	_cue("heatball_kickoff")
	_sample()


func _process(_delta: float) -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var key: int = event.physical_keycode if event is InputEventKey else 0
	var pad: int = event.button_index if event is InputEventJoypadButton else -1
	if state == ENDED and (key == KEY_R or pad == JOY_BUTTON_Y):
		start_round()
	elif state == ENDED and event.is_action_pressed("ui_accept"):
		advance()
	else:
		return
	get_viewport().set_input_as_handled()


func advance() -> void:
	if state != ENDED:
		return
	var ids := BOOK.COURSES.keys()
	var next = ids[(ids.find(map.id) + 1) % ids.size()]
	var leg := {"id": map.id, "time": elapsed}
	var opts := options.duplicate()
	opts.merge({"mode": "rush", "map": next, "autostart": true, "tour": tour + [leg] if tour.size() < 2 else []}, true)
	MatchMenu.launch(get_tree(), opts)


func _physics_process(delta: float) -> void:
	flow.tick(delta)
	if state == COUNTDOWN:
		var old := ceili(countdown_left)
		countdown_left -= delta
		if countdown_left <= 0:
			_begin_fight()
		elif old != ceili(countdown_left):
			_cue("heatball_tick")
		return
	if state != PLAYING:
		return
	elapsed += delta
	var here: Vector3 = player_car.global_position
	if here.y < map.kill_floor_y or Vector2(here.x, here.z).length() > map.bounds_radius + 6:
		_reset_at(start if index == 0 else gates[index - 1])
		return
	_sample()
	_play_ghost()
	# Check the swept car centre. Gates are cylinders with asymmetric height,
	# so a car on the lower road can't collect the flyover checkpoint.
	var passed := _crossed(gates[index], _last, here)
	_last = here
	if not passed:
		return
	last_gate_time = elapsed
	splits.append(elapsed)
	if record:
		split_delta = elapsed - record.splits[index]
	player_car.add_heat(24.0)
	index += 1
	_show_gates()
	if index < gates.size():
		_cue("pickup", 0.95 + 0.035 * index)
		return
	flow.go(ENDED)
	player_car.input_enabled = false
	if _ghost:
		_ghost.hide()
	improved = BOOK.save_best(map.id, elapsed, _tape, splits)
	_cue("heatball_goal")


static func _crossed(gate: Vector3, previous: Vector3, here: Vector3) -> bool:
	var foot := Geometry3D.get_closest_point_to_segment(gate + Vector3.UP, previous, here)
	if foot.y < gate.y - 0.7 or foot.y > gate.y + 5.2:
		return false
	return Vector2(foot.x - gate.x, foot.z - gate.z).length() <= GATE_RADIUS


func _sample() -> void:
	if elapsed > BOOK.MAX_TIME or _tape.size() / 2 > floori(elapsed * BOOK.RATE):
		return
	_tape.append(player_car.global_position)
	_tape.append(player_car.global_rotation)


func _spawn_ghost() -> void:
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	if record.is_empty():
		return
	_ghost = CarVisual.new()
	main.add_child(_ghost)
	_ghost.hide()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/rush_ghost.gdshader")
	for part in _ghost.find_children("*", "MeshInstance3D", true, false):
		part.material_override = mat
		for i in part.get_surface_override_material_count():
			part.set_surface_override_material(i, null)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _play_ghost() -> void:
	if not _ghost:
		return
	var tape: PackedVector3Array = record.tape
	var sample := elapsed * BOOK.RATE
	var i := floori(sample) * 2
	if i + 3 >= tape.size() or elapsed > record.time:
		_ghost.hide()
		return
	var t := fmod(sample, 1.0)
	_ghost.position = tape[i].lerp(tape[i + 2], t)
	_ghost.basis = Basis.from_euler(tape[i + 1]).slerp(Basis.from_euler(tape[i + 3]), t)
	_ghost.visible = player_car.global_position.distance_to(_ghost.position) > 3.2


func _make_gate(active: bool) -> Node3D:
	var group := Node3D.new()
	var color := UITheme.GOLD if active else UITheme.ICE
	var glow := ArenaKit.glow(color, 2.0 if active else 0.65)
	var ink := ArenaKit.mat(UITheme.INK)
	# Freestanding paired timing lights with open tops for aerial cuts.
	for side in [-1, 1]:
		var p := Vector3(side * GATE_RADIUS, 0, 0)
		ArenaKit.mesh_box(group, p + Vector3.UP * 1.7, Vector3(0.45, 4.2, 0.4), ink)
		ArenaKit.mesh_box(group, p + Vector3.UP * 2.05, Vector3(0.5, 2.9, 0.44), glow)
		for k in 3:
			ArenaKit.mesh_box(group, p + Vector3.UP * (0.5 + k * 1.5), Vector3(0.54, 0.16, 0.48), ink)
		for y in [-1, 1]:
			ArenaKit.mesh_box(
				group,
				p + Vector3(-side * 0.95, 2.0 + y * 0.32, 0),
				Vector3(1.1, 0.26, 0.29),
				glow,
				Vector3(0, 0, side * y * 39)
			)
	ArenaKit.mesh_box(group, Vector3.UP * 0.07, Vector3(16, 0.055, 0.38), glow)
	for part in group.get_children():
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return group


func _show_gates() -> void:
	_position_lights(_lights, index)


func _position_lights(lights: Array, active: int) -> void:
	for j in lights.size():
		var n := active + j
		var light: Node3D = lights[j]
		light.visible = n < gates.size()
		if not light.visible:
			continue
		var dir: Vector3 = gates[n] - (start if n == 0 else gates[n - 1])
		dir.y = 0
		light.transform = Transform3D(Basis.looking_at(dir), gates[n])

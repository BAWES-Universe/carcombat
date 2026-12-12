extends Node3D
## A local keepsake challenge, never part of combat simulation. A rider can
## discover the pearl under either arch of the souq, then take either kicker.
## No trigger volumes, collision layers, gameplay RNG or network messages.
const KIT := preload("res://scripts/world/coastal_kit.gd")
const D := preload("res://scripts/ui/race_instruments.gd")
const LIMIT := 15.0
const GOLD := Color("ffa933")
const CYAN := Color("19ccd3")


class Rider:
	var timer := 0.0
	var hint := 7.0
	var inside := false
	var finished := false
	var missed := false
	var previous := Vector3.ZERO

	func step(p: Vector3, dt: float) -> void:
		hint = maxf(0, hint - dt)
		if finished:
			return
		if timer > 0 and dt >= timer:
			hint = 3
			missed = true
		timer = maxf(0, timer - dt)
		var in_arch := absf(absf(p.x) - 12.0) < 5.25 and absf(p.z + 74) < 3.5 and p.y < 4.3 and p.y > 0
		if in_arch and not inside:
			timer = LIMIT
			missed = false
			hint = 0
		inside = in_arch
		# Sweep the plane, not a trigger the car could miss between frames.
		# Don't count driving on flat ground, reversing, or a respawn.
		if timer > 0 and previous.z < 54 and p.z >= 54 and previous.distance_squared_to(p) < 36:
			var hit := previous.lerp(p, (54.0 - previous.z) / (p.z - previous.z))
			var dx := absf(hit.x) - 46
			if hit.y >= 1.55 and Vector2(dx, hit.y - 4.75).length_squared() <= 36:
				finished = true
				hint = 5.0
				timer = 0
		previous = p


var _game
var _round := -1
var _riders: Array[Rider] = []
var _ring: Node3D
var _arch: Node3D
var _boom: Node3D
var _clock := 0.0
var _show := -1.0
var _stars: MeshInstance3D
var _route_ui: Control


func _ready() -> void:
	# Map validation also builds and frees the district outside the scene tree.
	_ring = Node3D.new()
	_arch = Node3D.new()
	_route_ui = Control.new()
	add_child(_ring)
	add_child(_arch)
	_ring.visible = false
	_build_course()
	_celebration()
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	layer.add_child(_route_ui)
	_route_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_route_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_route_ui.draw.connect(_draw_route)


func _build_course() -> void:
	var kit := KIT.new()
	for side in [-1, 1]:
		var center := Vector3(12 * side, 0.052, -74)
		for i in 32:
			var a := i * TAU / 32.0
			var b := (i + 0.88) * TAU / 32.0
			var from := Vector3(cos(a), 0, sin(a))
			var to := Vector3(cos(b), 0, sin(b))
			kit.strut(center + from * 3.2, center + to * 3.2, 0.082, CYAN, true)
			kit.strut(center + from * 3.65, center + to * 3.65, 0.095, GOLD, true)
		# Scallop fan on the lintel. An unambiguous match for the airborne goal.
		center += Vector3(0, 4.85, 8.28)
		_shell(kit, center)
		for k in 3:
			var v := Vector3(0, 0, 8 - 1.65 * k)
			var end := Vector3(12 * side, 0.045, -74) + v
			for j in [-1, 1]:
				kit.strut(end, end + Vector3(1.5 * j, 0, -0.85), 0.085, GOLD, true)
	kit.finish(_arch, false)
	for side in [-1, 1]:
		var center := Vector3(46 * side, 4.75, 54)
		for i in 64:
			var u := Vector3.UP.rotated(Vector3.BACK, i * TAU / 64.0)
			var end := Vector3.UP.rotated(Vector3.BACK, (i + 0.94) * TAU / 64.0)
			kit.strut(center + u * 6, center + end * 6, 0.19, GOLD, true)
			if i % 4 != 0:
				kit.strut(center + u * 6.5, center + end * 6.5, 0.12, CYAN, true)
			elif i != 0:
				kit.strut(center + u * 6.4, center + u * 6.96, 0.15, KIT.WHITE, true)
		_shell(kit, center + Vector3.UP * 6.7)
	kit.finish(_ring, false)


func _shell(kit, c: Vector3) -> void:
	for i in range(-4, 5):
		var dir := Vector3.UP.rotated(Vector3.BACK, i * 0.35)
		var tip := 1.85 - absf(i) * 0.115
		# Dark enamel edging keeps the shell legible against the setting sun.
		var rear := Vector3.FORWARD if c.z < 0 else Vector3.BACK
		var behind := c + rear * 0.105
		kit.strut(behind + dir * 0.59, behind + dir * (tip + 0.34), 0.24, KIT.INK)
		kit.strut(c + dir * 0.73, c + dir * tip, 0.14, CYAN, true)
		kit.strut(c + dir * tip, c + dir * (tip + 0.25), 0.16, GOLD, true)
	kit.box(c + Vector3.UP * 0.15, Vector3.ONE * 0.77, KIT.WHITE, Basis(Vector3.BACK, PI * 0.25), true)


func _physics_process(dt: float) -> void:
	if not is_instance_valid(_game):
		_game = get_node_or_null("../../Game")
		if not _game:
			return
	var live: bool = _game.state == _game.PLAYING and _game.player != null
	if not live:
		_route_ui.visible = false
		_ring.visible = false
		_arch.visible = true
		_round = -1
		return
	var split: bool = _game.mode_id() == "clash"
	if _round != _game.round_index:
		_show = -1
		_stars.visible = false
		_round = _game.round_index
		_riders.clear()
		for i in (2 if split else 1):
			_riders.append(Rider.new())
			var seat = _game.seats[i] if split else _game.player
			if seat.has_meta("pearl_run"):
				seat.remove_meta("pearl_run")
	var active := false
	var hint := false
	var waiting := false
	for i in _riders.size():
		var rider := _riders[i]
		var seat = _game.seats[i] if split else _game.player
		if not seat.alive or seat.ceasefire or not seat.read_player_input:
			if not seat.alive:
				rider.timer = 0
				rider.inside = false
			waiting = waiting or not rider.finished
			continue
		var started := rider.timer > 0
		var pos: Vector3 = seat.car.global_position
		rider.step(pos, dt)
		if not started and rider.timer > 0:
			AudioDirector.play_sfx("armed", pos, -4.0, 1.25)
		if started and rider.finished:
			seat.set_meta("pearl_run", true)
			AudioDirector.play_sfx("pickup_power", pos, 1.0, 0.9)
			if not UserSettings.reduced_motion:
				_show = 0.0
		waiting = waiting or (not rider.finished and rider.timer <= 0)
		active = active or rider.timer > 0
		hint = hint or rider.hint > 0
	_ring.visible = active
	_arch.visible = waiting
	# RollingStart owns this strip until its brief "weapons live" cue ends.
	_route_ui.visible = (active or hint) and not (_game._deployment_hud and _game._deployment_hud.visible)
	if _route_ui.visible:
		_route_ui.queue_redraw()


func _draw_route() -> void:
	var scale_ui := minf(_route_ui.size.x / 1280.0, _route_ui.size.y / 720.0)
	var lanes := _riders.size()
	for i in lanes:
		var r := _riders[i]
		var seat = _game.seats[i] if lanes > 1 else _game.player
		if (r.timer <= 0 and r.hint <= 0) or not seat.alive or not seat.read_player_input:
			continue
		var pos := Vector2(_route_ui.size.x * 0.5, _route_ui.size.y * i / lanes)
		pos += Vector2(-165, 91) * scale_ui if lanes == 1 else Vector2(-165, 12 + i * 20) * scale_ui
		_route_ui.draw_set_transform(pos, 0, Vector2.ONE * scale_ui)
		var color := D.GOLD if r.finished else D.CYAN
		D.field(_route_ui, Rect2(0, 0, 330, 33))
		var center := Vector2(24, 16)
		_route_ui.draw_circle(center, 11.0, color, false, 1.5, true)
		if r.finished:
			_route_ui.draw_circle(center, 6.5, D.IVORY, true, -1, true)
		else:
			# Compass is relative to each seat's camera, including free-look.
			var camera: Camera3D = _game.cameras[i] if lanes > 1 else _game.cam
			var at: Vector3 = seat.car.global_position
			var side := -1 if at.x < 0 else 1
			var aim := Vector3(12 * side, 0, -74)
			if r.timer > 0:
				aim = Vector3(46 * side, 0, 18 if at.z < 17 else 54)
			var delta := aim - at
			var yaw := atan2(camera.global_basis.x.dot(delta), -camera.global_basis.z.dot(delta))
			var needle := Vector2.UP.rotated(yaw)
			var wing := needle.orthogonal() * 4.6
			var base := center - needle * 4.2
			_route_ui.draw_polyline(PackedVector2Array([base + wing, center + needle * 6.2, base - wing]),
				D.IVORY, 2.7, true)
		if r.timer > 0:
			color = D.HOT if r.timer < 4 else D.GOLD
			D.label(_route_ui, Vector2(148, 16), "JUMP EITHER SEAFRONT RING", 15, D.IVORY)
			D.label(_route_ui, Vector2(289, 16), "%04.1fs" % r.timer, 17, color)
			_route_ui.draw_line(Vector2(3, 33), Vector2(3 + 320 * r.timer / LIMIT, 33), color, 3)
		elif r.finished:
			D.label(_route_ui, Vector2(175, 16), "AL QAFFAL    /    PEARL DELIVERED", 16, color)
		else:
			var title := "TIME UP    /    RETURN TO THE SOUQ" if r.missed else "PEARL RUN    /    UNDER THE SOUQ"
			D.label(_route_ui, Vector2(179, 16), title, 16, D.IVORY)


func _process(dt: float) -> void:
	if not is_instance_valid(_boom):
		_boom = get_node_or_null("Boom")
	if _boom and not UserSettings.reduced_motion:
		_clock += dt
		_boom.position.x = 29 + 42 * sin(_clock * 0.040)
		_boom.position.y = 2.35 + 0.19 * sin(_clock * 1.9)
		_boom.rotation.z = sin(_clock * 1.4) * 0.023
	advance_show(dt)


func advance_show(dt: float) -> void:
	if _show < 0:
		return
	_show += dt
	if _show > 8.0 or UserSettings.reduced_motion:
		if _stars:
			_stars.visible = false
		_show = -1.0
		return
	_stars.visible = true
	_stars.material_override.set_shader_parameter("clock", _show)


func _celebration() -> void:
	_stars = MeshInstance3D.new()
	_stars.name = "AlQaffal"
	_stars.visible = false
	_stars.custom_aabb = AABB(Vector3(-111, 0, 101), Vector3(222, 84, 72))
	_stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/world/corniche_stars.gdshader")
	_stars.material_override = material
	var rng := RandomNumberGenerator.new()
	rng.seed = 965
	var sparks := SurfaceTool.new()
	sparks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 40 if PostFX.quality() == "performance" else 86
	# Symmetric shells so either approach gets a front-row view.
	var corners := [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1),
		Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]
	for wave in 13:
		var width: float = [46, 72, 32, 59, 16][wave % 5]
		var height: float = [20, 28, 36, 23, 30][wave % 5]
		var hue: Color = [GOLD, D.CYAN, D.IVORY, Color("ff5423"), Color("55ffc6")][wave % 5]
		for side in [-1, 1]:
			var center := Vector3(width * side, height, 134 + rng.randf_range(-6, 7))
			for i in count:
				var aim := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
				var timing := Vector2(rng.randf_range(19, 32), wave * 0.52 + rng.randf_range(0, 0.1))
				sparks.set_uv2(timing)
				sparks.set_color(hue if i % 4 else D.IVORY)
				sparks.set_normal(aim)
				for uv in corners:
					sparks.set_uv(uv)
					sparks.add_vertex(center)
	_stars.mesh = sparks.commit()
	add_child(_stars)

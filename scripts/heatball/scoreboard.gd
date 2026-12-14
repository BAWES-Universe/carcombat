extends CanvasLayer

## Broadcast overlay. Projections in a split view belong to that seat's camera.
const COLORS := FurnaceBay.COLORS
const FACES := preload("res://scripts/ui/driver_faces.gd")
const D := preload("res://scripts/ui/race_instruments.gd")
const GOLD := D.GOLD
const INK := D.PANEL
var game
var _ui := Control.new()
var _voice := AudioStreamPlayer.new()
var _font := HudIcons.display_font()
var _clock := 0.0


func _ready() -> void:
	layer = 6
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_ui.draw.connect(_draw)
	_voice.bus = "SFX"
	_voice.volume_db = -4
	add_child(_voice)


func cue(id: String) -> void:
	if not AudioDirector.playback_enabled():
		return
	_voice.stream = AudioDirector.load_stream("heatball_" + id)
	_voice.play()


func celebrate(team: int) -> void:
	cue("goal")
	# Paired confetti cannons at the posts, in scoring colours.
	for x in [-1, 1]:
		var burst := CPUParticles3D.new()
		burst.one_shot = true
		burst.explosiveness = 1.0
		burst.lifetime = 1.95
		burst.amount = 200
		burst.position = game.goals[1 - team].pos + Vector3(12 * x, -3, 0)
		burst.direction = Vector3(-x, 1.3, -signf(burst.position.z))
		burst.spread = 42
		burst.initial_velocity_min = 12
		burst.initial_velocity_max = 34
		burst.gravity.y = -21
		burst.angular_velocity_max = 680
		burst.angular_velocity_min = -680
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.38, 0.15, 0.04)
		var mat := StandardMaterial3D.new()
		mat.emission_enabled = true
		mat.emission = COLORS[team]
		mat.emission_energy_multiplier = 2.0
		mesh.material = mat
		burst.mesh = mesh
		game.main.add_child(burst)
		burst.finished.connect(burst.queue_free)
		burst.emitting = true


func _process(delta: float) -> void:
	_clock += delta
	_ui.queue_redraw()


func _text(center: Vector2, s: String, size: int, color := Color.WHITE, font := _font) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	HudIcons.text(_ui, font, center + Vector2(-w * 0.5, size * 0.34), s, size, color, HORIZONTAL_ALIGNMENT_LEFT, -1, 4)


func _draw() -> void:
	var w := _ui.size.x
	var h: float = _ui.size.y / game.seats.size()
	if game.state == GameMode.ENDED:
		_results(_ui.size / 2)
		return
	for seat in game.seats.size():
		_ui.draw_set_transform(Vector2(0, h * seat))
		_view(seat, Vector2(w, h))
	_ui.draw_set_transform(Vector2.ZERO)
	if game.seats.size() == 2:
		_ui.draw_rect(Rect2(0, h - 2, w, 4), INK)


func _results(c: Vector2) -> void:
	_ui.draw_rect(Rect2(Vector2.ZERO, _ui.size), Color("080e18ea"))
	var win: Color = COLORS[game.winner] if game.winner >= 0 else GOLD
	_text(c - Vector2(0, 271), "HEATBALL    /    FURNACE BAY", 18, GOLD, D.SMALL)
	_text(c - Vector2(0, 207), ["CYAN WINS", "ORANGE WINS", "DRAW"][game.winner], 76, win)
	for team in 2:
		var x := -235 if team == 0 else 235
		var col: Color = COLORS[team]
		var mid := c + Vector2(x, 22)
		D.field(_ui, Rect2(mid - Vector2(223, 88), Vector2(446, 218)), INK, 0)
		D.plate(_ui, Rect2(mid - Vector2(223, 154), Vector2(446, 66)), col, col.darkened(0.3), 0)
		D.label(_ui, mid + Vector2(0, -121), str(game.score[team]), 52, D.INK)
		if team == game.winner:
			HudIcons.draw(_ui, "crown", mid + Vector2(-55, -121), 22, D.INK)
		for i in 4:
			var label: String = ["GOALS", "ASSISTS", "TOUCH", "KM/H"][i]
			_text(mid + Vector2(-47 + 73 * i, -58), label, 12, col, D.SMALL)
		for row in 2:
			var driver: int = team + 2 * row
			var y := -4 + row * 69
			var line := mid + Vector2(0, y)
			var st: Dictionary = game.stats[driver]
			_ui.draw_rect(Rect2(line - Vector2(211, 30), Vector2(422, 60)), Color(col, 0.1))
			var id: String = game.finish_ids[driver]
			if id:
				FACES.badge(_ui, id, Rect2(line + Vector2(-207, -22), Vector2(44, 44)))
				var name: String = game.names[driver]
				var width := _font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
				_text(line + Vector2(-124, -9), name, mini(21, int(1550.0 / maxf(width, 1.0))), col)
				_text(line + Vector2(-124, 12), CarRoster.info(id).driver, 14, D.IVORY)
			else:
				_text(line + Vector2(-149, 0), game.names[driver], 23, col)
			for i in 4:
				var n: int = [st.goals, st.assists, st.touches, st.fastest][i]
				_text(line + Vector2(-47 + 73 * i, 0), str(n), 27)
	if game is HeatballMode:
		_text(c + Vector2(0, 197), "SERIES     %d   -   %d" % game.series, 27, GOLD)
	else:
		_text(c + Vector2(0, 197), "REMATCH TO KEEP YOUR PARTY TOGETHER", 24, GOLD)
	var buttons := ["ENTER", "ESC"]
	if UITheme.using_pad():
		buttons = [UITheme.pad_label("A"), UITheme.pad_label("START")]
	UITheme.hint_row(_ui, c + Vector2(0, 269), buttons, ["REMATCH", "MENU"], D.IVORY, 17)


func _view(seat: int, size: Vector2) -> void:
	var cam: BallCamera = game.cameras[seat]
	var car: CarController = cam.target
	var team: int = car.get_meta("team")
	var col: Color = COLORS[team]
	var split := cam.split
	var c := size / 2
	# Each seat draws into its own rectangle. No global camera or canvas scale.
	var edge := 53 if split else 82
	D.plate(_ui, Rect2(0, size.y - edge, size.x, edge), Color(D.INK, 0), Color(D.INK, 0.32), 0)
	_markers(cam, size)
	var y := 27 if split else 40
	var b := Vector2(c.x, y)
	var half := 17 if split else 22
	for i in 2:
		var dir := -1 if i == 0 else 1
		var pos := b + Vector2(87 * dir, 0)
		var tint: Color = COLORS[i]
		var r := Rect2(pos - Vector2(33, half), Vector2(66, half * 2))
		D.plate(_ui, r, tint.lightened(0.2), tint.darkened(0.23), 8)
		D.label(_ui, pos, str(game.score[i]), 26 if split else 32, D.INK)
		if i == team:
			_triangle(pos + Vector2(0, half + 9), Vector2.UP, 7, D.INK)
			_triangle(pos + Vector2(0, half + 9), Vector2.UP, 5, tint)
	D.field(_ui, Rect2(b - Vector2(62, half + 3), Vector2(124, half * 2 + 6)), INK, 10)
	var seconds := ceili(maxf(0, game.time_left))
	var clock := "OT" if game.overtime else "%d:%02d" % [seconds / 60, seconds % 60]
	if game.state == GameMode.COUNTDOWN:
		clock = str(ceili(game.countdown_left))
	elif game.state == GameMode.PLAYING and game.flow.time_in_state < 0.55:
		clock = "GO!"
	var text_color := D.IVORY if seconds > 15 and clock.contains(":") else GOLD
	D.label(_ui, b, clock, 26 if split else 31, text_color)
	var label := "P%d" % (seat + 1) if split else "HEATBALL"
	var w := 61 if split else 157
	D.field(_ui, Rect2(21, y - 16, w, 32), INK)
	D.plate(_ui, Rect2(21, y - 16, 12, 32), col, col, 7)
	D.label(_ui, Vector2(25 + w * 0.5, y), label, 19, col)
	if car.has_meta("visual_variant"):
		FACES.badge(_ui, car.get_meta("visual_variant"), Rect2(24 + w, y - 20, 40, 40))
	_draw_gauge(car, size, split, col)
	var key := cam.controls.label("cam_target")
	var active := GOLD if cam.target_cam else D.STEEL
	var span := UITheme.PADS.width(key, 28)
	var origin := Vector2(21, size.y - 32)
	D.field(_ui, Rect2(origin - Vector2(0, 16), Vector2(span + 124, 32)), INK)
	UITheme.PADS.draw_key(_ui, origin + Vector2(span * 0.5 + 3, 0), key, active)
	D.label(_ui, origin + Vector2(span + 62, 0), "BALL CAM" if cam.target_cam else "CAR CAM", 13, D.IVORY, D.SMALL)
	if game.celebration > 0:
		var goal_color: Color = COLORS[game.scoring_team]
		var age := HeatballMode.CELEBRATION - float(game.celebration)
		var kick := pow(1.0 - clampf(age * 3.0, 0, 1), 3)
		_text(c - Vector2(0, 30), "GOAL!", (56 if split else 82) + roundi(kick * 26), goal_color)
		D.field(_ui, Rect2(c - Vector2(145, -11), Vector2(290, 40)), INK)
		D.label(_ui, c + Vector2(0, 31), "%s    %d KM/H" % [game.scorer, game.speed], 19, D.IVORY)
	elif game.state == GameMode.COUNTDOWN:
		var buttons := [cam.controls.label("jump"), cam.controls.label("boost"), cam.controls.label("powerslide")]
		var row := Vector2(c.x, size.y - 31)
		var width := 266.0
		for button in buttons:
			width += UITheme.PADS.width(button, 21)
		D.field(_ui, Rect2(row - Vector2(width * 0.5, 19), Vector2(width, 38)), INK)
		UITheme.hint_row(_ui, row, buttons, ["JUMP", "BOOST", "SLIDE"])
		if game.overtime:
			_text(c + Vector2(0, 24), "GOLDEN GOAL", 26, GOLD)


func _draw_gauge(car: CarController, size: Vector2, split: bool, col: Color) -> void:
	var r := 35 if split else 52
	var at := size - Vector2(r + 27, r + 22)
	var heat := clampf(car.heat / car.heat_max, 0, 1)
	var tint := D.CYAN if car.nitro_active else GOLD
	if heat < 0.15:
		tint = D.ALERT.lerp(D.IVORY, 0.2 + 0.2 * sin(_clock * 7))
	var speed := str(roundi(absf(car.speed_kmh)))
	var line := at - Vector2(r + 50, -r * 0.35)
	D.field(_ui, Rect2(line - Vector2(62, 18), Vector2(130, 36)), Color(D.INK, 0.88))
	D.label(_ui, line - Vector2(23, 0), speed, 23, D.IVORY)
	D.label(_ui, line + Vector2(20, 0), "KM/H", 11, col, D.SMALL)
	_ui.draw_circle(at, r + 7, Color(D.INK, 0.9), true, -1, true)
	HudIcons.ring(_ui, at, r, 6, 20, heat, tint, Color(D.STEEL, 0.25))
	HudIcons.draw(_ui, "heat", at - Vector2(0, 0.33 * r), 0.24 * r, tint)
	D.label(_ui, at + Vector2(0, 0.28 * r), str(roundi(car.heat)), 21 if split else 29, D.IVORY)


func _triangle(pos: Vector2, d: Vector2, r: float, color: Color) -> void:
	var v := d.orthogonal() * r
	_ui.draw_colored_polygon(PackedVector2Array([pos + d * r, pos - d * r * 0.65 + v, pos - d * r * 0.65 - v]), color)


func _markers(cam: BallCamera, size: Vector2) -> void:
	var bounds := Rect2(Vector2.ZERO, size).grow(-22)
	for other in game.cars:
		if other == cam.target:
			continue
		var top: Vector3 = other.global_position + Vector3.UP * 2.7
		if cam.is_position_behind(top):
			continue
		var q := cam.unproject_position(top)
		if bounds.has_point(q):
			_triangle(q, Vector2.DOWN, 10, INK)
			_triangle(q, Vector2.DOWN, 7, COLORS[other.get_meta("team")])
	var ball: Vector3 = game.ball.global_position
	if not cam.is_position_behind(ball):
		var p := cam.unproject_position(ball)
		if bounds.has_point(p):
			if cam.global_position.distance_to(ball) > 36:
				_ui.draw_arc(
					p,
					clampf(1050 / cam.global_position.distance_to(ball), 14, 30),
					0,
					TAU,
					40,
					Color(GOLD, 0.8),
					2,
					true
				)
			return
	# Clamp a directional indicator to this half-screen, including behind the driver.
	var local := cam.to_local(ball)
	var dir := Vector2(local.x, local.z if local.z > 0 else -local.y).normalized()
	var half := size / 2 - Vector2(47, 47)
	var edge := dir / maxf(absf(dir.x) / half.x, maxf(absf(dir.y) / half.y, 0.0001))
	var pos := size / 2 + edge
	_ui.draw_circle(pos, 13, INK)
	_ui.draw_circle(pos, 8, GOLD)
	_triangle(pos + dir * 20, dir, 7, GOLD)

extends CanvasLayer

## Broadcast overlay. Projections in a split view belong to that seat's camera.
const COLORS := FurnaceBay.COLORS
const GOLD := Color("ffcd55")
const INK := Color("091328ed")
var game
var _ui := Control.new()
var _voice := AudioStreamPlayer.new()
var _font := HudIcons.display_font()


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


func _process(_delta: float) -> void:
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
	_ui.draw_rect(Rect2(Vector2.ZERO, _ui.size), Color("05081bd6"))
	var win: Color = COLORS[game.winner]
	_text(c - Vector2(0, 271), "HEATBALL    /    FURNACE BAY", 21, GOLD, ThemeDB.fallback_font)
	_text(c - Vector2(0, 207), "CYAN WINS" if game.winner == 0 else "ORANGE WINS", 76, win)
	for team in 2:
		var x := -235 if team == 0 else 235
		var col: Color = COLORS[team]
		var mid := c + Vector2(x, 22)
		_ui.draw_rect(Rect2(mid - Vector2(223, 88), Vector2(446, 218)), INK)
		HudIcons.banner(_ui, Rect2(mid - Vector2(216, 154), Vector2(432, 66)), col, 8)
		_text(mid + Vector2(0, -121), str(game.score[team]), 52)
		for i in 4:
			var label: String = ["GOALS", "ASSISTS", "TOUCH", "KM/H"][i]
			_text(mid + Vector2(-47 + 73 * i, -58), label, 14, col, ThemeDB.fallback_font)
		for row in 2:
			var driver: int = team + 2 * row
			var y := -4 + row * 69
			var line := mid + Vector2(0, y)
			var st: Dictionary = game.stats[driver]
			_ui.draw_rect(Rect2(line - Vector2(211, 30), Vector2(422, 60)), Color(col, 0.1))
			_text(line + Vector2(-149, 0), game.names[driver], 23, col)
			for i in 4:
				var n: int = [st.goals, st.assists, st.touches, st.fastest][i]
				_text(line + Vector2(-47 + 73 * i, 0), str(n), 27)
	_text(c + Vector2(0, 197), "SERIES     %d   -   %d" % game.series, 27, GOLD)
	_text(c + Vector2(0, 269), "ENTER   REMATCH       /       ESC   MENU", 20, Color.WHITE)


func _view(seat: int, size: Vector2) -> void:
	var cam: BallCamera = game.cameras[seat]
	var car: CarController = cam.target
	var team: int = car.get_meta("team")
	var col: Color = COLORS[team]
	var split := cam.split
	var c := size / 2
	_markers(cam, size)
	# Score and a common match clock. The small arrow beneath your half marks your team.
	var y := 28 if split else 41
	var b := Vector2(c.x, y)
	HudIcons.banner(_ui, Rect2(b - Vector2(147, 21), Vector2(294, 42)), INK, 2)
	for i in 2:
		var dx := -112 if i == 0 else 112
		_ui.draw_rect(Rect2(b + Vector2(dx - 33, -21), Vector2(66, 42)), COLORS[i])
		_text(b + Vector2(dx, 0), str(game.score[i]), 35)
		if i == team:
			_triangle(b + Vector2(dx, 29), Vector2.UP, 10, col)
	var seconds := ceili(game.time_left)
	var clock := "OT" if game.overtime else "%d:%02d" % [seconds / 60, seconds % 60]
	if game.state == GameMode.COUNTDOWN:
		_text(b, str(ceili(game.countdown_left)), 36, GOLD)
	elif game.state == GameMode.PLAYING and game.flow.time_in_state < 0.55:
		_text(b, "GO!", 32, GOLD)
	else:
		_text(b, clock, 30, GOLD if seconds <= 15 else Color.WHITE)
	var label := "P%d" % (seat + 1) if split else "HEATBALL"
	_text(Vector2(50 if split else 99, y), label, 24, col)
	var r := 35 if split else 49
	var meter := size - Vector2(r + 30, r + 27)
	_ui.draw_circle(meter, r + 6, INK)
	HudIcons.ring(_ui, meter, r, 7, 20, car.heat / car.heat_max, GOLD, Color("344360"))
	HudIcons.draw(_ui, "heat", meter - Vector2(0, 12), 11, GOLD)
	_text(meter + Vector2(0, 10), str(roundi(car.heat)), 22)
	var pad := cam.controls.device() >= 0
	var key := "R3" if pad else ("C" if seat == 0 else "I")
	_text(
		Vector2(102, size.y - 31),
		"[ %s ]   %s CAM" % [key, "BALL" if cam.target_cam else "CAR"],
		16,
		GOLD if cam.target_cam else Color.WHITE,
		ThemeDB.fallback_font
	)
	if game.celebration > 0:
		_text(c - Vector2(0, 30), "GOAL!", 58 if split else 88, COLORS[game.scoring_team])
		_text(c + Vector2(0, 31), "%s    %d KM/H" % [game.scorer, game.speed], 22)
	elif game.state == GameMode.COUNTDOWN:
		var hint := (
			"SPACE  JUMP    /    SHIFT  BOOST    /    CTRL  SLIDE"
			if seat == 0
			else "L  JUMP    /    K  BOOST    /    J  SLIDE"
		)
		if pad:
			hint = "A  JUMP    /    B  BOOST    /    X  SLIDE"
		_text(Vector2(c.x, size.y - 29), hint, 16, Color.WHITE, ThemeDB.fallback_font)
		if game.overtime:
			_text(c + Vector2(0, 24), "GOLDEN GOAL", 26, GOLD)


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

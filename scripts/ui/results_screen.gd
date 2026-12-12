extends CanvasLayer
class_name ResultsScreen

## End-of-round results (#32): the top three cars on a 3D podium (CarStage, own world) over the
## dimmed arena, crown on the winner, and icon stats (skull = kills, wreck = deaths) for everyone.
## Created by CombatHUD when the round ends; GameMode's ENTER-to-restart flow is unchanged,
## and pad A (ui_accept) restarts too (#27) so a pad-only player is never stuck here.

var game

var _stage: CarStage
var _rect: TextureRect
var _overlay: Control
var _big: Font
var _font: Font
var _clock := 0.0
var _podium: Array = []        ## [{c, pos(Vector3)}] for name plates
var u := 1.0

const SLOTS := [   # rank -> (x, block height)
	[0.0, 2.0],
	[-4.3, 1.35],
	[4.3, 0.85],
]


func _ready() -> void:
	layer = 6
	_big = HudIcons.display_font()
	_font = ThemeDB.fallback_font
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.015, 0.01, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_stage = CarStage.new()
	_stage.name = "PodiumStage"
	var vs := Vector2(get_tree().root.size)   # real pixels (canvas_items stretch renders the UI at 1280x720)
	_stage.size = Vector2i(maxi(int(vs.x), 64), maxi(int(vs.y), 64))
	add_child(_stage)
	_stage.cam.fov = 40.0
	_stage.look(Vector3(0, 4.4, 13.5), Vector3(0, 1.25, 0))
	_stage.key.rotation_degrees = Vector3(-50, 20, 0)
	_rect = TextureRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.texture = _stage.get_texture()
	add_child(_rect)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_build_podium()


func _build_podium() -> void:
	# Floor disc + three blocks.
	_stage.add_disc(Vector3(0, -0.15, 0), 9.0, 0.3, Color(0.06, 0.045, 0.04), Color(0.55, 0.2, 0.04))
	var ranked: Array = game.standings() if game != null else []
	for i in mini(3, ranked.size()):
		var c = ranked[i]
		var x: float = SLOTS[i][0]
		var h: float = SLOTS[i][1]
		var accent: Color = Color(1.0, 0.78, 0.2) if i == 0 else (Color(0.8, 0.82, 0.86) if i == 1 else Color(0.8, 0.5, 0.3))
		_stage.add_block(Vector3(x, h * 0.5, 0), Vector3(3.6, h, 3.6), Color(0.1, 0.08, 0.07), Color.BLACK)
		_stage.add_block(Vector3(x, h + 0.03, 0), Vector3(3.7, 0.06, 3.7), accent * 0.35, accent * 0.35)
		var variant := "hero"
		var paint = null
		var vis = c.car.get_node_or_null("Visual")
		if vis != null:
			variant = vis.variant
			var pm = vis.get("_paint_mat")
			if pm != null:
				paint = pm.get_shader_parameter("paint_color")
		var yaw := PI + (0.55 if x < 0.0 else (-0.55 if x > 0.0 else 0.35))
		var car := _stage.add_car(variant, Vector3(x, h + 0.42, 0), yaw, paint)
		_podium.append({"c": c, "pos": Vector3(x, h, 1.8), "top": Vector3(x, h + 2.1, 0), "rank": i, "car": car})


func _unhandled_input(event: InputEvent) -> void:
	if game != null and game.state == GameMode.ENDED and event.is_action_pressed("ui_accept"):
		game.start_round()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_clock += delta
	# Slow victory spin on the winner.
	if _podium.size() > 0 and is_instance_valid(_podium[0].car):
		_podium[0].car.rotation.y += delta * 0.5
	var vs := Vector2(get_tree().root.size)
	if Vector2i(vs) != _stage.size and vs.x > 0:
		_stage.size = Vector2i(vs)
	_overlay.queue_redraw()


func _proj(p: Vector3, vp: Vector2) -> Vector2:
	var sp := _stage.cam.unproject_position(p)
	return sp * (vp / Vector2(_stage.size))


func _draw_overlay() -> void:
	var vp := _overlay.size
	u = clampf(vp.y / 1080.0, 0.5, 2.0)
	var ci := _overlay
	var w = game.winner if game != null else null
	# Title banner.
	var title := "ROUND OVER"
	var tc := HudIcons.BONE
	if w != null:
		title = "VICTORY" if w == game.player else "%s WINS" % w.display_name
		tc = HudIcons.BONE if w == game.player else w.color.lightened(0.35)
	var bw := 760.0 * u
	HudIcons.banner(ci, Rect2(vp.x * 0.5 - bw * 0.5, 40.0 * u, bw, 110.0 * u), Color(HudIcons.BLOOD, 0.92), 9, 0.3)
	HudIcons.text(ci, _big, Vector2(0, 122.0 * u), title, int(80.0 * u), tc, HORIZONTAL_ALIGNMENT_CENTER, vp.x, int(10 * u))
	# Name plates + rank numbers under each podium car; crown over the winner.
	for e in _podium:
		var c = e.c
		var pp := _proj(e.pos, vp)
		var rank: int = e.rank + 1
		var rc: Color = Color(1.0, 0.8, 0.2) if rank == 1 else (Color(0.85, 0.87, 0.9) if rank == 2 else Color(0.85, 0.55, 0.35))
		HudIcons.text(ci, _big, Vector2(pp.x - 60.0 * u, pp.y + 72.0 * u), str(rank), int(64.0 * u), rc,
			HORIZONTAL_ALIGNMENT_CENTER, 120.0 * u, int(8 * u))
		var nm: String = c.display_name
		var nw := _big.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, int(30.0 * u)).x
		var plate := Rect2(pp.x - nw * 0.5 - 30.0 * u, pp.y + 92.0 * u, nw + 60.0 * u, 50.0 * u)
		HudIcons.banner(ci, plate, Color(HudIcons.INK, 0.85), 20 + rank, 0.3)
		ci.draw_rect(Rect2(plate.position.x + 12.0 * u, plate.position.y + 9.0 * u, 6.0 * u, 32.0 * u), c.color)
		HudIcons.text(ci, _big, Vector2(pp.x - nw * 0.5 + 6.0 * u, plate.position.y + 37.0 * u), nm, int(30.0 * u),
			c.color.lightened(0.35))
		# Kills / deaths icons under the plate.
		var sy := plate.end.y + 26.0 * u
		HudIcons.draw(ci, "skull", Vector2(pp.x - 52.0 * u, sy), 14.0 * u, HudIcons.BONE)
		HudIcons.text(ci, _big, Vector2(pp.x - 34.0 * u, sy + 11.0 * u), str(c.kills), int(30.0 * u), HudIcons.BONE)
		HudIcons.draw(ci, "wreck", Vector2(pp.x + 28.0 * u, sy), 14.0 * u, Color(0.75, 0.75, 0.75))
		HudIcons.text(ci, _big, Vector2(pp.x + 48.0 * u, sy + 11.0 * u), str(c.deaths), int(30.0 * u), Color(0.8, 0.8, 0.8))
		if rank == 1:
			var tp := _proj(e.top, vp)
			var bob := sin(_clock * 2.5) * 6.0 * u
			HudIcons.draw(ci, "crown", tp + Vector2(0, -30.0 * u + bob), 40.0 * u, Color(1.0, 0.8, 0.2))
	# Everyone else: compact icon rows bottom-left.
	var ranked: Array = game.standings() if game != null else []
	var y := vp.y - 60.0 * u - 44.0 * u * maxf(ranked.size() - 3, 0)
	for i in range(3, ranked.size()):
		var c = ranked[i]
		HudIcons.banner(ci, Rect2(40.0 * u, y - 30.0 * u, 380.0 * u, 40.0 * u), Color(HudIcons.INK, 0.7), 40 + i, 0.3)
		HudIcons.text(ci, _big, Vector2(56.0 * u, y), str(i + 1), int(24.0 * u), Color(1, 1, 1, 0.7))
		ci.draw_rect(Rect2(90.0 * u, y - 22.0 * u, 5.0 * u, 26.0 * u), c.color)
		HudIcons.text(ci, _big, Vector2(104.0 * u, y), c.display_name, int(24.0 * u), c.color.lightened(0.3))
		HudIcons.draw(ci, "skull", Vector2(276.0 * u, y - 9.0 * u), 11.0 * u, HudIcons.BONE)
		HudIcons.text(ci, _big, Vector2(292.0 * u, y), str(c.kills), int(24.0 * u), HudIcons.BONE)
		HudIcons.draw(ci, "wreck", Vector2(346.0 * u, y - 9.0 * u), 11.0 * u, Color(0.75, 0.75, 0.75))
		HudIcons.text(ci, _big, Vector2(364.0 * u, y), str(c.deaths), int(24.0 * u), Color(0.8, 0.8, 0.8))
		y += 44.0 * u
	# Footer: ENTER keycap + play glyph = play again.
	var pulse := 0.65 + 0.35 * sin(_clock * 4.0)
	var k := Rect2(vp.x - 300.0 * u, vp.y - 92.0 * u, 150.0 * u, 52.0 * u)
	ci.draw_rect(k.grow(3.0 * u), Color(HudIcons.INK, 0.9))
	ci.draw_rect(k, Color(HudIcons.BONE, pulse))
	HudIcons.text(ci, _font, Vector2(k.position.x, k.position.y + 36.0 * u), "ENTER / A", int(24.0 * u), HudIcons.INK,
		HORIZONTAL_ALIGNMENT_CENTER, k.size.x, 0)
	HudIcons.draw(ci, "play", Vector2(k.end.x + 50.0 * u, k.get_center().y), 24.0 * u, HudIcons.HOT)

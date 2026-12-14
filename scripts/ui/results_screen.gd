extends CanvasLayer
class_name ResultsScreen

## A photo finish in a separate stage. Capture standings once so a remote player
## leaving the server can't erase their result while the podium is on screen.
const D := preload("res://scripts/ui/race_instruments.gd")
const PASS := preload("res://scripts/game/driver_pass.gd")
const ALBUM := preload("res://scripts/ui/night_album.gd")
const NIGHT := preload("res://scripts/game/night_shift.gd")
const INVITED := preload("res://scripts/game/challengers.gd")
const FACES := preload("res://scripts/ui/driver_faces.gd")
var _art: Texture2D
var _receipt: Dictionary = {}
var _cup_rect := Rect2()
var _page := 0
var _page_timer := 0.0
var _rematch_rect := Rect2()
var _page_rect := Rect2()
const SLOTS := [Vector2(0, 2), Vector2(-4.45, 1.3), Vector2(4.45, 0.85)]
const MEDALS := [D.GOLD, Color("c9eaff"), Color("f78855")]

var game
var _stage: CarStage
var _rect: TextureRect
var _overlay: Control
var _clock := 0.0
var _podium: Array = []
var _rows: Array = []
var _headline := "ROUND OVER"
var _accent := D.IVORY
var _map_name := ""
var _bounty := false
var _duos := false
var _local_places: Array[Dictionary] = []
var _cup_points: Array = []
var _champion := ""
var _cup_driver := ""
var _crowned := false
var _backdrop: Control


func _ready() -> void:
	layer = 6
	var wall := Control.new()
	wall.set_anchors_preset(Control.PRESET_FULL_RECT)
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wall.draw.connect(_draw_wall.bind(wall))
	wall.resized.connect(wall.queue_redraw)
	add_child(wall)
	_stage = CarStage.new()
	_stage.name = "PodiumStage"
	add_child(_stage)
	_resize()
	_stage.cam.fov = 40.0
	_stage.look(Vector3(0, 4.5, 14.5), Vector3(0, 1.38, 0))
	_stage.key.rotation_degrees = Vector3(-45, 20, 0)
	_stage.key.shadow_enabled = true
	_stage.key.directional_shadow_max_distance = 25
	# Keep the animated print between the static lamps and the 3D podium.
	_backdrop = Control.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.draw.connect(_draw_champion)
	add_child(_backdrop)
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


## Cars share bodywork with generic bots. Only credit a chosen driver or a
## named rival, and use the server selection online (the spawn paint is stale).
func _driver_id(c, vis) -> String:
	if not vis is CarVisual or vis.variant not in CarRoster.ORDER:
		return ""
	var id: String = vis.variant
	if c.has_meta("challenger"):
		return c.get_meta("challenger")
	if game is OnlineMode:
		var net: String = c.get_meta("net_car", "")
		if c.has_meta("bot_driver"):
			return id if c.get_meta("bot_driver") == id else ""
		return id if CarRoster.valid_wire(net) and CarRoster.from_wire(net) == id else ""
	if c.car.get_meta("visual_variant", "") != id:
		return ""
	return id if c.is_player or c.display_name == CarRoster.info(id).driver else ""


func _resize() -> void:
	var size := Vector2(get_tree().root.size)
	if size.x > 0 and size.y > 0:
		var capped := Vector2i(size * minf(1, 1080.0 / size.y))
		if _stage.size != capped:
			_stage.size = capped


func _build_podium() -> void:
	if not game:
		return
	if game.map:
		_map_name = game.map.display_name.to_upper()
	var round_log = game.main.get_node_or_null("Intermission") if game.main else null
	if round_log:
		_receipt = round_log.finish().duplicate()
	if _receipt.get("duel", false):
		_map_name = "NIGHT SHIFT    /    " + _map_name
		if game.winner == null:
			_headline = "DEAD HEAT"
	if not _receipt.get("chapter", "").is_empty():
		_art = load("res://assets/night/%s.webp" % _receipt.variant)
		game.reading_chapter = true
		_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
		AudioDirector.play_ending()
	_bounty = game.mode_id() == "bounty"
	_duos = game.mode_id() == "duos"
	if _duos:
		_map_name = "DUST DUOS    /    " + _map_name
	elif game.mode_id() == "royale":
		_map_name = "DUST CROWN    /    " + _map_name
	if _bounty:
		_map_name = "BOUNTY   /   " + _map_name
	if game.winner:
		var won: bool = game.winner == game.player
		_headline = "VICTORY" if won else str(game.winner.display_name).left(16) + " WINS"
		_accent = D.GOLD if won else game.winner.color.lightened(0.3)
	if not game is OnlineMode and game.mode_id() in ["royale", "duos"] and game.get("seats") is Array:
		for c in game.seats:
			_local_places.append({"place": game.score_for(c), "kos": c.kills, "color": c.color})
		if _duos:
			_headline = "DUO VICTORY" if _local_places[0].place == 1 else "DUO #%02d" % _local_places[0].place
			_accent = D.GOLD if _local_places[0].place == 1 else D.CYAN
		elif game.winner in game.seats:
			_headline = "PLAYER %d WINS" % (game.seats.find(game.winner) + 1)
		if game.options.has("split_cup"):
			_cup_points = preload("res://scripts/game/split_cup.gd").scores(game)
			_headline = "CUP TIED" if _cup_points[0] == _cup_points[1] else (
				"PLAYER %d WINS CUP" % (1 if _cup_points[0] > _cup_points[1] else 2))
			_map_name = "FINAL CALL    /    " + game.map.display_name.to_upper()
	var victor = game.winner
	if game is OnlineMode and game.session:
		var gm = game.session.game_match()
		victor = game.combatant_by_net_id(int(gm.winner_mp.unwrap())) if gm and gm.winner_mp.is_some() else null
		if gm and gm.winner_team.is_some():
			victor = null
			var team := int(gm.winner_team.unwrap())
			_headline = "TEAM VICTORY" if team == game.player.team else "TEAM DEFEAT"
			_accent = OnlineMode.TEAM_COLORS.get(team, D.IVORY)
			if game.mode_id() == "duos":
				_headline = "DUO VICTORY" if team == game.player.team else "DUO %02d WINS" % team
				_accent = preload("res://scripts/game/duos.gd").color(team)
	if _receipt.get("tour", -1) == 2:
		_headline = "CUP CHAMPION" if _receipt.cup else "TOUR COMPLETE"
		_accent = D.GOLD if _receipt.cup else D.CYAN
		# The driver who won this stage needn't be the one who won the cup.
		if _receipt.cup:
			victor = game.player
	for c in game.standings():
		var i := _rows.size()
		var vis = c.car.get_node_or_null("Visual") if is_instance_valid(c.car) else null
		var id := _driver_id(c, vis)
		if i == 0 and c == victor:
			_crowned = true
			_champion = id
		elif c == victor and _receipt.get("cup", false) and not id.is_empty():
			_cup_driver = id
			_headline = CarRoster.info(id).driver + " WINS CUP"
		_rows.append(
			{
				"driver": str(c.display_name),
				"place": maxi(1, game.score_for(c)) if _duos else i + 1,
				"face": id,
				"color": c.color,
				"score": game.score_for(c) if _bounty else c.kills,
				"deaths": game.bounty.deaths_for(c) if _bounty else c.deaths,
				"local": c.is_player
			}
		)
		if i >= (2 if _duos else SLOTS.size()):
			continue
		var x: float = SLOTS[i].x
		if _duos or _receipt.get("duel", false):
			x = -2.35 if i == 0 else 2.35
		var h: float = SLOTS[i].y
		if _duos or _headline == "DEAD HEAT":
			h = 1.65
		var accent: Color = D.GOLD if _duos else MEDALS[i]
		var steel := Color("212b37")
		_stage.add_block(Vector3(x, h * 0.5 - 1, 0), Vector3(4.15, h + 1.8, 4.15), D.INK)
		_stage.add_block(Vector3(x, h - 0.04, 0), Vector3(4.23, 0.12, 4.23), steel)
		_stage.add_block(Vector3(x, h - 0.16, 0), Vector3(4.18, 0.065, 4.18), steel, accent)
		for side in [-1, 1]:
			_stage.add_block(
				Vector3(x + side * 1.9, h - 0.80, 2.09), Vector3(0.06, 1.1, 0.03), steel, accent.darkened(0.58)
			)
		var variant := "hero"
		var paint = null
		if vis != null:
			variant = vis.variant
			var pm = vis.get("_paint_mat")
			if pm != null:
				paint = pm.get_shader_parameter("paint_color")
		var yaw := PI + (0.5 if x < 0 else (-0.5 if x > 0 else 0.4))
		var car := _stage.add_car(variant, Vector3(x, h + 0.44, 0), yaw, paint)
		if vis is CarVisual and vis.pearl and car is CarVisual:
			car.set_pearl(true)
		if vis is CarVisual and vis.night and car is CarVisual:
			car.set_night(true)
		if car is CarVisual and INVITED.guest(id):
			INVITED.livery(car, id)
			if c.team:
				car.set_team_accent(c.color)
		_podium.append({"pos": Vector3(x, h, 2.1), "top": Vector3(x, h + 2.1, 0), "car": car})


func _close_story() -> void:
	if not _art:
		return
	_art = null
	game.reading_chapter = false
	AudioDirector.stop_ending()
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_clock = 0


func _exit_tree() -> void:
	if _art:
		AudioDirector.stop_ending()
		if is_instance_valid(game):
			game.reading_chapter = false


func _process(delta: float) -> void:
	_clock += delta
	if _art:
		_overlay.queue_redraw()
		return
	_page_timer += delta
	if _page_timer > 3.5:
		_page_timer = 0
		_page = (_page + 1) % _pages()
	if not _podium.is_empty() and not UserSettings.reduced_motion:
		_podium[0].car.rotation.y += delta * 0.33
	_resize()
	if not _champion.is_empty():
		_backdrop.queue_redraw()
	_overlay.queue_redraw()


func _proj(p: Vector3, vp: Vector2) -> Vector2:
	return _stage.cam.unproject_position(p) * (vp / Vector2(_stage.size))


func _draw_champion() -> void:
	if _art or _champion.is_empty():
		return
	var scale_ui := clampf(_backdrop.size.y / 720.0, 0.5, 3.0)
	var vp := _backdrop.size / scale_ui
	var center := _proj(_podium[0].top, vp).x
	var accent: Color = INVITED.info(_champion).accent
	_backdrop.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * scale_ui)
	D.plate(_backdrop, Rect2(center - 184, 0, 368, 330), Color(accent, 0.32), Color(accent, 0), 62)
	FACES.figure(_backdrop, _champion, Rect2(center - 142, 9, 284, 284), _clock)
	D.plate(_backdrop, Rect2(center - 152, 201, 304, 92), Color(D.INK, 0), D.INK, 0)
	D.plate(_backdrop, Rect2(center - 152, 293, 304, 78), D.INK, Color(D.INK, 0), 0)


func _draw_wall(ci: Control) -> void:
	var size := ci.size
	if not size.x or not size.y:
		return
	var mid := size.x * 0.5
	var hue := Color("364e63")
	D.plate(ci, Rect2(0, 0, size.x, size.y * 0.55), D.INK, hue, 0)
	D.plate(ci, Rect2(0, size.y * 0.55, size.x, size.y * 0.45), hue, D.INK, 0)
	# Banks of lamps shine down through the haze in the team's colors.
	for side in [-1, 1]:
		for i in 5:
			var x: float = mid + side * size.x * (0.17 + 0.063 * i)
			var y := size.y * (0.125 + i * 0.023)
			var color := D.GOLD if not i else D.CYAN
			var lamp := Vector2(x, y)
			var floor_at: Vector2 = lamp + Vector2(-side * 0.08 * size.x, size.y * 0.56)
			var spread := size.x * 0.057
			var cone := PackedVector2Array(
				[
					lamp - Vector2(12, 0),
					lamp + Vector2(12, 0),
					floor_at + Vector2(spread, 0),
					floor_at - Vector2(spread, 0)
				]
			)
			var bright := Color(color, 0.4)
			var clear := Color(color, 0)
			ci.draw_polygon(cone, PackedColorArray([bright, bright, clear, clear]))
			for ring in range(7, 0, -1):
				ci.draw_circle(Vector2(x, y), 9 * ring, Color(color, 0.055))
			for light in 4:
				ci.draw_rect(Rect2(x - 15 + light * 8, y - 1, 6, 3), D.IVORY)
	D.plate(
		ci,
		Rect2(mid - size.x * 0.18, 0, size.x * 0.36, size.y * 0.7),
		Color(D.HOT, 0.55),
		Color(D.HOT, 0),
		size.x * 0.10
	)
	for i in 24:
		var y := size.y * (0.215 + i * 0.012)
		ci.draw_line(Vector2(0, y), Vector2(size.x, y), Color(D.INK, 0.24), 2)
	D.plate(ci, Rect2(0, 0, size.x, size.y * 0.24), Color(D.INK, 0.87), Color(D.INK, 0), 0)


func _draw_overlay() -> void:
	var ci := _overlay
	var scale_ui := clampf(ci.size.y / 720.0, 0.5, 3.0)
	var vp := ci.size / scale_ui
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * scale_ui)
	var mid := vp.x * 0.5
	if _art:
		ci.draw_rect(Rect2(Vector2.ZERO, vp), D.INK)
		ci.draw_set_transform(Vector2((mid - 640) * scale_ui, 0), 0, Vector2.ONE * scale_ui)
		var reward := "NIGHT PAINT UNLOCKED    /    GARAGE" if _receipt.wrap else "STORY SAVED    /    NIGHT SHIFT"
		if not _receipt.saved:
			reward = "PROFILE COULD NOT BE SAVED"
		ALBUM.read(ci, _art, _receipt.variant, _receipt.chapter, _clock, reward)
		return
	var entrance := 0.0 if UserSettings.reduced_motion else pow(1 - minf(1, _clock * 2.7), 3)
	for i in range(0 if UserSettings.reduced_motion else 56):
		var seed_x := fmod(i * 253.71, vp.x)
		var y := fposmod(571 - 21.1 * i - _clock * (27 + i % 6 * 6), 571)
		var x := seed_x + 25 * sin(0.8 * _clock + i)
		var hot := Color(D.GOLD, 0.48 + 0.45 * sin(i + _clock * 3))
		ci.draw_line(Vector2(x, y), Vector2(x + 1, y - 3), hot, 1 + i % 2, true)
	D.plate(ci, Rect2(0, vp.y - 290, vp.x, 130), Color(D.INK, 0), D.INK, 0)
	ci.draw_rect(Rect2(0, vp.y - 160, vp.x, 160), D.INK)
	var title := Vector2(mid, 80 - entrance * 60)
	var px := mini(68, int(970 / maxf(1, _headline.length())))
	if not _champion.is_empty():
		var bio := INVITED.info(_champion)
		var center := _proj(_podium[0].top, vp).x
		var at := Vector2((center - 144) * 0.5, 153)
		# Story plates already name the driver. A network plate uses a handle.
		var subject: String = bio.role.to_upper() if INVITED.guest(_champion) else (
			bio.name if _rows[0].driver == bio.driver else bio.driver)
		HudIcons.draw(ci, "crown", at - Vector2(0, 36), 18, D.GOLD)
		D.label(ci, at, subject, 38, D.IVORY, null, 4)
		D.label(ci, at + Vector2(0, 33), "%02d    /    %s" % [bio.number, bio.district], 18, bio.accent, D.SMALL, 4)
		title = Vector2((center + 144 + vp.x) * 0.5, 158 - entrance * 36)
		var width := HudIcons.display_font().get_string_size(_headline, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		px = clampi(int(px * (vp.x - center - 180) / maxf(1, width)), 20, px)
	elif not _cup_driver.is_empty():
		# Separate the series winner from the order of this race.
		FACES.badge(ci, _cup_driver, Rect2(mid - 343, 12, 106, 106))
		HudIcons.draw(ci, "crown", Vector2(mid - 372, 58), 20, D.GOLD)
	D.label(ci, title - Vector2(0, 48), _map_name, 16, _accent, D.SMALL, 4)
	D.label(ci, title + Vector2(2, 4), _headline, px, D.INK)
	D.label(ci, title, _headline, px, D.IVORY, null, 4)
	for i in _podium.size():
		var item: Dictionary = _podium[i]
		var p := _proj(item.pos, vp)
		p.y += 60 + entrance * 75
		if not i and _crowned and _champion.is_empty():
			var bob := 0.0 if UserSettings.reduced_motion else sin(_clock * 3) * 4
			var crown := _proj(item.top, vp) + Vector2(0, -13 + bob)
			HudIcons.draw(ci, "crown", crown, 27, D.GOLD)
		_draw_plate(i, p, 262)
	var extras := _rows.size() - _podium.size()
	var start := _page * 5
	var cols := mini(5, extras - start)
	for i in cols:
		var width := minf(196, (vp.x - 170) / cols - 9)
		var x := mid + (i - (cols - 1) * .5) * (width + 9)
		_draw_plate(i + _podium.size() + start, Vector2(x, vp.y - 130), width)
	if _pages() > 1:
		var nav := Rect2(vp.x - 112, vp.y - 150, 96, 43)
		_page_rect = Rect2(nav.position * scale_ui, nav.size * scale_ui)
		D.field(ci, nav, Color("183048"))
		D.label(ci, nav.get_center(), "%d / %d    >" % [_page + 1, _pages()], 18, D.CYAN)
	var y := vp.y - 31
	var next := "REMATCH"
	if _local_places.size() == 2:
		# Both placements stay visible while the other 30 drivers page past.
		var center := Vector2(mid, vp.y - 78)
		var caption := "FINAL CALL" if _cup_points else ("%d DUOS" % (_rows.size() / 2) if _duos else "%d DRIVERS" % _rows.size())
		D.label(ci, center, caption, 20, D.GOLD)
		for i in 2:
			var data := _local_places[i]
			var badge := center + Vector2((-1 if i == 0 else 1) * minf(vp.x * 0.27, 310.0), 0)
			var bg := Rect2(badge - Vector2(154, 17), Vector2(308, 34))
			D.field(ci, bg, Color("172837"))
			ci.draw_rect(Rect2(bg.position, Vector2(5, 34)), data.color)
			var metric := "%d PTS" % _cup_points[i] if _cup_points else "%02d KO" % data.kos
			D.label(ci, badge, "P%d     /     #%02d     /     %s" % [i + 1, data.place, metric], 22, data.color.lightened(.22))
		if _cup_points:
			next = "NEW CUP"
		elif _receipt.get("saved", false):
			D.label(ci, Vector2(mid, y), "+%d XP" % _receipt.gain, 21, D.GOLD)
	elif not _receipt.is_empty():
		var place: int = _receipt.place
		var tour: int = _receipt.tour
		var pos := Vector2(mid, vp.y - 80)
		ci.draw_rect(Rect2(44, pos.y - 18, vp.x - 88, 36), Color("172635"))
		if _receipt.duel:
			var result := "REMATCH FOR NIGHT PAINT" if not PASS.has_wrap(_receipt.variant) else "RIVAL DUEL"
			if game.winner == game.player:
				result = "CLEAN WIN" if _receipt.clean else "DUEL WON"
				result += "    /    " + NIGHT.time_label(_receipt.ms)
			elif game.winner == null:
				result = "DRAW    /    NO WINNER"
			var scores := "DAMAGE     %d   –   %d" % [game.damage_score(game.player), game.damage_score(game.bots[0])]
			D.label(ci, pos - Vector2(372, 0), result, 21, D.GOLD)
			D.label(ci, pos, scores, 21, D.IVORY)
			var pb := PASS.record(_receipt.variant, "fastest")
			var record := ("NEW BEST    " if _receipt.personal_best else "BEST    ") + NIGHT.time_label(pb)
			D.label(ci, pos + Vector2(362, 0), record if pb else "FIRST TO TWO", 21, D.CYAN)
			_cup_rect = Rect2(193, y - 22, 174, 44)
			UITheme.prompt(ci, Vector2(200, y), "X" if UITheme.using_pad() else "C", "FINAL CALL", D.GOLD)
			_cup_rect = Rect2(_cup_rect.position * scale_ui, _cup_rect.size * scale_ui)
		elif tour >= 0:
			var left := "FINAL CALL    /    %d OF 3" % [tour + 1]
			var right := (
				"NEXT    /    " + str(PASS.CUP[tour + 1].place)
				if tour < 2
				else ("CUP WON" if _receipt.cup else "20 FOR THE CUP")
			)
			D.label(ci, pos - Vector2(340, 0), left, 21, D.IVORY)
			D.label(
				ci,
				pos,
				"#%d    +%d PTS      /      %d TOTAL" % [place, PASS.points_for(place), _receipt.points],
				22,
				D.GOLD
			)
			D.label(ci, pos + Vector2(340, 0), right, 21, D.CYAN)
			next = "NEXT STAGE" if tour < 2 else "RACE AGAIN"
		else:
			var contract: String = _receipt.goal
			if _receipt.award:
				contract += "     +40 XP"
			var finish := "#%d    /    %d DRIVERS" % [place, _rows.size()]
			if _duos:
				finish = "#%d    /    %d DUOS" % [place, _rows.size() / 2]
			D.label(ci, pos - Vector2(365, 0), finish, 22, D.GOLD)
			D.label(ci, pos, contract, 20, D.CYAN if _receipt.award else D.STEEL)
			D.label(
				ci,
				pos + Vector2(375, 0),
				"WINS   %02d      /      CUPS   %02d" % [PASS.value("wins"), PASS.value("cups")],
				20,
				D.IVORY
			)
		var level: int = 1 + int(_receipt.before / PASS.TIER)
		var current: int = _receipt.before + roundi(_receipt.gain * clampf((_clock - .2) / 1.4, 0, 1))
		var gained := "+%d XP" % _receipt.gain
		if _receipt.saved and current / PASS.TIER >= level:
			gained = "PEARL UNLOCKED" if level == 1 else "RANK UP"
		if _receipt.get("pearl_run", false):
			gained = "PEARL RUN   +100 XP"
		if not _receipt.saved:
			gained = "PRACTICE"
		D.label(ci, Vector2(mid - 218, y), gained, 20, D.GOLD)
		ci.draw_rect(Rect2(mid - 126, y - 4, 256, 8), Color("36495b"))
		ci.draw_rect(Rect2(mid - 126, y - 4, 256.0 * (current % PASS.TIER) / PASS.TIER, 8), D.GOLD)
		D.label(ci, Vector2(mid + 204, y), "REP   %02d" % (1 + current / PASS.TIER), 22, D.IVORY)
	var btn := Rect2(vp.x - 242, y - 22, 195, 44)
	_rematch_rect = Rect2(btn.position * scale_ui, btn.size * scale_ui)
	D.field(ci, btn, Color("233951"))
	if _local_places.size() == 2:
		UITheme.pair_prompt(ci, Vector2(163, y), game.cameras, "ESC", "START", "MENU", D.IVORY)
		UITheme.pair_prompt(ci, btn.get_center(), game.cameras, "ENTER", "A", next)
	else:
		var pad := UITheme.using_pad()
		UITheme.prompt(ci, Vector2(47, y), "START" if pad else "ESC", "MENU")
		UITheme.prompt(ci, btn.position + Vector2(18, 22), "A" if pad else "ENTER", next, D.GOLD)


func _pages() -> int:
	return maxi(1, ceili((_rows.size() - _podium.size()) / 5.0))


func _unhandled_input(event: InputEvent) -> void:
	if game == null or game.state != GameMode.ENDED or not event.is_pressed() or event.is_echo():
		return
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	if _art:
		if event.is_action_pressed("ui_accept") or click:
			get_viewport().set_input_as_handled()
			game._enter_was = true
			_close_story()
		return
	if _receipt.get("duel", false) and (
		(event is InputEventKey and event.keycode == KEY_C)
		or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_X)
		or (click and _cup_rect.has_point(event.position))
	):
		get_viewport().set_input_as_handled()
		var next := PASS.checkpoint(_receipt.variant)
		# Carry the actual rematch paint as the duel may just have unlocked it.
		var body := game.player.car.get_node_or_null("Visual") as CarVisual
		if body:
			var earned := bool(_receipt.get("wrap", false)) and not body.pearl
			next.garage_ids = [_receipt.variant]
			next.garage_finishes = ["NIGHT" if body.night or earned else ("PEARL" if body.pearl else "FACTORY")]
		MatchMenu.launch.call_deferred(get_tree(), next)
		return
	if (
		_pages() > 1
		and (
			event.is_action_pressed("ui_right")
			or event.is_action_pressed("ui_left")
			or (click and _page_rect.has_point(event.position))
		)
	):
		_page_timer = 0
		_page = posmod(_page + (-1 if event.is_action_pressed("ui_left") else 1), _pages())
		get_viewport().set_input_as_handled()
		return
	# GameMode polls keyboard Enter offline. The online mode has no input polling.
	if (
		((game is OnlineMode or event is InputEventJoypadButton or _local_places) and event.is_action_pressed("ui_accept"))
		or (click and _rematch_rect.has_point(event.position))
	):
		get_viewport().set_input_as_handled()
		game.start_round()


func _draw_plate(i: int, p: Vector2, width: float) -> void:
	var ci := _overlay
	var row: Dictionary = _rows[i]
	var medal: Color = MEDALS[row.place - 1] if row.place <= 3 else D.STEEL
	if _headline == "DEAD HEAT":
		medal = D.STEEL
	var winner := i < _podium.size()
	var height := 70 if winner else 52
	var box := Rect2(p - Vector2(width, height) * 0.5, Vector2(width, height))
	D.field(ci, box, Color("172535") if not row.local else Color("193642"), 11)
	var tab := Rect2(box.position, Vector2(50 if winner else 38, height))
	D.plate(ci, tab, medal, medal.darkened(0.3), 11)
	D.label(ci, tab.get_center(), "=" if _headline == "DEAD HEAT" else str(row.place), 34 if winner else 26, D.INK)
	var left := tab.end.x
	if row.face != "" and width >= 190:
		var side := 60 if winner else 36
		FACES.badge(ci, row.face, Rect2(left, p.y - side * 0.5, side, side))
		left += side
	var label := str(row.driver).left(12)
	var px := 22 if winner else 16
	var span := HudIcons.display_font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	px = clampi(int(px * (box.end.x - left - 17) / maxf(1, span)), 10, px)
	var x := (left + box.end.x - 10) * 0.5
	D.label(ci, Vector2(x, p.y - height * 0.2), label, px, row.color.lightened(0.48))
	var stats := Vector2(x, p.y + height * 0.22)
	HudIcons.draw(ci, "crown" if _bounty else "skull", stats - Vector2(44, 0), 10, D.GOLD)
	D.label(ci, stats - Vector2(20, 0), str(row.score), 17, D.IVORY)
	HudIcons.draw(ci, "wreck", stats + Vector2(15, 0), 10, D.STEEL)
	D.label(ci, stats + Vector2(40, 0), str(row.deaths), 17, D.STEEL)
	if row.local:
		ci.draw_line(Vector2(box.position.x, box.end.y), box.end - Vector2(11, 0), D.CYAN, 2)

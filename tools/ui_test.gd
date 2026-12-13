extends SceneTree
# UI smoke test for the visual-first interface (#32). Headless-safe:
#   godot --headless --path . -s tools/ui_test.gd      (exit code = failures)
# Instances the front end (FrontEnd over Muse's TitleScreen), walks the car select through every
# variant, confirms a car (real Armor/Speed modifiers), runs the combat HUD with specials, kills,
# pickups and hits, ends the round into the 3D results podium, restarts, and draws every glyph.

var _scene
var _game
var _front
var _fails := 0
var _step := 0
var _wait := 0
var _chosen := "scrap"
var _glyphs: Control


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"title_screen": true, "bots": 3, "countdown": 0.2, "hitstop": false}
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	if _wait > 0:
		_wait -= 1
		return false
	_wait = 5
	match _step:
		0:
			_game = _scene.get_node_or_null("Game")
			_front = _scene.get_node_or_null("TitleScreen")
			_check(_game != null, "game mode present")
			_check(_front is FrontEnd and _front is TitleScreen, "front end extends Muse's TitleScreen")
			_check(_front._buttons.size() == 4, "front end has 4 buttons (PLAY, JOIN BY CODE, SETTINGS, QUIT)")
			_check(_game.menu_enter_starts == false, "front end owns ENTER in the menu")
			_check(_game.state == _game.MENU, "starts in menu")
		1:
			_front.open_car_select()
			var cs = _front._select
			_check(cs is CarSelect, "car select opens from PLAY")
			var seen := {}
			for i in CarRoster.ORDER.size() + 2:
				cs.select(cs.index + 1)
				seen[cs.variant()] = true
			_check(seen.size() == CarRoster.ORDER.size(), "car select cycles all %d variants" % CarRoster.ORDER.size())
			cs.select(-1)
			_check(cs.variant() == CarRoster.ORDER[-1], "car select wraps left")
			cs.select(CarRoster.ORDER.find(_chosen))
		2:
			_front._select.confirm()
		3:
			_check(_game.state != _game.MENU, "confirming a car starts the round")
			_check(str(_game.player_car.get_meta("visual_variant", "")) == _chosen, "chosen variant applied to the player car")
			_check(is_equal_approx(_game.player.max_health, 100.0 * CarRoster.health_mult(_chosen)), "armor modifier applied (max_health %.0f)" % _game.player.max_health)
			_check(not is_instance_valid(_front) or _front.is_queued_for_deletion(), "front end hides after the round starts")
			_check(_scene.get_node_or_null("MenuOrbitCam") == null, "menu orbit camera removed")
			_wait = 40
		4:
			var hud = _game.hud
			var p = _game.player
			_check(_game.state == _game.PLAYING, "round is playing")
			var sp := SpecialWeapons.of(p)
			sp.give("homing")
			sp.give("mines")
			hud.on_pickup("homing", p, Vector3.ZERO)
			hud.on_pickup("repair", p, Vector3.ZERO)
			hud.on_kill(_game.bots[0], p, "homing")
			hud.on_kill(_game.bots[1], null, "")
			hud.on_hit({"victim": p, "attacker": _game.bots[2], "point": p.car.global_position, "dir": Vector3.FORWARD, "weapon": "MG", "amount": 5.0})
			hud.flash_message("TEST", Color.WHITE, 1.0, "", "skull")
			_check(hud._feed.size() == 2, "kill feed takes icon entries")
			_check(hud._pops.size() == 2, "pickup pops queued")
			_check(hud._stage is CarStage, "portrait stage present")
			_wait = 20
		5:
			var hud = _game.hud
			_check(hud._portrait_variant == _chosen, "portrait shows the chosen car")
			var tag_hidden := true
			for c in _game.bots:
				var t = c.get("_tag")
				if t != null and t.visible:
					tag_hidden = false
			_check(tag_hidden, "3D text tags replaced by drawn health bars")
			var drive = _scene.get_node_or_null("HUD")
			_check(drive == null or not drive.visible, "text driving HUD hidden")
			_game._end_round()
			_wait = 20
		6:
			var r = _game.hud._results
			_check(r is ResultsScreen, "results screen created at round end")
			_check(r != null and r._podium.size() == 3, "podium holds the top three cars")
			_game.start_round()
			_wait = 10
		7:
			_check(_game.hud._results == null, "results screen removed on restart")
			_glyphs = Control.new()
			_glyphs.size = Vector2(1280, 720)
			_glyphs.draw.connect(_draw_glyphs)
			root.add_child(_glyphs)
			_glyphs.queue_redraw()
		8:
			_check(_glyphs.get_meta("drawn", 0) > 30, "all glyphs drew (%d)" % _glyphs.get_meta("drawn", 0))
			var want := {"MG": "mg", "ROCKET": "rocket", "RAM": "ram", "HOMING": "homing", "POWER MISSILE": "power",
				"MINES": "mines", "NAPALM": "napalm", "FREEZE": "freeze", "": "skull"}
			var ok := true
			for w in want:
				if HudIcons.kind_for_weapon(w) != want[w]:
					ok = false
					print("  kind_for_weapon(%s) = %s" % [w, HudIcons.kind_for_weapon(w)])
			_check(ok, "kill-feed weapon tags map to glyphs")
			print("UI_DONE fails=", _fails)
			quit(_fails)
			return true
	_step += 1
	return false


func _draw_glyphs() -> void:
	var kinds := ["mg", "rocket", "homing", "power", "napalm", "mines", "freeze", "heat", "repair", "shield",
		"armor", "skull", "crown", "wreck", "ram", "car", "speed", "handling", "special", "clock", "target",
		"gear", "play", "quit", "garage", "unknown"]
	for v in CarRoster.ORDER:
		kinds.append("emblem_" + CarRoster.info(v).emblem)
	var n := 0
	for k in kinds:
		HudIcons.draw(_glyphs, k, Vector2(20 + (n % 20) * 50, 20 + (n / 20) * 50), 18.0, Color.WHITE)
		n += 1
	HudIcons.torn_rect(_glyphs, Rect2(10, 300, 300, 80), Color.BLACK, 3)
	HudIcons.banner(_glyphs, Rect2(10, 400, 300, 80), Color.RED, 4)
	HudIcons.ring(_glyphs, Vector2(600, 400), 80, 10, 24, 0.6, Color.GREEN, Color.GRAY)
	_glyphs.set_meta("drawn", n)

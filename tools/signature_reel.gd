extends SceneTree
## Reproducible fixture for two revisions. Cars, charge, armor and inputs
## are staged. The usual rack spends the charge and all impacts are real.
## godot --path . --fixed-fps 24 --write-movie /tmp/hero.avi \
##   -s tools/signature_reel.gd -- /tmp/hero hero [enemy] [split]
## For quick stills use --disable-render-loop in place of --write-movie and
## append "stills". The first argument is the output file prefix.
## At --fixed-fps 30, append "encore" to stage a six-second drive through
## the aftermath. Solo offensive casts face three targets. Two start at low
## armor for a Red Tide double KO. Use the same script on both revisions.
## Add "enemy --guest=amal" to the hero take for an invited AI caller.
const INVITED := preload("res://scripts/game/challengers.gd")
var _guest := ""
var _scene
var _frame := 0
var _args := OS.get_cmdline_user_args()
var _caller: Combatant
var _rival: Combatant
var _variant := "hero"
var _encore := false
var _last := 82


func _initialize() -> void:
	_encore = "encore" in _args
	_last = 184 if _encore else (126 if "--field" in _args else 82)
	if "--field" in OS.get_cmdline_user_args():
		if not preload("res://tools/steam_scene.gd").install():
			quit(1)
			return
		process_frame.connect(preload("res://tools/steam_scene.gd").mute_score)
	_variant = _args[1] if _args.size() > 1 else "hero"
	var split := "split" in _args
	for arg in _args:
		if arg.begins_with("--guest="):
			_guest = arg.trim_prefix("--guest=")
			var slot := -1
			for i in INVITED.SHEET.size():
				if INVITED.id(i + INVITED.FIRST) == _guest:
					slot = i
			if split or "enemy" not in _args or slot < 0 or CarRoster.ORDER[slot % CarRoster.ORDER.size()] != _variant:
				push_error("Use an invited AI with their matching kit, e.g. hero encore enemy --guest=amal")
				quit(1)
				return
	var partner := "police" if _variant == "hero" else "hero"
	var ids := [partner, _variant] if "enemy" in _args else [_variant, partner]
	var opts := {"mode": "clash" if split else "deathmatch", "map": "safat", "variant": ids[0],
		"bots": 0 if split else 1, "autostart": true, "countdown": 0.0, "career": false,
		"hitstop": false, "kill_target": 99, "seed": 965}
	if split:
		opts.rivals = ids
	elif _encore and "enemy" not in _args and _variant in ["hero", "police", "desert", "toxic"]:
		opts.bots = 3
	_scene = load("res://main.tscn").instantiate()
	_scene.game_options = opts
	root.add_child(_scene)


func _stage(game) -> void:
	_scene.get_node("AudioDirector")._dice.seed = 965
	var radio = _scene.get_node("DriverRadio")
	radio.spoke.connect(func(id, kind, seat, duration):
		print("RADIO ", id, "/", kind, " seat=", seat, " length=", duration, " playing=", radio._voice.playing))
	game.flow.tick(20.0)
	# Stage a mid-match encounter. The starting-grid line would already
	# have played by the time these cars earned a charge in a normal round.
	radio._silence()
	var first: Combatant = game.player
	var second: Combatant
	if "split" in _args:
		second = game.seats[1]
		var pair: Array[int] = [-1, 9]
		for seat in game.seats:
			seat.car.input_source._pair = pair
		UserSettings.prompt_style = "playstation"
	else:
		second = game.bots[0]
		second.car.get_node("Brain").enabled = false
	_caller = second if "enemy" in _args else first
	_rival = first if "enemy" in _args else second
	CarRoster.apply(_caller.car, _caller, _variant, "FACTORY")
	_caller.display_name = CarRoster.info(_variant).driver
	if not _caller.is_player:
		_caller.set_meta("bot_driver", _variant)
		if _guest:
			INVITED.enroll(_caller, _guest)
			INVITED.livery(_caller.car.get_node_or_null("Visual"), _guest)
	for pilot in [first, second]:
		pilot.shield = 0.0
		pilot.car.use_override = true
		pilot.car.global_transform = Transform3D(Basis(Vector3.UP, 0.1 if pilot == first else 2.5),
			Vector3(0, 0.66, 99) if pilot == first else Vector3(3, 0.66, 89))
		pilot.car.linear_velocity = Vector3.ZERO
		pilot.car.angular_velocity = Vector3.ZERO
	if _encore and game.bots.size() == 3:
		var marks := [Vector3(7, 0.66, 93), Vector3(-8, 0.66, 92), Vector3(-1, 0.66, 85)]
		for i in marks.size():
			var foe: Combatant = game.bots[i]
			foe.car.get_node("Brain").enabled = false
			foe.car.use_override = true
			foe.shield = 0.0
			if i < 2:
				foe.health = 27 + i * 3
			foe.car.global_transform = Transform3D(Basis(Vector3.UP, [2.5, -2.6, 0.8][i]), marks[i])
			foe.car.linear_velocity = Vector3.ZERO
			foe.car.angular_velocity = Vector3.ZERO
	_caller.car.heat = 5.0
	_caller.health = 37.0 if _variant in ["scrap", "toxic"] else _caller.max_health
	if "split" in _args:
		for cam in game.cameras:
			cam.snap_to_target()
	else:
		game.cam.snap_to_target()


func _process(_dt: float) -> bool:
	if _frame == _last:
		quit()
		return false
	var game = _scene.game
	_frame += 1
	if _frame == 1:
		_stage(game)
	if _frame == 4:
		_caller.hit_dealt.emit({"weapon": "MG", "amount": 75.0})
	if _frame == 20:
		var rack := SpecialWeapons.of(_caller)
		rack.select("special")
		var fired := rack.fire()
		print("SIGNATURE ", _variant, " fired=", fired, " origin=", _caller.car.global_position)
		if not fired:
			quit(1)
			return false
	if _encore and _frame == (51 if _variant in ["scrap", "raider"] else 84):
		_caller.car.override_in = {"throttle": 1.0, "steer": -0.1}
	if _encore and _frame == 118:
		_caller.car.override_in = {"throttle": 1.0}
	if "stills" in _args and _frame in [15, 27, 33, 40, 44, 48, 56, 62, 73, 89, 107, 125, 148]:
		RenderingServer.force_draw()
		var name := "%s-%02d.jpg" % [_args[0], _frame]
		if root.get_texture().get_image().save_jpg(name, 0.97) != OK:
			quit(1)
			return false
	if _frame == _last:
		print("PAYOFF ", _variant, " KO=", _caller.kills, " HP=", _caller.health, " HEAT=", _caller.car.heat, " RIVAL=", _rival.health)
		_scene.queue_free()
	return false

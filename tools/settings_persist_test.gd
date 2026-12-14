extends SceneTree
# Persistence acceptance for the settings menu (#25), across process restarts.
#   godot --headless --path . -s tools/settings_persist_test.gd -- set
#   godot --headless --path . -s tools/settings_persist_test.gd -- check
#   godot --headless --path . -s tools/settings_persist_test.gd -- reset
#   godot --headless --path . -s tools/settings_persist_test.gd -- migrate   (trunk-format file -> UserSettings)
# "set" writes non-default values (and an [online] host, which must survive);
# "check" runs in a fresh process, loads + applies, and asserts the saved
# values are live (bus dB, InputMap binding, quality, sensitivity).
# Exit code = failures. Use controls_persistence.sh on Linux to isolate user://settings.cfg.

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	var mode := "check"
	for a in OS.get_cmdline_user_args():
		if a in ["set", "check", "reset", "migrate"]:
			mode = a
	match mode:
		"set":
			NetSession.save_host("http://persist-test.invalid:3000")
			UserSettings.load_settings()
			UserSettings.quality = "performance"
			UserSettings.foliage = "high"
			UserSettings.terrain = "full"
			UserSettings.volumes["music"] = 0.35
			UserSettings.volumes["master"] = 0.8
			UserSettings.rebind("jump", false, KEY_F)
			UserSettings.rebind("weapon_fire", false, -MOUSE_BUTTON_XBUTTON2)
			UserSettings.rebind("mg_fire", false, -MOUSE_BUTTON_XBUTTON1)
			UserSettings.rebind("weapon_next", false, -MOUSE_BUTTON_WHEEL_UP)
			UserSettings.rebind("cam_rear", true, UserSettings.pad_code("drive_back"))
			UserSettings.rebind("cam_target", true, -1)
			UserSettings.rebind("jump", true, JOY_BUTTON_X, 1)
			UserSettings.rebind("cam_rear", true, JOY_BUTTON_RIGHT_SHOULDER)
			UserSettings.stick_sensitivity = 1.35
			UserSettings.stick_invert_y = true
			UserSettings.sensitivity = 1.4
			UserSettings.invert_y = true
			UserSettings.mouse_sensitivity = 2.25
			UserSettings.mouse_invert_y = true
			UserSettings.save_settings()
			print("PERSIST_SET quality=performance music=0.35 master=0.8 jump=F sensitivity=1.4 invert=true")
		"migrate":
			# A file written by the pre-#25 SETTINGS panel: [audio] Bus=0..100 absolute linear,
			# [video] quality from #55, [online] host from NetSession.
			var old := ConfigFile.new()
			old.set_value("online", "host", "http://migrate.invalid:3000")
			old.set_value("audio", "Master", 50.0)
			old.set_value("audio", "Music", 20.0)
			old.set_value("video", "quality", "cinematic")
			old.set_value("controls", "jump", KEY_F)
			old.set_value("controls", "special_prev", KEY_R)
			old.set_value("controls", "mg_fire", KEY_J)
			old.set_value("controls", "rocket_fire", KEY_K)
			old.set_value("controls", "special_fire", KEY_L)
			old.set_value("controls_pad", "mg_fire", JOY_BUTTON_X)
			old.set_value("controls_pad", "special_fire", JOY_BUTTON_Y)
			old.set_value("controls_pad", "boost", JOY_BUTTON_RIGHT_SHOULDER)
			old.save(UserSettings.PATH)
			UserSettings.load_settings()
			_check(UserSettings.mouse_sensitivity == 1.0 and not UserSettings.mouse_invert_y,
				"legacy files start with default mouse look")
			_check(UserSettings.display_key("jump") == KEY_F and UserSettings.display_key("upgrade_1") == KEY_SPACE,
				"legacy jump still works and upgrade gets the vacated key")
			_check(UserSettings.display_key("weapon_prev") == KEY_R and UserSettings.display_key("mg_fire") == KEY_J
				and UserSettings.display_key("weapon_fire") == KEY_K, "legacy MG, rocket and cycling keys survive")
			_check(UserSettings.pad_label("boost") == "RB" and UserSettings.pad_label("mg_fire") == "X"
				and UserSettings.pad_label("weapon_fire") == "Y", "preserve MG and fall back to custom special button")
			_check(PostFX.foliage() == "high" and not PostFX.light_terrain(), "legacy Cinematic uses high detail")
			_check(UserSettings.quality == "cinematic", "#55 [video] quality kept (got %s)" % UserSettings.quality)
			_check(is_equal_approx(UserSettings.volumes["master"], 0.5), "Master=50 -> 0.5 (got %s)" % UserSettings.volumes["master"])
			var want := 0.2 / db_to_linear(-8.0)
			_check(absf(UserSettings.volumes["music"] - want) < 0.001, "Music=20 -> %.3f of shipped (got %s)" % [want, UserSettings.volumes["music"]])
			UserSettings.apply_audio()
			var mdb := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
			_check(absf(mdb - linear_to_db(0.2)) < 0.01, "Music bus level unchanged by migration (%.2f dB)" % mdb)
			UserSettings.save_settings()
			var back := ConfigFile.new()
			back.load(UserSettings.PATH)
			_check(absf(float(back.get_value("audio", "Music")) - 20.0) < 0.05, "old [audio] Music key dual-written (got %s)" % back.get_value("audio", "Music"))
			_check(str(back.get_value("online", "host")) == "http://migrate.invalid:3000", "[online] host preserved")
			_check(str(back.get_value("video", "quality")) == "cinematic", "[video] quality written back")
			# Version 2 layouts used a free R, a fixed 7 and user overrides.
			var previous := ConfigFile.new()
			previous.set_value("input", "bindings", 2)
			previous.set_value("controls", "slot_3", KEY_R)
			previous.set_value("controls_pad_2", "slot_7", JOY_BUTTON_LEFT_STICK)
			previous.set_value("controls_pad_2", "upgrade_3", -1)
			UserSettings._load_bindings(previous)
			_check(UserSettings.display_key("slot_3") == KEY_R and UserSettings.display_key("slot_7") == KEY_7,
				"R already taken preserves 7")
			_check(UserSettings.pad_code("slot_7", 1) == JOY_BUTTON_LEFT_STICK and UserSettings.pad_code("slot_7", 0) == -1,
				"separate P2 signature layout survives")
			for code in [KEY_J, 0]:
				previous.set_value("controls", "slot_7", code)
				UserSettings._load_bindings(previous)
				_check(UserSettings.display_key("slot_7") == code, "explicit signature binding or clear survives")
			print("MIGRATE_DONE fails=", _fails)
		"reset":
			UserSettings.reset_defaults()
			_check(UserSettings.foliage == "auto" and UserSettings.terrain == "auto", "reset follows graphics preset")
			_check(UserSettings.mouse_sensitivity == 1.0 and not UserSettings.mouse_invert_y,
				"mouse defaults restored")
			_check(UserSettings.stick_sensitivity == 1.0 and not UserSettings.stick_invert_y
				and UserSettings.keyboard_label("mg_fire") == "LMB" and UserSettings.keyboard_label("weapon_fire") == "RMB", "stick and mouse bindings restored")
			_check(UserSettings.p2_layout.is_empty(), "reset restores shared layout")
			print("PERSIST_RESET defaults restored")
		_:
			UserSettings.load_settings()
			UserSettings.apply_audio()
			UserSettings.apply_controls()
			_check(UserSettings.quality == "performance", "quality survived restart (got %s)" % UserSettings.quality)
			_check(PostFX.quality() == "performance", "PostFX reads the same preset (one preset system)")
			_check(PostFX.foliage() == "high" and not PostFX.light_terrain(), "independent detail overrides persist")
			UserSettings.foliage = "auto"
			UserSettings.terrain = "auto"
			UserSettings.save_settings()
			_check(PostFX.foliage() == "low" and PostFX.light_terrain(), "Performance selects both light paths")
			_check(is_equal_approx(UserSettings.volumes["music"], 0.35), "music volume survived (got %s)" % UserSettings.volumes["music"])
			var music_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
			_check(absf(music_db - (-8.0 + linear_to_db(0.35))) < 0.01,
				"music bus applied at %.2f dB (want %.2f)" % [music_db, -8.0 + linear_to_db(0.35)])
			var master_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master"))
			_check(absf(master_db - linear_to_db(0.8)) < 0.01,
				"master bus applied at %.2f dB (want %.2f)" % [master_db, linear_to_db(0.8)])
			_check(UserSettings.display_key("jump") == KEY_F, "jump rebind survived (got %s)" % UserSettings.key_label(UserSettings.display_key("jump")))
			var jump_keys: Array = []
			for ev in InputMap.action_get_events("jump"):
				if ev is InputEventKey:
					jump_keys.append(ev.physical_keycode)
			_check(jump_keys == [KEY_F], "InputMap jump is [F] after apply (got %s)" % str(jump_keys))
			_check(is_equal_approx(UserSettings.sensitivity, 1.4), "sensitivity survived (got %s)" % UserSettings.sensitivity)
			_check(UserSettings.invert_y, "invert_y survived")
			_check(UserSettings.mouse_sensitivity == 2.25 and UserSettings.mouse_invert_y,
				"mouse look survived independently from steering")
			_check(UserSettings.stick_sensitivity == 1.35 and UserSettings.stick_invert_y,
				"stick settings independent from mouse and steering")
			_check(UserSettings.keyboard_label("weapon_fire") == "M5" and UserSettings.keyboard_label("mg_fire") == "M4"
				and UserSettings.keyboard_label("weapon_next") == "WHEEL UP"
				and UserSettings.keyboard_label("weapon_prev") == "WHEEL DN", "mouse and wheel persisted")
			_check(UserSettings.pad_label("weapon_fire") == "LT" and UserSettings.pad_label("drive_back") == "Y"
				and UserSettings.pad_label("cam_target") == "—", "trigger swap and unassigned button persisted")
			_check(UserSettings.pad_label("jump", 1) == "X" and UserSettings.pad_label("jump") == "A"
				and UserSettings.pad_label("cam_rear", 1) == "LT" and UserSettings.pad_label("cam_target", 1) == "—",
				"P2 keeps a complete copy independent from later P1 changes")
			_check(NetSession.saved_host() == "http://persist-test.invalid:3000",
				"[online] host preserved alongside settings (got %s)" % NetSession.saved_host())
			print("PERSIST_DONE fails=", _fails)
	quit(_fails)

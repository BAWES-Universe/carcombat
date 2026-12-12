extends SceneTree
# Persistence acceptance for the settings menu (#25), across process restarts.
#   godot --headless --path . -s tools/settings_persist_test.gd -- set
#   godot --headless --path . -s tools/settings_persist_test.gd -- check
#   godot --headless --path . -s tools/settings_persist_test.gd -- reset
#   godot --headless --path . -s tools/settings_persist_test.gd -- migrate   (trunk-format file -> UserSettings)
# "set" writes non-default values (and an [online] host, which must survive);
# "check" runs in a fresh process, loads + applies, and asserts the saved
# values are live (bus dB, InputMap binding, quality, sensitivity).
# Exit code = failures. Not in CI: it writes the real user://settings.cfg.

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
			UserSettings.volumes["music"] = 0.35
			UserSettings.volumes["master"] = 0.8
			UserSettings.key_overrides["jump"] = KEY_F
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
			old.save(UserSettings.PATH)
			UserSettings.load_settings()
			_check(UserSettings.mouse_sensitivity == 1.0 and not UserSettings.mouse_invert_y,
				"legacy files start with default mouse look")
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
			print("MIGRATE_DONE fails=", _fails)
		"reset":
			UserSettings.reset_defaults()
			_check(UserSettings.mouse_sensitivity == 1.0 and not UserSettings.mouse_invert_y,
				"mouse defaults restored")
			print("PERSIST_RESET defaults restored")
		_:
			UserSettings.load_settings()
			UserSettings.apply_audio()
			UserSettings.apply_controls()
			_check(UserSettings.quality == "performance", "quality survived restart (got %s)" % UserSettings.quality)
			_check(PostFX.quality() == "performance", "PostFX reads the same preset (one preset system)")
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
			_check(NetSession.saved_host() == "http://persist-test.invalid:3000",
				"[online] host preserved alongside settings (got %s)" % NetSession.saved_host())
			print("PERSIST_DONE fails=", _fails)
	quit(_fails)

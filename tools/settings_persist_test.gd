extends SceneTree
# Persistence acceptance for the settings menu (#25), across process restarts.
#   godot --headless --path . -s tools/settings_persist_test.gd -- set
#   godot --headless --path . -s tools/settings_persist_test.gd -- check
#   godot --headless --path . -s tools/settings_persist_test.gd -- reset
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
		if a in ["set", "check", "reset"]:
			mode = a
	match mode:
		"set":
			NetSession.save_host("http://persist-test.invalid:3000")
			UserSettings.load_settings()
			UserSettings.quality = "low"
			UserSettings.volumes["music"] = 0.35
			UserSettings.volumes["master"] = 0.8
			UserSettings.key_overrides["jump"] = KEY_F
			UserSettings.sensitivity = 1.4
			UserSettings.invert_y = true
			UserSettings.save_settings()
			print("PERSIST_SET quality=low music=0.35 master=0.8 jump=F sensitivity=1.4 invert=true")
		"reset":
			UserSettings.reset_defaults()
			print("PERSIST_RESET defaults restored")
		_:
			UserSettings.load_settings()
			UserSettings.apply_audio()
			UserSettings.apply_controls()
			_check(UserSettings.quality == "low", "quality survived restart (got %s)" % UserSettings.quality)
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
			_check(NetSession.saved_host() == "http://persist-test.invalid:3000",
				"[online] host preserved alongside settings (got %s)" % NetSession.saved_host())
			print("PERSIST_DONE fails=", _fails)
	quit(_fails)

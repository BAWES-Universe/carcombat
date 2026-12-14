extends SceneTree

## godot --headless --path . --fixed-fps 60 -s tools/encore_test.gd -- --audio-test
## Dummy audio and simulated devices. No settings file writes or server traffic.
const INPUT := preload("res://scripts/input/drive_feedback.gd")
const A := 8
const B := 9
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _run() -> void:
	_check(AudioDirector.night_score({"map": "corniche"}) and AudioDirector.night_score({"map": "wafra"}),
		"harbor and frontier")
	_check(AudioDirector.night_score({"night_duel": true}) and AudioDirector.night_score({"tour": 0}),
		"duels and Final Call")
	_check(not AudioDirector.night_score({"map": "canyon"}), "After the Ferry still in rotation")
	var scene = load("res://main.tscn").instantiate()
	scene.game_options = {"mode": "clash", "map": "junkyard", "tour": 1, "career": false, "countdown": 0.0}
	root.add_child(scene)
	var ad: AudioDirector = scene.get_node("AudioDirector")
	if not ad._enabled:
		_check(false, "pass -- --audio-test on headless runs")
		quit(failures)
		return
	await _frames(17)
	var music := AudioServer.get_bus_index("Music")
	var level := AudioServer.get_bus_volume_db(music)
	var bed := ad._score.get_sync_stream(0) as AudioStreamOggVorbis
	var fast := ad._score.get_sync_stream(1) as AudioStreamOggVorbis
	_check(ad._music.playing and ad._opening == 30.0, "stage two enters on the middle eight")
	_check(bed.loop and fast.loop and bed.get_length() == fast.get_length() and absf(bed.get_length() - 60) < .01,
		"two matched one-minute loops")
	_check(ad._ending.bus == "Music" and not ad._ending.stream.loop and absf(ad._ending.stream.get_length() - 9.375) < .01,
		"ending on Music is a one-shot")
	AudioDirector.play_ending()
	await _frames(10)
	_check(ad._ending.playing and ad._music.playing and ad._music.volume_db < -20, "story takes focus")
	AudioDirector.stop_ending()
	await _frames(72)
	_check(not ad._ending.playing and ad._music.volume_db > -3 and AudioServer.get_bus_volume_db(music) == level,
		"return to synchronized score with player's gain untouched")
	var g = scene.game
	var first: Combatant = g.seats[0]
	var second: Combatant = g.seats[1]
	first.ceasefire = true
	ad._allocate()
	_check(ad._deploying, "music holds before launch")
	first.ceasefire = false
	second.health = 20
	ad._allocate()
	_check(not ad._deploying and ad._stakes > .3, "P2 critical health lifts the same score")
	second.health = 80
	g.time_left = 1.0
	ad._allocate()
	_check(ad._stakes > .28, "last 20 seconds")
	var feedback = scene.get_node("DriveFeedback")
	feedback.set_physics_process(false)
	var channel = feedback._channels[1]
	feedback._channels[0].assign(A)
	channel.assign(B)
	UserSettings.rumble = .5
	var rack := SpecialWeapons.of(second)
	rack.equip_signature("hero")
	first.car.global_position = Vector3(100, 45, 90)
	second.car.global_position = Vector3(0, 45, 90)
	second.hit_dealt.emit({"weapon": "MG", "amount": 75})
	rack.select("special")
	var motor = second.car.get_node("CarAudio")
	# Earning the charge has its own two taps. Finish them before
	# testing the separate, out-of-range activation below.
	var ready_at: int = channel._reply_at
	_check(ready_at > 0 and not motor._strike
		and Input.get_joy_vibration_strength(B).is_equal_approx(Vector2(.19, .045))
		and Input.get_joy_vibration_strength(A) == Vector2.ZERO, "ready tap only on earning pad")
	channel._reply_if_due(ready_at)
	_check(not channel._reply_at and not motor._strike
		and Input.get_joy_vibration_strength(B).is_equal_approx(Vector2(.27, .065)), "ready reply rises")
	channel.stop()
	_check(not rack.fire() and not motor._strike and not channel._reply_at, "failed pulse stays silent")
	rack.equip_signature("raider")
	second.hit_dealt.emit({"weapon": "MG", "amount": 75})
	rack.select("special")
	second.car.heat = 0
	_check(rack.fire(), "Ghost Run via actual activation")
	_check(motor._strike.playing and motor._strike.stream == ad._streams.cabin_raider
		and motor._strike.bus == "SFX P2" and not first.car.get_node("CarAudio")._strike,
		"independent cabin layer only for the firing seat")
	_check(Input.get_joy_vibration_strength(B).is_equal_approx(Vector2(.39, .115))
		and Input.get_joy_vibration_strength(A) == Vector2.ZERO, "attack at half rumble")
	var at: int = channel._reply_at
	channel._reply_if_due(at - 1)
	_check(at > 0 and channel._reply_at == at, "second beat waits")
	channel._reply_if_due(at)
	_check(Input.get_joy_vibration_strength(B).is_equal_approx(Vector2(.46, .165)) and not channel._reply_at,
		"reply plays once")
	var strikes := {}
	for driver in CarRoster.ORDER:
		var spec: Array = INPUT.Channel.STRIKES[driver]
		var stream: AudioStream = ad._streams["cabin_" + driver]
		_check(stream.get_length() > (spec[1] / 1000.0 + spec[2].z) and spec[0].z + spec[2].z <= .33,
			driver + " bounded motor pair")
		strikes[stream] = true
	_check(strikes.size() == 6, "six separate responses")
	channel.stop()
	channel._special("special")
	channel._reply_if_due(channel._reply_at + 100)
	_check(not channel._reply_at and is_equal_approx(channel._strength, .78), "late reply discarded")
	channel.stop()
	channel._special("special")
	channel._wrecked(null, null, "ram")
	_check(not channel._reply_at and channel._strength == 1.0, "wreck overrides both beats")
	channel.stop()
	channel._special("special")
	channel.assign(-1)
	_check(not channel._reply_at and Input.get_joy_vibration_strength(B) == Vector2.ZERO,
		"unplug cancels pending reply")
	UserSettings.rumble = 0
	channel.assign(B)
	channel._special("special")
	_check(not channel._reply_at and Input.get_joy_vibration_strength(B) == Vector2.ZERO
		and motor._strike.playing, "rumble off preserves audio")
	channel.assign(-1)
	g.time_left = 120.0
	await _frames(130)
	AudioDirector.stop_music()
	await preload("res://scripts/audio/audio_shutdown.gd").release(self, scene)
	print("ENCORE_DONE fails=", failures)
	quit(failures)

extends SceneTree
## Godot 4.6.3 --headless --fixed-fps 60 -s tools/audio_test.gd -- --audio-test
## Enable the real mix on the Dummy driver. No hardware, server or saved controls needed.
const MOTOR := preload("res://scripts/audio/car_audio.gd")
var failures := 0
var cues := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _wall_probe(stage: Node3D) -> void:
	# Use a rotated body to catch local/world normal confusion. Verify
	# the callback while the manifold is valid, not on an invented normal.
	var wall := StaticBody3D.new()
	var obstacle := CollisionShape3D.new()
	obstacle.shape = BoxShape3D.new()
	obstacle.shape.size = Vector3(1, 7, 12)
	wall.add_child(obstacle)
	stage.add_child(wall)
	wall.global_position = Vector3(-160, 70, 160)
	var body := RigidBody3D.new()
	body.contact_monitor = true
	body.max_contacts_reported = 4
	body.gravity_scale = 0
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	body.add_child(shape)
	stage.add_child(body)
	body.global_position = wall.global_position + Vector3.LEFT * 2.0
	body.rotation.y = PI / 2
	body.linear_velocity = Vector3.RIGHT * 17.0
	var measured := []
	body.body_entered.connect(func(other):
		measured.append(AudioDirector.wall_approach(body, other, Vector3.RIGHT * 17.0))
		measured.append(AudioDirector.wall_approach(body, other, Vector3.FORWARD * 42.0)))
	await _frames(12)
	_check(measured.size() == 2 and measured[0] > 16.0 and measured[1] < .1, "wall slam vs. full-speed glancing pass")
	body.queue_free()
	wall.queue_free()


func _run() -> void:
	_check(MOTOR.rpm_for(0, 0, false)[0] == MOTOR.RPM_IDLE, "idle")
	_check(MOTOR.rpm_for(1, 1, false)[0] > 2300, "take-up while launching")
	_check(MOTOR.rpm_for(43, 1, false)[0] < MOTOR.rpm_for(41, 1, false)[0], "upshift drops revs")
	_check(MOTOR.rpm_for(40, 1, false, 2)[1] == 2, "no chatter at shift point")
	_check(MOTOR.rpm_for(34, 1, false, 2)[1] == 1, "downshift after slowing")
	_check(MOTOR.rpm_for(222, 1, false)[1] == 6, "boost uses top gear")
	_check(MOTOR.rpm_for(84, 0, true, 2) == [MOTOR.RPM_IDLE, 2], "airborne wheels decouple")
	_check(not MOTOR.loose_surface("jal", Vector2(832, 50)) and MOTOR.loose_surface("jal", Vector2(580, 205)),
		"Jal ring and desert sound different")
	_check(not MOTOR.loose_surface("wafra", Vector2(-480, 50)) and MOTOR.loose_surface("wafra", Vector2(610, 205)),
		"Wafra farm road and dirt sound different")
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	var ad: AudioDirector = scene.get_node("AudioDirector")
	if not ad._enabled:
		_check(false, "pass -- --audio-test on headless runs")
		quit(failures)
		return
	ad.sound_played.connect(func(id, _pos): cues[id] = true)
	_check(ad._streams.values().all(func(s): return s != null and s.get_length() > 0.0), "all cues imported")
	var slots := {}
	for kind in SpecialWeapons.ORDER:
		slots[ad._streams["rack_" + kind]] = true
	_check(slots.size() == SpecialWeapons.ORDER.size(), "unique selector per slot")
	var car: CarController = scene.car
	var motor = car.get_node("CarAudio")
	car.use_override = true
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(-160, 1.2, 160))
	car.override_in = {"throttle": 1.0}
	await _frames(112)
	_check(motor.role == 0 and motor._layers.size() == 8, "local voice bank")
	_check(motor.rpm > 2900 and motor.gear >= 3 and cues.has("gear"), "actual driving shifts")
	_check(motor.get_node("road").playing and motor.get_node("engine_high").playing, "road and exhaust")
	car.heat = 100
	car.override_in = {"throttle": 1.0, "nitro": true}
	await _frames(16)
	_check(motor.get_node("boost_hold").playing and cues.has("boost"), "boost ignition and sustained layer")
	car.override_in = {"throttle": 1.0, "steer": 1.0, "handbrake": true}
	await _frames(38)
	_check(motor.get_node("tire_squeal").playing, "tyres respond to powersliding")
	_check(cues.has("boost_release"), "sustained boost vents on release")
	car.override_in = {"jump": true}
	await _frames(13)
	car.override_in = {}
	await _frames(117)
	_check(cues.has("landing"), "jump triggers suspension cue")
	AudioDirector.set_weather(.8, .3)
	AudioDirector.thunder()
	await _frames(20)
	_check(ad._rain.playing and ad._ambience.playing, "rain and thunder")
	AudioDirector.set_weather(0)
	await _frames(98)
	_check(not ad._rain.playing, "dry weather releases rain voice")
	var bed := ad._score.get_sync_stream(0)
	var drums := ad._score.get_sync_stream(1)
	_check(
		ad._music.playing and bed.get_length() == drums.get_length() and bed.get_length() > 47.0, "two matched stems"
	)
	_check(ad._pool.size() == AudioDirector.VOICES, "fixed-size one-shot pool")
	AudioDirector.play_explosion(car.global_position)
	for i in 40:
		AudioDirector.play_mg(car.global_position)
	_check(ad._pool[0].stream == ad._streams.explosion and ad._duck > 0, "blast survives burst and ducks score")
	# An online launch is a spatial cue. A distant burst must leave it intact.
	AudioDirector.play_remote_launch("freeze", car.global_position)
	for i in 40:
		AudioDirector.play_mg(car.global_position + Vector3.RIGHT * 50)
	_check(ad._pool.any(func(p): return p.stream == ad._streams.freeze_fire), "near shot survives distant bursts")
	var variants := {}
	for p in ad._pool:
		if p.stream in [ad._streams.mg_shot, ad._streams.mg_shot_b, ad._streams.mg_shot_c]:
			variants[p.stream] = true
	_check(variants.size() == 3, "three alternate MG takes")
	var near_far := []
	ad.sound_played.connect(func(id, pos):
		if id == "bullet_hit":
			near_far.append(pos))
	for i in 24:
		AudioDirector.play_bullet_hit(car.global_position + Vector3.LEFT * 45)
	AudioDirector.play_bullet_hit(car.global_position)
	_check(near_far.size() == 2 and near_far.back() == car.global_position, "distant volleys leave room for a close strike")
	# Simulate a drift crossing readiness, jittering, then banking a second charge.
	car.drifting = true
	car.heat = 19.9
	motor._heat_feedback(false, 1.0 / 60)
	_check(motor._bank == 0, "no premature Heat indication")
	car.heat = 20
	motor._heat_feedback(false, 1.0 / 60)
	_check(motor._readout.stream == ad._streams.heat_tick, "drifting across 20 plays a cue")
	car.heat = 19.8
	motor._heat_feedback(false, 1.0 / 60)
	_check(motor._bank == 1, "meter hysteresis")
	motor._readout.stop()
	car.heat = 39.5
	motor._heat_feedback(false, 1.0 / 60)
	car.heat = 40
	motor._heat_feedback(false, 1.0 / 60)
	_check(motor._readout.pitch_scale > 1.0, "higher banks raise the pitch")
	await _wall_probe(scene)
	scene.queue_free()
	await process_frame
	await process_frame
	var split = load("res://main.tscn").instantiate()
	split.game_options = {"mode": "heatball", "seats": "coop", "countdown": 0.0}
	root.add_child(split)
	await _frames(24)
	var mixer: AudioDirector = split.get_node("AudioDirector")
	_check(mixer._intensity > 0 and mixer._score.get_sync_stream_volume(1) > -40, "match brings in drums")
	_check(mixer._locals == [split.game.cars[0], split.game.cars[2]], "co-op seats")
	_check(
		mixer._locals[0].get_node("CarAudio").role == 1 and mixer._locals[1].get_node("CarAudio").role == 2,
		"two engine banks"
	)
	for category in ["Engine", "SFX"]:
		for seat in [1, 2]:
			var bus := AudioServer.get_bus_index(category + " P" + str(seat))
			_check(bus >= 0 and AudioServer.get_bus_send(bus) == category, "seat respects " + category + " slider")
	var second_position: Vector3 = mixer._locals[1].global_position
	var point := mixer.listener_position(second_position)
	_check(point.distance_to(split.game.cameras[0].global_position) < 24, "player two hears nearby action")
	_check(mixer._rain_amount == 0 and mixer._gust == 0, "scene change clears weather")
	var shot := mixer._pool[6 + mixer._foreground]
	AudioDirector.play_mg(second_position, mixer._locals[1])
	var attack := shot.volume_db
	shot = mixer._pool[6 + mixer._foreground]
	AudioDirector.play_mg(second_position, mixer._locals[1])
	_check(attack > shot.volume_db and shot.global_position.is_equal_approx(point), "P2 first beat and sustain")
	shot = mixer._pool[6 + mixer._foreground]
	AudioDirector.play_mg(mixer._locals[0].global_position, mixer._locals[0])
	_check(is_equal_approx(attack, shot.volume_db), "P1 attack survives P2 burst")
	AudioDirector.play_ground_hit(second_position)
	var next := mixer._next
	AudioDirector.play_ground_hit(second_position)
	_check(mixer._next == next and mixer._pool.any(func(p): return p.stream == mixer._streams.ground_hit),
		"bounded scenery chips")
	var flare := Node3D.new()
	var pool := Node3D.new()
	split.add_child(flare)
	split.add_child(pool)
	flare.global_position = second_position
	pool.global_position = second_position
	AudioDirector.follow_fire(flare)
	AudioDirector.follow_fire(pool, true)
	mixer._choose_fire()
	mixer._track_fire(0.05)
	var roar := mixer._pool[-2]
	var crackle := mixer._pool[-1]
	_check(roar.playing and crackle.playing and roar.bus == "SFX" and crackle.bus == "SFX"
		and roar.stream != crackle.stream and roar.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD,
		"flight and fire bed share the 24-voice budget")
	flare.global_position += Vector3.UP * 4
	for i in 40:
		AudioDirector.play_remote_launch("mg", second_position + Vector3.RIGHT * 80)
	mixer._track_fire(0.05)
	_check(roar.global_position.is_equal_approx(mixer.listener_position(flare.global_position))
		and roar.playing and crackle.playing, "moving fire follows P2 through distant gunfire")
	flare.free()
	mixer._track_fire(.15)
	_check(not roar.playing and crackle.playing, "impact releases airborne layer only")
	pool.free()
	mixer._track_fire(.15)
	_check(not crackle.playing, "pool expiry releases ground layer")
	AudioDirector.play_selector(mixer._locals[1], "rack_freeze")
	var second = mixer._locals[1].get_node("CarAudio")._readout
	_check(second.bus == "SFX P2" and second.stream == mixer._streams.rack_freeze, "P2 selector stays in seat")
	_check(mixer._locals[0].get_node("CarAudio")._readout.stream == null, "no selector bleed to P1")
	AudioDirector.play_confirm(mixer._locals[1], 24.0)
	var ping = mixer._locals[1].get_node("CarAudio")._hit
	_check(ping.bus == "SFX P2" and ping.stream == mixer._streams.confirm, "server cue uses seat's hit voice")
	_check(second.stream == mixer._streams.rack_freeze, "damage cue leaves selector intact")
	var motor2 = mixer._locals[1].get_node("CarAudio")
	var heard := []
	mixer.sound_played.connect(func(id, _pos): heard.append(id))
	# Reuse the split chase rig to model CrownStorm.switch_view. The guest
	# watches a distant rival immediately, without moving the wreck or P1.
	var watched := Node3D.new()
	split.add_child(watched)
	var guest = split.game.cameras[1]
	var offset := Vector3.RIGHT * 500.0
	watched.global_position = second_position + offset
	mixer.play("freeze_fire", watched.global_position)
	_check(heard.is_empty(), "a shot beyond both local views is culled")
	guest.target = watched
	guest.global_position += offset
	mixer.play("freeze_fire", watched.global_position)
	_check(heard == ["freeze_fire"] and mixer._distance(mixer._locals[0].global_position) < 0.01
		and mixer._locals[1] == split.game.cars[2] and motor2.role == 2,
		"distant P2 spectator hears a close launch without moving either audio seat")
	guest.target = mixer._locals[1]
	guest.global_position -= offset
	watched.free()
	for i in 5:
		AudioDirector.play_signature_ready(mixer._locals[1])
		AudioDirector.play_burn_tick(mixer._locals[1], true)
	AudioDirector.play_burn_tick(mixer._locals[0], false)
	_check(heard.count("signature_ready") == 1 and heard.count("burn_taken") == 1 and heard.count("burn_dealt") == 1,
		"independent per-seat reward and burn debounce")
	_check(motor2._reward.bus == "SFX P2" and motor2._burn.bus == "SFX P2" and motor2._reward.playing
		and motor2._burn.playing and second.stream == mixer._streams.rack_freeze,
		"unlock, fire and selector can sound together on P2")
	AudioDirector.play_burn_tick(mixer._locals[0], true)
	AudioDirector.play_burn_tick(mixer._locals[0], false)
	_check(mixer._locals[0].get_node("CarAudio")._burn.stream == mixer._streams.burn_taken,
		"receiving damage takes priority when both cars burn")
	# An actual roof over just P1 must leave P2's engine dry.
	var roof := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(7, .3, 7)
	roof.add_child(box)
	split.add_child(roof)
	roof.global_position = mixer._locals[0].global_position + Vector3.UP * 6
	await _frames(25)
	var one := AudioServer.get_bus_index("Engine P1")
	var two := AudioServer.get_bus_index("Engine P2")
	_check(
		AudioServer.is_bus_effect_enabled(one, 0) and not AudioServer.is_bus_effect_enabled(two, 0),
		"underpass reflects P1 alone"
	)
	roof.queue_free()
	await _frames(33)
	_check(not AudioServer.is_bus_effect_enabled(one, 0), "destroyed bridge releases reflections")
	split.queue_free()
	await process_frame
	await process_frame
	var royale = load("res://main.tscn").instantiate()
	royale.game_options = {"mode": "royale", "seed": 212, "countdown": 0.0, "autostart": true, "hitstop": false}
	root.add_child(royale)
	var battle: AudioDirector = royale.get_node("AudioDirector")
	var game = royale.game
	await _frames(19)
	var pings := []
	battle.sound_played.connect(func(id, _pos):
		if id == "confirm":
			pings.append(id)
	)
	game.player.hit_dealt.emit({"amount": 0.0})
	_check(pings.is_empty(), "blocked hit stays quiet")
	game.player.hit_dealt.emit({"amount": 2.0})
	game.player.hit_dealt.emit({"amount": 2.0})
	_check(pings.size() == 1, "simultaneous hits confirm once")
	game.time_left = 128.0
	await _frames(10)
	_check(battle._warning and battle._ui.stream == battle._streams.warning, "storm has a non-spatial warning")
	for c in game.combatants:
		if not c.is_player:
			c.car.global_position = game.player_car.global_position + Vector3(9, 1, c.net_id * 2.0)
	battle._allocate()
	var active = game.bots.filter(func(c): return c.car.get_node("CarAudio").role == -1)
	_check(active.size() == AudioDirector.THREATS, "only three nearest rivals get pass-by voices")
	var rival: Combatant = active.front()
	var traffic = rival.car.get_node("CarAudio")
	traffic._load = 0.0
	traffic._traffic(1.0, 56.0, true, 0.3)
	_check(traffic._pass_by.playing, "passing traffic is audible")
	traffic._traffic(1.0, 0.0, true, 0.3)
	_check(not traffic._pass_by.playing, "a parked rival releases the looping pass-by")
	var radio = get_first_node_in_group(&"driver_radio")
	var relay := preload("res://scripts/audio/signature_radio.gd")
	var alerts := []
	battle.sound_played.connect(func(id, _pos): alerts.append(id))
	var point_near: Vector3 = game.player_car.global_position + Vector3.RIGHT * 12
	relay.play(rival, "police", point_near + Vector3.FORWARD * 110)
	_check(alerts.is_empty(), "distant signatures never fill the local mix")
	relay.play(game.player, "raider", game.player_car.global_position)
	relay.play(rival, "police", point_near)
	_check(alerts == ["tell_police"], "one warning for a nearby offensive cast")
	if UserSettings.driver_voices and not preload("res://scripts/ui/driver_faces.gd").field_cast:
		_check(radio != null and radio._voice.playing and radio._current.get("id") == "police"
				and not radio._ribbon.visible, "danger overrides a local guard without duplicate subtitles")
		relay.play(game.player, "scrap", game.player_car.global_position)
		_check(radio != null and radio._current.get("id") == "police", "the active threat keeps the channel")
	relay.impact(rival, "police", point_near)
	_check(alerts.count("sig_police") == 1, "one positional payoff")
	game.player.take_hit({"attacker": game.bots[0], "weapon": "MG", "amount": 200})
	await _frames(101)
	_check(
		is_instance_valid(game.storm.watching) and battle._locals == [game.storm.watching.car],
		"spectator hears the car on camera"
	)
	# Force WAV and Ogg playback immediately before exit, as when leaving
	# a match during a signature. Weak references observe the mixer itself.
	var pending: Array[WeakRef] = []
	for stream in ["boom_lights", "tell_hero"]:
		var voice := AudioStreamPlayer.new()
		royale.add_child(voice)
		voice.stream = AudioDirector.load_stream(stream)
		voice.play()
		pending.append(weakref(voice.get_stream_playback()))
	await preload("res://scripts/audio/audio_shutdown.gd").release(self, royale)
	_check(pending.all(func(w): return w.get_ref() == null), "shutdown releases WAV and Ogg playbacks")
	print("AUDIO_DONE fails=", failures)
	quit(failures)

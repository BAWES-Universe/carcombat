extends Node
class_name AudioDirector

## One place for every one-shot sound and the music bed. Gameplay code calls
## the static helpers. Main creates the instance, with a lazy fallback for tools.
##
##     AudioDirector.play_mg(muzzle.global_position)
##     AudioDirector.play_rocket(pos)
##     AudioDirector.play_explosion(pos)            # big=false for a small pop
##     AudioDirector.play_impact(pos, strength)     # strength 0..1 (car-vs-car / wall hits)
##     AudioDirector.play_bullet_hit(pos)
##     AudioDirector.play_boost(pos)
##     AudioDirector.start_music() / stop_music()
##
## Master limits transients after the Music, SFX and Engine buses.

signal sound_played(id: String, pos: Vector3)

const DIR := "res://assets/audio/"
const VOICES := 24
const FIRE_GROUPS := [&"napalm_air", &"napalm_ground"]

static var _inst: AudioDirector

var _streams := {}
var _pool: Array[AudioStreamPlayer3D] = []
const THREATS := 3
const HEAVY := [
	"explosion", "explosion_small", "impact_metal", "rocket_launch", "power_launch",
	"homing_launch", "freeze_hit", "napalm"
]
const FOREGROUND := ["mg_shot", "boost", "boost_release", "flyby", "thaw", "freeze_fire", "napalm_launch"]
const TUNED := ["armed", "heat_pickup", "pickup", "pickup_power"]
const TAKES := ["", "_b", "_c"]
const REMOTE_LAUNCH := {
	"mg": "mg_shot", "rocket": "rocket_launch", "power": "power_launch", "homing": "homing_launch",
	"freeze": "freeze_fire", "napalm": "napalm_launch", "mines": "mine_drop"
}
var _take := {"mg_shot": 0, "bullet_hit": 0}
var _foreground := 0
var _next := 0
var _heavy := 0
var _fire_sources: Array[Node3D] = [null, null]
var _last_round := {}
var _clock := 0.0
var _next_ground := 0.0
var _next_far_strike := 0.0
var _next_far_shot := 0.0
var _dice := RandomNumberGenerator.new()
var _music: AudioStreamPlayer
var _score: AudioStreamSynchronized
var _opening := 0.0
var _entry_fade := 0.0
var _stakes := 0.0
var _deploying := false
var _ending: AudioStreamPlayer
var _ending_duck := 0.0
var _radio_duck := 0.0
var _radio_active := false
var signature_focus := 0.0
var _featured_until := 0.0
var _wind: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _ui: AudioStreamPlayer
var _rain_amount := 0.0
var _gust := 0.0
var _intensity := 0.0
var _pressure := 0.0
var _duck := 0.0
var _warning := false
var _refresh := 0.0
var _locals: Array = []
var _game
var _enabled := false


static func get_instance() -> AudioDirector:
	if is_instance_valid(_inst):
		return _inst
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	_inst = AudioDirector.new()
	_inst.name = "AudioDirector"
	tree.root.add_child.call_deferred(_inst)
	return _inst


## HUD players share the mixer's headless policy. Without an audio test,
## the dummy mixer can still hold a WAV when a fast simulation shuts down.
static func playback_enabled() -> bool:
	return DisplayServer.get_name() != "headless" or "--audio-test" in OS.get_cmdline_user_args()


## Dialogue rides the existing SFX bus. Dip only the score (including the ending)
## while a voice is audible, leaving engine feedback and warnings untouched.
static func radio_active(active: bool) -> void:
	if is_instance_valid(_inst):
		_inst._radio_active = active


static func ensure_buses() -> void:
	for spec in [["Music", -8.0], ["SFX", 0.0], ["Engine", -3.0]]:
		if AudioServer.get_bus_index(spec[0]) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, spec[0])
			AudioServer.set_bus_send(i, "Master")
			AudioServer.set_bus_volume_db(i, spec[1])
	var master := AudioServer.get_bus_index("Master")
	var has_limiter := false
	for e in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, e) is AudioEffectHardLimiter:
			has_limiter = true
	if not has_limiter:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		AudioServer.add_bus_effect(master, lim)


static func load_stream(id: String, loop := false) -> AudioStream:
	for ext in [".wav", ".ogg"]:
		var p: String = DIR + id + ext
		if ResourceLoader.exists(p):
			var s: AudioStream = load(p)
			if loop:
				# .import files are not committed, so loop flags are set here instead.
				if s is AudioStreamWAV and s.loop_mode != AudioStreamWAV.LOOP_FORWARD:
					s.loop_mode = AudioStreamWAV.LOOP_FORWARD
					s.loop_begin = 0
					s.loop_end = roundi(s.get_length() * s.mix_rate)
				elif s is AudioStreamOggVorbis and not s.loop:
					s.loop = true
			return s
	return null


func _enter_tree() -> void:
	if not is_instance_valid(_inst):
		_inst = self


func _exit_tree() -> void:
	if _inst == self:
		_inst = null


func _ready() -> void:
	ensure_buses()
	# UserSettings owns bus levels. Never override them on a map or match change.
	_enabled = playback_enabled()
	set_process(_enabled)
	if not _enabled:
		return
	for id in [
		"mg_shot",
		"rocket_launch",
		"explosion",
		"explosion_small",
		"impact_metal",
		"bullet_hit",
		"ground_hit",
		"boost",
		"pickup",
		"pickup_power",
		"cycle",
		"power_launch",
		"napalm_launch",
		"napalm",
		"mine_drop",
		"freeze_fire",
		"freeze_hit",
		"thunder",
		"warning",
		"landing",
		"gear",
		"boost_release",
		"heat_tick",
		"heat_pickup",
		"confirm",
		"burn_taken",
		"burn_dealt",
		"signature_ready",
		"armed",
		"thaw",
		"homing_launch",
		"flyby",
		"mg_shot_b",
		"mg_shot_c",
		"bullet_hit_b",
		"bullet_hit_c"
	]:
		_streams[id] = load_stream(id)
	for kind in SpecialWeapons.ORDER:
		_streams["rack_" + kind] = load_stream("rack_" + kind)
	for variant in ["hero", "desert", "police", "toxic"]:
		_streams["tell_" + variant] = load_stream("tell_" + variant)
	for variant in CarRoster.ORDER:
		_streams["sig_" + variant] = load_stream("sig_" + variant)
		_streams["cabin_" + variant] = load_stream("cabin_" + variant)
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 9.0
		p.max_distance = 155.0
		p.max_db = 0.0
		p.panning_strength = 0.85
		add_child(p)
		_pool.append(p)
	# Two of the 24 spatial voices track the nearest live fire sources.
	# A field of overlapping hazards still plays just one crackle bed.
	for i in FIRE_GROUPS.size():
		var p := _pool[VOICES - FIRE_GROUPS.size() + i]
		p.stream = load_stream(FIRE_GROUPS[i], true)
		p.max_distance = 75.0 if i == 0 else 48.0
		p.max_db = -5.0 if i == 0 else -9.0
		p.unit_size = 14.0
	_score = AudioStreamSynchronized.new()
	_score.stream_count = 2
	# Select the pair before start_music. MapRegistry.current still points at
	# the previous scene here. Only two music streams play during a match.
	var options = get_parent().get("game_options")
	var title := get_parent() == get_tree().current_scene and options == null
	var opts: Dictionary = options if options is Dictionary else {}
	var boom := title or night_score(opts)
	if boom and opts.get("tour") is int:
		_opening = 15.0 * clampi(opts.tour + 1, 1, 3)
	_score.set_sync_stream(0, load_stream("boom_lights" if boom else "music_loop", true))
	_score.set_sync_stream(1, load_stream("boom_pulse" if boom else "music_pursuit", true))
	_score.set_sync_stream_volume(1, -72)
	_music = _channel(_score, "Music")
	_ending = _channel(load_stream("boom_home"), "Music")
	_ending.volume_db = 0.0
	_music.volume_db = 1.0
	# Same survey as main.gd, including --map. Only one wind decoder runs.
	var terrain := MapRegistry.requested_id(opts)
	var wind_id := terrain + "_wind" if terrain in ["wafra", "jal"] else "wind_loop"
	_wind = _channel(load_stream(wind_id, true))
	_rain = _channel(load_stream("rain_roof", true))
	_ambience = _channel()
	_ui = _channel()
	get_viewport().gui_focus_changed.connect(_focus)


static func night_score(opts: Dictionary) -> bool:
	return opts.has("rivals") or opts.get("night_duel", false) or opts.get("tour") is int \
		or opts.get("title_screen", false) or opts.get("map") in ["corniche", "wafra", "shuwaikh", "souq"]


## The story page owns the cadence. Switching pages or exiting the scene
## cannot leave an orphan player. The main score keeps time underneath.
static func play_ending() -> void:
	if is_instance_valid(_inst) and _inst._ending and _inst._ending.stream:
		_inst._ending.play()


static func stop_ending() -> void:
	if is_instance_valid(_inst) and _inst._ending:
		_inst._ending.stop()


func _channel(stream: AudioStream = null, bus := "SFX") -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.volume_db = -60.0
	p.stream = stream
	add_child(p)
	return p


func _focus(control: Control) -> void:
	if control is BaseButton and not _ui.playing and control.is_visible_in_tree():
		_ui.stream = _streams.cycle
		_ui.pitch_scale = 1.4
		_ui.volume_db = -17
		_ui.play()


## Weather controller feeds normalized intensity. No timers or lightning prediction here.
static func set_weather(rain: float, gust := 0.0) -> void:
	if is_instance_valid(_inst):
		_inst._rain_amount = clampf(rain, 0.0, 1.0)
		_inst._gust = clampf(gust, 0.0, 1.0)


static func thunder() -> void:
	if is_instance_valid(_inst) and _inst._ambience:
		_inst._ambience.stream = _inst._streams.thunder
		_inst._ambience.volume_db = -9.0
		_inst._ambience.play()


## Only give full engines to the local cars. A 16-driver heat gets at most
## three extra pass-by voices, with some hysteresis to avoid seat chattering.
func _allocate() -> void:
	_game = get_parent().get_node_or_null("Game")
	_locals.clear()
	if _game and _game.mode_id() == "heatball" and not _game is OnlineMode:
		for index in _game.seats:
			_locals.append(_game.cars[index])
	elif _game and _game.mode_id() == "rush" and _game.get("cars") != null:
		for car in _game.cars:
			_locals.append(car)
	elif _game and ((_game is OnlineMode and _game.couch_session) or
			(not _game is OnlineMode and _game.get("seats") is Array and _game.seats.size() == 2)):
		for seat in _game.seats:
			_locals.append(seat.car)
	elif _game:
		# After elimination, follow the living car selected by the spectator camera.
		var storm = _game.get("storm")
		if storm and is_instance_valid(storm.watching):
			_locals.append(storm.watching.car)
		else:
			_locals.append(_game.player_car)
	else:
		var player := get_parent().get_node_or_null("Car")
		if player:
			_locals.append(player)

	# Read only local stakes at the same 8 Hz as voice allocation. Both
	# seats share the soundtrack. The more vulnerable driver sets the pace.
	_stakes = 0.0
	_deploying = false
	if _game and _game.state == MatchState.LIVE:
		if _game.time_left > 0 and _game.time_left < 20.0:
			_stakes = .31 * (1.0 - _game.time_left / 20.0)
		for local in _locals:
			if not is_instance_valid(local):
				continue
			var combat := local.get_node_or_null("Combat") as Combatant
			if combat and combat.alive:
				_deploying = _deploying or (combat.ceasefire and _game.mode_id() != "heatball")
				if combat.health <= .25 * combat.max_health:
					_stakes = maxf(_stakes, .33)
	var traffic := []
	var parked: bool = _game and _game.state == MatchState.LOBBY
	for car in get_tree().get_nodes_in_group("car"):
		var motor = car.get_node_or_null("CarAudio")
		if not motor or car.get_parent() != get_parent():
			continue
		var index := _locals.find(car)
		if index >= 0:
			motor.set_listener(self, index + 1 if _locals.size() == 2 else 0)
		elif parked:
			motor.set_listener(self, -2)
		else:
			var dist := _distance(car.global_position)
			traffic.append([dist - (3.0 if motor.role == -1 else 0.0), motor])
	traffic.sort_custom(func(a, b): return a[0] < b[0])
	for i in traffic.size():
		traffic[i][1].set_listener(self, -1 if i < THREATS and traffic[i][0] < 47 else -2)


func _distance(pos: Vector3) -> float:
	var distance := INF
	# In split royale a wreck can be kilometres from the car now on screen.
	# Follow each camera's live target for spatial culling and priority, but
	# keep engine, controller and reward channels bound to the real seats.
	var split: bool = _locals.size() == 2 and is_instance_valid(_game) and _game.cameras.size() == 2
	for i in _locals.size():
		var seat = _locals[i]
		if split and is_instance_valid(_game.cameras[i]) and is_instance_valid(_game.cameras[i].target):
			seat = _game.cameras[i].target
		if is_instance_valid(seat):
			distance = minf(distance, seat.global_position.distance_to(pos))
	return distance


## No timer or audio player on the projectile. SceneTree drops the group
## membership automatically on detonation, pool expiry or round cleanup.
static func follow_fire(source: Node3D, pool := false) -> void:
	if is_instance_valid(_inst) and _inst._enabled:
		source.add_to_group(FIRE_GROUPS[int(pool)])


func _choose_fire() -> void:
	for i in FIRE_GROUPS.size():
		var best := 75.0 if i == 0 else 48.0
		var chosen: Node3D
		for source in get_tree().get_nodes_in_group(FIRE_GROUPS[i]):
			var d := _distance(source.global_position)
			if is_instance_valid(_fire_sources[i]) and source == _fire_sources[i]:
				d -= 3.0
			if d < best:
				best = d
				chosen = source
		_fire_sources[i] = chosen


func _track_fire(delta: float) -> void:
	for i in FIRE_GROUPS.size():
		var p := _pool[VOICES - FIRE_GROUPS.size() + i]
		var source := _fire_sources[i]
		if not is_instance_valid(source) or not source.is_inside_tree():
			if p.playing:
				p.volume_linear = move_toward(p.volume_linear, 0.0, delta * 8.0)
				if p.volume_linear <= 0.001:
					p.stop()
			continue
		p.global_position = listener_position(source.global_position)
		if not p.playing:
			p.volume_linear = 0.01
			p.play()
		var level := 0.62 if i == 0 else 0.31
		p.volume_linear = move_toward(p.volume_linear, level, delta * (6.0 if i == 0 else 1.2))


## One listener viewport in split play. Reproject sounds nearer P2 through
## P2's chase view into the listener's frame so both seats hear nearby action.
func listener_position(pos: Vector3) -> Vector3:
	if _locals.size() != 2 or not is_instance_valid(_game):
		return pos
	var first: Camera3D = _game.cameras[0]
	var second: Camera3D = _game.cameras[1]
	if pos.distance_squared_to(first.global_position) <= pos.distance_squared_to(second.global_position):
		return pos
	return first.to_global(second.to_local(pos))


func _process(delta: float) -> void:
	_clock += delta
	signature_focus = move_toward(signature_focus, float(_clock < _featured_until),
		delta * (32.0 if _clock < _featured_until else 3.0))
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.12
		_allocate()
		_choose_fire()
	_track_fire(delta)
	var playing: bool = _game and _game.state == MatchState.LIVE
	var speed := 0.0
	var cover := 0.0
	for local in _locals:
		if is_instance_valid(local):
			speed = maxf(speed, local.speed_kmh)
			var engine = local.get_node_or_null("CarAudio")
			if engine:
				cover += engine.cover / _locals.size()
	var storm = _game.get("storm") if playing else null
	var closing: bool = storm != null and storm.closing
	var exposed: bool = storm != null and storm.exposed
	if closing and not _warning:
		_ui.stream = _streams.warning
		_ui.volume_db = -8
		_ui.pitch_scale = 1.0
		_ui.play()
	_warning = closing
	var wind := maxf(_gust, 1.0 if exposed else (0.55 if closing else 0.0))
	var volume := (0.074 + 0.27 * wind + 0.23 * clampf(speed / 215.0, 0, 1)) * (1.0 - cover * .62)
	var k := 1.0 - exp(-4.5 * delta)
	_wind.volume_linear = lerpf(_wind.volume_linear, volume, k)
	_wind.pitch_scale = 0.76 + clampf(speed / 260.0, 0, 0.72)
	_rain.volume_linear = lerpf(_rain.volume_linear, _rain_amount * 0.29 * (1.0 - cover * .72), k)
	if _rain_amount > 0.0 and not _rain.playing:
		_rain.play()
	elif _rain_amount == 0.0 and _rain.volume_linear < .002 and _rain.playing:
		_rain.stop()

	# Vertical score. The quiet and pursuit stems share a sample clock.
	# Duck just the score on nearby large transients, never the settings buses.
	var goal := 0.0
	if playing:
		if _deploying:
			# Leave the hand drums exposed during the rolling start. The
			# electronic rhythm drops in when the weapons go live.
			goal = minf(.18, speed / 820.0)
		else:
			goal = clampf(.31 + speed / 360.0 + _stakes + _pressure + (.32 if closing else 0.0), 0, 1)
	elif _game and _game.state == MatchState.COUNTDOWN:
		goal = .62
	_intensity = lerpf(_intensity, goal, 1.0 - exp(-(3.2 if goal > _intensity else 1.4) * delta))
	_pressure = move_toward(_pressure, 0.0, delta * .24)
	_duck = move_toward(_duck, 0.0, delta * 8.4)
	# Let the ending cadence take the foreground and return smoothly to
	# the same passage on an early exit. Never rewrite Music's user gain.
	_ending_duck = move_toward(_ending_duck, 26.0 if _ending.playing else 0.0,
		delta * (260.0 if _ending.playing else 26.0))
	_entry_fade = move_toward(_entry_fade, 0.0, delta * 480.0)
	_radio_duck = move_toward(_radio_duck, 5.0 if _radio_active else 0.0,
		delta * (84.0 if _radio_active else 11.0))
	_ending.volume_db = -_radio_duck
	_music.volume_db = 1.0 - _duck - _intensity * 1.8 - _ending_duck - _entry_fade - _radio_duck
	_score.set_sync_stream_volume(1, linear_to_db(maxf(.00025, _intensity)))


func play(id: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	var take := id
	if _take.has(id):
		take += TAKES[_take[id]]
		_take[id] = (_take[id] + 1) % TAKES.size()
	var s: AudioStream = _streams.get(take)
	if s == null or _pool.is_empty():
		return
	# Menu clicks use zero as their sentinel. Don't attenuate a UI confirmation
	# because the preview camera happens to be parked far from the map origin.
	if id == "cycle" and pos == Vector3.ZERO:
		_ui.stream = s
		_ui.pitch_scale = pitch
		_ui.volume_db = volume_db - 7
		_ui.play()
		sound_played.emit(id, pos)
		return
	var dist := _distance(pos)
	# No spatial voice can reach beyond 155 m. Leave room for the actual
	# camera offset, then discard inaudible volleys before stealing a voice.
	if dist > 175.0 and is_finite(dist):
		return
	# A squad firing across the arena should not displace a close cue
	# every frame. Give distant shots and strikes separate budgets. Hits
	# on either local car, nearby fire and all seat feedback bypass this.
	if dist > 25.0 and is_finite(dist):
		if id == "bullet_hit":
			if _clock < _next_far_strike:
				return
			_next_far_strike = _clock + .1
			volume_db -= 6.0 * smoothstep(25.0, 62.0, dist)
		elif id == "mg_shot":
			if _clock < _next_far_shot:
				return
			_next_far_shot = _clock + .054
			volume_db -= 3.0 * smoothstep(25.0, 78.0, dist)
	# Leave the tactical layer (incoming threats, impacts, confirmations)
	# untouched. Cut only competing non-local chatter under a callout.
	if dist > 12 and id in ["bullet_hit", "mg_shot", "ground_hit", "landing", "gear"]:
		volume_db -= signature_focus * 5.0
	var heavy := id in HEAVY or id.begins_with("sig_") or id.begins_with("tell_")
	if heavy and dist < 41.0:
		_pressure = .53
		_duck = maxf(_duck, (4.7 if id == "explosion" else 2.1) * (1.0 - dist / 41.0))
	var p: AudioStreamPlayer3D
	# Keep the same 24 spatial voices even in Dust Crown. A distant burst
	# can't steal the sound of the local rack, a near miss or an explosion.
	if dist < 30.0 and heavy:
		p = _pool[_heavy]
		_heavy = (_heavy + 1) % 6
	elif dist < 13.0 and (id in FOREGROUND or id in TUNED):
		p = _pool[6 + _foreground]
		_foreground = (_foreground + 1) % 4
	else:
		p = _pool[10 + _next]
		_next = (_next + 1) % (VOICES - 10 - FIRE_GROUPS.size())
	p.stream = s
	p.global_position = listener_position(pos)
	p.volume_db = volume_db - 5.0
	p.pitch_scale = pitch if id in TUNED or id.begins_with("tell_") else pitch * _dice.randf_range(0.94, 1.06)
	p.play()
	sound_played.emit(id, pos)


static func _do(id: String, pos: Vector3, vol := 0.0, pitch := 1.0) -> void:
	if not is_instance_valid(_inst) and DisplayServer.get_name() == "headless":
		return
	var d := get_instance()
	if d and d.is_inside_tree():
		d.play(id, pos, vol, pitch)


## Car-bound switch clicks must not trail behind a speeding driver.
## Use the actual seat even when two cars are on top of one another.
static func play_selector(car: Node3D, id: String, pitch := 1.0) -> void:
	if is_instance_valid(_inst) and _inst._enabled:
		var motor = car.get_node_or_null("CarAudio")
		if motor and motor.role >= 0:
			motor.play_readout(id, -8.0, pitch)


## Route award and damage feedback through the actual seat rather than the
## projectile or world position. A missing / remote / unallocated seat is silent.
static func play_signature_ready(car: Node) -> void:
	if is_instance_valid(_inst) and _inst._enabled and is_instance_valid(car):
		var motor = car.get_node_or_null("CarAudio")
		if motor and motor.role >= 0:
			motor.signature_ready()


static func play_burn_tick(car: Node, victim: bool, amount := 0.0) -> void:
	if is_instance_valid(_inst) and _inst._enabled and is_instance_valid(car):
		var motor = car.get_node_or_null("CarAudio")
		if motor and motor.role >= 0:
			motor.burn_tick(victim, amount)


## Networked matches call this on confirmed damage events instead of the
## local Combatant hit signal. A rejected shot stays silent.
static func play_confirm(car: Node3D, amount: float) -> void:
	if is_instance_valid(_inst) and _inst._enabled:
		var motor = car.get_node_or_null("CarAudio")
		if motor and motor.role >= 0:
			motor.confirm(amount)


## Called only for another driver's replicated fire row. Never infer hits
## or replay the local driver's muzzle sound on receipt of a server echo.
static func play_remote_launch(weapon: String, origin: Vector3) -> void:
	if REMOTE_LAUNCH.has(weapon):
		_do(REMOTE_LAUNCH[weapon], origin, -4.0 if weapon == "mg" else 0.0)


static func play_mg(pos: Vector3, car: Node3D = null) -> void:
	if is_instance_valid(_inst) and car and car in _inst._locals:
		# Give the first round after a lull more weight. Each seat has
		# its own attack, independent of bots, echoes and the other gun.
		var id := car.get_instance_id()
		var opening := _inst._clock - float(_inst._last_round.get(id, -1.0)) > 0.19
		_inst._last_round[id] = _inst._clock
		_do("mg_shot", pos, 0.5 if opening else -1.25, 0.95 if opening else 1.0)
	else:
		_do("mg_shot", pos, -4.0)


static func play_ground_hit(pos: Vector3) -> void:
	# Don't let far-off scenery chips evict the near hit sounds.
	if is_instance_valid(_inst) and _inst._enabled and _inst._clock >= _inst._next_ground \
			and _inst._distance(pos) < 54.0:
		_inst._next_ground = _inst._clock + 0.04
		_do("ground_hit", pos, -6.0)


static func play_rocket(pos: Vector3) -> void:
	_do("rocket_launch", pos, 0.0)


static func play_explosion(pos: Vector3, big := true) -> void:
	_do("explosion" if big else "explosion_small", pos, 4.0 if big else 0.0)
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root.get_camera_3d() and tree.root.get_camera_3d().has_method("add_shake"):
		var cam := tree.root.get_camera_3d()
		var d := cam.global_position.distance_to(pos)
		cam.add_shake(clampf((1.0 if big else 0.4) * (1.0 - d / 60.0), 0.0, 1.0))


## Called from body_entered, while contact normals are still available.
## The physics server reports normals in world space. A tyre landing or a
## side brushing a rail at 150 km/h is not a 150 km/h head-on collision.
static func wall_approach(car: RigidBody3D, body: StaticBody3D, incoming: Vector3) -> float:
	if not is_instance_valid(_inst) or not _inst._enabled or incoming.length_squared() <= 49.0:
		return 0.0
	var state := PhysicsServer3D.body_get_direct_state(car.get_rid())
	var speed := 0.0
	if state:
		for i in state.get_contact_count():
			if state.get_contact_collider(i) == body.get_rid():
				var normal := state.get_contact_local_normal(i)
				if normal.y < .65:  # suspension / landing cue owns the ground
					speed = maxf(speed, -normal.dot(incoming))
	return speed


static func play_impact(pos: Vector3, strength := 0.6) -> void:
	_do("impact_metal", pos, linear_to_db(clampf(strength, 0.05, 1.0)) + 2.0, lerpf(1.15, 0.85, strength))


static func play_bullet_hit(pos: Vector3) -> void:
	_do("bullet_hit", pos, -5.5)


## Any loaded cue by id (pickups, special weapons, ...).
static func play_sfx(id: String, pos: Vector3, vol := 0.0, pitch := 1.0) -> void:
	_do(id, pos, vol, pitch)


static func play_boost(pos: Vector3) -> void:
	_do("boost", pos, 0.0)


static func start_music() -> void:
	var d := get_instance()
	if d == null:
		return
	if not d.is_node_ready():
		d.ready.connect(start_music, CONNECT_ONE_SHOT)
		return
	if not d._enabled:
		return
	if d._music.stream and not d._music.playing:
		# Later phrases start on a sustained chord, away from a zero
		# crossing. Fade in for 75 ms to avoid a click on a tournament cut.
		if d._opening > 0:
			d._entry_fade = 36.0
			d._music.volume_db = -d._entry_fade
		d._music.play(d._opening)
	if d._wind.stream and not d._wind.playing:
		d._wind.play()


static func stop_music() -> void:
	var d := get_instance()
	if d and d._music:
		d._music.stop()
		d._ending.stop()

extends Node
class_name AudioDirector

## One place for every one-shot sound and the music bed. Gameplay code calls the static helpers;
## no autoload needed (the instance is created by main.gd, or lazily on first use):
##
##     AudioDirector.play_mg(muzzle.global_position)
##     AudioDirector.play_rocket(pos)
##     AudioDirector.play_explosion(pos)            # big=false for a small pop
##     AudioDirector.play_impact(pos, strength)     # strength 0..1 (car-vs-car / wall hits)
##     AudioDirector.play_bullet_hit(pos)
##     AudioDirector.play_boost(pos)
##     AudioDirector.start_music() / stop_music()
##
## Buses (created at runtime so there is no shared .tres to merge): Master <- Music, SFX, Engine.
## Master has a limiter so a 6-car pile-up of explosions cannot clip.

signal sound_played(id: String, pos: Vector3)

const DIR := "res://assets/audio/"
const VOICES := 24

static var _inst: AudioDirector

var _streams := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0
var _music: AudioStreamPlayer
var _wind: AudioStreamPlayer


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
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(master, lim)


static func load_stream(id: String, loop := false) -> AudioStream:
	for ext in [".wav", ".ogg"]:
		var p: String = DIR + id + ext
		if ResourceLoader.exists(p):
			var s: AudioStream = load(p)
			if loop:
				# .import files are not committed, so loop flags are set here instead.
				if s is AudioStreamWAV:
					s.loop_mode = AudioStreamWAV.LOOP_FORWARD
					s.loop_begin = 0
					s.loop_end = int(s.get_length() * s.mix_rate)
				elif s is AudioStreamOggVorbis:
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
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		for bus in ["Master","Music","Engine","SFX"]:
			if cfg.has_section_key("audio", bus):
				var value := clampf(float(cfg.get_value("audio", bus)), 0, 100)
				AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), linear_to_db(value / 100.0))
	for id in ["mg_shot", "rocket_launch", "explosion", "explosion_small", "impact_metal",
			"bullet_hit", "boost"]:
		_streams[id] = load_stream(id)
	# Pickups + special weapons (#23); optional, so a missing file only mutes that cue.
	for id in ["pickup", "pickup_power", "cycle", "power_launch", "napalm_launch", "napalm",
			"mine_drop", "freeze_fire", "freeze_hit"]:
		var s := load_stream(id)
		if s != null:
			_streams[id] = s
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 14.0
		p.max_distance = 220.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.panning_strength = 0.8
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.stream = load_stream("music_loop", true)
	add_child(_music)
	_wind = AudioStreamPlayer.new()
	_wind.bus = "SFX"
	_wind.volume_db = -20.0
	_wind.stream = load_stream("wind_loop", true)
	add_child(_wind)


func play(id: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	var s: AudioStream = _streams.get(id)
	if s == null or _pool.is_empty():
		return
	var p: AudioStreamPlayer3D = _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = s
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.play()
	sound_played.emit(id, pos)


static func _do(id: String, pos: Vector3, vol := 0.0, pitch := 1.0) -> void:
	var d := get_instance()
	if d and d.is_inside_tree():
		d.play(id, pos, vol, pitch)


static func play_mg(pos: Vector3) -> void:
	_do("mg_shot", pos, -4.0)

static func play_rocket(pos: Vector3) -> void:
	_do("rocket_launch", pos, 0.0)

static func play_explosion(pos: Vector3, big := true) -> void:
	_do("explosion" if big else "explosion_small", pos, 4.0 if big else 0.0)
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root.get_camera_3d() and tree.root.get_camera_3d().has_method("add_shake"):
		var cam := tree.root.get_camera_3d()
		var d := cam.global_position.distance_to(pos)
		cam.add_shake(clampf((1.0 if big else 0.4) * (1.0 - d / 60.0), 0.0, 1.0))

static func play_impact(pos: Vector3, strength := 0.6) -> void:
	_do("impact_metal", pos, linear_to_db(clampf(strength, 0.05, 1.0)) + 2.0, lerpf(1.15, 0.85, strength))

static func play_bullet_hit(pos: Vector3) -> void:
	_do("bullet_hit", pos, -6.0)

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
	if DisplayServer.get_name() == "headless":
		return
	if d._music.stream and not d._music.playing:
		d._music.play()
	if d._wind.stream and not d._wind.playing:
		d._wind.play()

static func stop_music() -> void:
	var d := get_instance()
	if d and d.is_node_ready():
		d._music.stop()

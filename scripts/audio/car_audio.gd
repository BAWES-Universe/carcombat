extends Node3D

## Read-only powertrain telemetry. Director assigns a full non-positional mix
## to local seats, a single spatial motor to each nearby rival and silence to
## distant cars. This sound model never edits the simulation or any input.
# Each drift-earned fifth of the meter adds a step from the score's D octave.
const BANK_NOTES := [0, 0, 1, 4, 7, 12]
const GEARS := [0.0, 42.0, 73.0, 105.0, 136.0, 168.0, 230.0]
const RPM_IDLE := 960.0
const RPM_HIGH := 6550.0
const LAYERS := [
	"engine_idle", "engine_low", "engine_high", "boost_hold", "road", "tire_squeal", "tire_gravel", "scrape"
]
## Exhaust formant and intake emphasis for the six drivers.
const TONE := {
	"hero": [1.0, 1.0],
	"raider": [1.14, 1.18],
	"scrap": [0.79, 0.78],
	"desert": [0.91, 1.07],
	"police": [0.86, 0.94],
	"toxic": [1.09, 1.23],
}

var car: CarController
var rpm := RPM_IDLE
var gear := 1
var role := -2
var _director
var _layers: Array[AudioStreamPlayer] = []
var _pass_by: AudioStreamPlayer3D
var _last_pos: Vector3
var _load := 0.0
var _shift := 0.0
var _fall := 0.0
var _flight := 0.0
var _boosting := false
var _spool := 0.0
var _release_cd := 0.0
var _readout: AudioStreamPlayer
var _strike: AudioStreamPlayer
var _hit: AudioStreamPlayer
var _hit_delay := 0.0
var _reward: AudioStreamPlayer
var _burn: AudioStreamPlayer
var _next_reward := 0.0
var _next_burn := 0.0
var _last_heat := 0.0
var _bank := 0
var _surface := 0.0
var _scraping := 0.0
var _last_speed := 0.0
var _settled := 0.0
var _passing := 0.0
var _pulse := 0.0
var cover := 0.0
var _roof := false
var _probe_delay := 0.0
var _reflection: AudioEffectReverb
var _cabin := -1


func _ready() -> void:
	set_physics_process(false)


## A gentle pan separates split-seat engines, even across opposite ends of
## the arena. Each sub-bus still routes through the user's engine/SFX slider.
static func _seat_bus(bus: String, seat: int) -> String:
	if seat == 0 and bus == "SFX":
		return bus
	var channel := bus + (" P" + str(seat) if seat else " Cabin")
	if AudioServer.get_bus_index(channel) == -1:
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, channel)
		AudioServer.set_bus_send(index, bus)
		if bus == "Engine":
			var room := AudioEffectReverb.new()
			room.room_size = .53
			room.damping = .48
			room.hipass = .25
			room.dry = 1.0
			room.wet = 0.0
			AudioServer.add_bus_effect(index, room)
			AudioServer.set_bus_effect_enabled(index, 0, false)
		if seat:
			var positioner := AudioEffectPanner.new()
			positioner.pan = -0.29 if seat == 1 else 0.29
			AudioServer.add_bus_effect(index, positioner)
	return channel


func set_listener(director, seat: int) -> void:
	if role == seat:
		return
	role = seat
	_settled = 0.0
	_passing = 0.0
	_director = director
	set_physics_process(role != -2)
	_last_pos = car.global_position
	_spool = 0.0
	_boosting = false
	if _readout:
		_readout.stop()
		_hit.stop()
	if _strike:
		_strike.stop()
	if _reward:
		_reward.stop()
	if _burn:
		_burn.stop()
	_next_reward = 0.0
	_next_burn = 0.0
	if _pass_by:
		_pass_by.stop()
	for p in _layers:
		p.stop()
	if role == -2:
		return
	if role == -1:
		if not _pass_by:
			_pass_by = AudioStreamPlayer3D.new()
			_pass_by.bus = "Engine"
			_pass_by.unit_size = 9.0
			_pass_by.max_db = -5.0
			_pass_by.max_distance = 56.0
			_pass_by.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
			_pass_by.volume_db = -11.0
			_pass_by.stream = AudioDirector.load_stream("engine_low", true)
			add_child(_pass_by)
		return
	if _layers.is_empty():
		_readout = AudioStreamPlayer.new()
		_hit = AudioStreamPlayer.new()
		add_child(_readout)
		add_child(_hit)
		var combat = car.get_node_or_null("Combat")
		if combat:
			combat.hit_dealt.connect(_on_hit_dealt)
		for id in LAYERS:
			var p := AudioStreamPlayer.new()
			p.name = id
			p.stream = AudioDirector.load_stream(id, true)
			p.volume_db = -80.0
			add_child(p)
			_layers.append(p)
	for i in _layers.size():
		_layers[i].bus = _seat_bus("Engine" if i < 4 else "SFX", role)
	_readout.bus = _seat_bus("SFX", role)
	_hit.bus = _readout.bus
	_last_heat = car.heat
	_bank = _heat_bank()
	_cabin = AudioServer.get_bus_index(_layers[0].bus)
	_reflection = AudioServer.get_bus_effect(_cabin, 0)
	cover = 0.0
	_reflection.wet = 0.0
	AudioServer.set_bus_effect_enabled(_cabin, 0, false)


func play_readout(id: String, volume_db: float, pitch := 1.0) -> void:
	_readout.stream = _director._streams[id]
	_readout.volume_db = volume_db
	_readout.pitch_scale = pitch
	_readout.play()
	_director.sound_played.emit(id, car.global_position)


## Lazy, non-spatial voices. The unlock flourish can finish even if the
## driver instantly cycles, drifts or uses their signature. A fresh burn
## cue has room for one victim, even when overlapping pools tick together.
func signature_ready() -> void:
	if _director._clock < _next_reward:
		return
	_next_reward = _director._clock + 1.0
	if not _reward:
		_reward = AudioStreamPlayer.new()
		add_child(_reward)
	_reward.bus = _readout.bus
	_reward.stream = _director._streams.signature_ready
	_reward.volume_db = -6.0
	_reward.play()
	_director._duck = maxf(_director._duck, 3.2)
	_director.sound_played.emit("signature_ready", car.global_position)


func burn_tick(victim: bool, amount := 0.0) -> void:
	# If two drivers ignite one another, let the urgent warning replace
	# the outgoing tick. An outgoing tick can never replace that warning.
	if _director._clock < _next_burn and (not victim or _burn.stream == _director._streams.burn_taken):
		return
	_next_burn = _director._clock + .45
	if not _burn:
		_burn = AudioStreamPlayer.new()
		add_child(_burn)
	var id := "burn_taken" if victim else "burn_dealt"
	_burn.bus = _readout.bus
	_burn.stream = _director._streams[id]
	# Weight the first catch, then keep the smoulder out of the way of
	# voice lines and engine detail. Reuse the same per-seat voice.
	var weight := clampf(amount / 14.0, 0.0, 1.0)
	_burn.pitch_scale = lerpf(1.09, 0.84, weight)
	_burn.volume_db = (-11.0 if victim else -14.0) + 5.5 * weight
	_burn.play()
	_director.sound_played.emit(id, car.global_position)


## The spatial signature stays audible to rivals. Give the firing driver
## a matching pair of low knocks through the cabin, even at high speed.
## One lazily allocated voice per seat, independent of confirmation tones.
func play_signature(variant: String) -> void:
	if role < 0 or not _readout or not is_instance_valid(_director):
		return
	var id := "cabin_" + variant
	var stream: AudioStream = _director._streams.get(id)
	if not stream:
		return
	if not _strike:
		_strike = AudioStreamPlayer.new()
		_strike.volume_db = -6
		add_child(_strike)
	_strike.bus = _readout.bus
	_strike.stream = stream
	_strike.play()
	_director._duck = maxf(_director._duck, 4.2)
	_director.sound_played.emit(id, car.global_position)


func _on_hit_dealt(info: Dictionary) -> void:
	# Both HUDs already play burn_dealt for positive Napalm damage.
	if info.get("weapon") != "NAPALM":
		confirm(float(info.get("amount", 0.0)))


## A blocked hit, an online prediction, or several victims in one blast
## must never stack pings.
func confirm(damage: float) -> void:
	if role < 0 or damage <= 0.0 or _hit_delay > 0.0 or not is_instance_valid(_director):
		return
	_hit_delay = .096
	var strength := clampf(damage / 38.0, .0, 1.0)
	_hit.stream = _director._streams.confirm
	_hit.pitch_scale = 1.07 - .24 * strength
	_hit.volume_db = -14.0 + 6.0 * strength
	_hit.play()
	_director.sound_played.emit("confirm", car.global_position)


func _heat_bank() -> int:
	# The meter bleeds a fraction of a point immediately on reaching full.
	if car.heat >= car.heat_max - .15:
		return 5
	return floori(car.heat * 5.0 / car.heat_max)


func _heat_feedback(boost: bool, delta: float) -> void:
	_hit_delay = maxf(0, _hit_delay - delta)
	var reached := _heat_bank()
	if reached > _bank:
		# A drift tops out below one Heat per tick. Larger changes like pads
		# have their own cues. A weapon switch takes priority over a meter step.
		if car.drifting and not boost and car.heat - _last_heat < 2.0 and not _readout.playing:
			play_readout("heat_tick", -11.0, pow(2.0, BANK_NOTES[reached] / 12.0))
		_bank = reached
	elif car.heat < car.heat_max * _bank * .2 - 3.0:
		_bank = reached
	_last_heat = car.heat


## Gear changes have a dead band. The next gear starts at the revs reached
## by the same wheel speed through its taller ratio.
static func rpm_for(speed_kmh: float, throttle: float, airborne: bool, previous := 1) -> Array:
	var speed := absf(speed_kmh)
	var g := clampi(previous, 1, GEARS.size() - 1)
	while g < GEARS.size() - 1 and speed > GEARS[g]:
		g += 1
	while g > 1 and speed < GEARS[g - 1] - 6.0:
		g -= 1
	var rev := maxf(RPM_IDLE, RPM_HIGH * speed / GEARS[g])
	if g == 1:
		# Clutch take-up can be heard before the car gets moving.
		rev = maxf(rev, RPM_IDLE + 2080.0 * absf(throttle))
	if airborne:
		rev = lerpf(RPM_IDLE, RPM_HIGH, absf(throttle))
		g = previous
	return [clampf(rev, RPM_IDLE, RPM_HIGH), g]


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_director):
		set_listener(null, -2)
		return
	var combat = car.get_node_or_null("Combat")
	var alive: bool = combat == null or combat.alive
	var drive := car.forward_speed
	# Frozen remote bodies receive interpolated transforms instead of impulses.
	if car.input_source is RemoteCarInput:
		drive = (car.global_position - _last_pos).dot(-car.global_basis.z) / delta
	_last_pos = car.global_position
	var reverse := drive < -0.7
	var throttle := maxf(0, -car.throttle if reverse else car.throttle)
	var speed := absf(drive) * 3.6
	var result := rpm_for(speed, throttle, car.airborne, gear)
	var target: float = result[0]
	var next: int = result[1]
	if reverse:
		target = clampf(RPM_IDLE + speed * 112.0, RPM_IDLE, RPM_HIGH)
		next = 1
	var upshift := next > gear
	_shift = maxf(_shift - delta, 0.0)
	if next != gear and _shift == 0.0 and alive and absf(_last_speed - speed) < 28.0 and role >= 0:
		_shift = .14
		_director.play("gear", car.global_position, -4.0 if upshift else -9.0, 1.0 if upshift else 1.18)
	gear = next
	_last_speed = speed
	rpm = lerpf(rpm, target, 1.0 - exp(-(21.0 if _shift > 0 else 9.5) * delta))
	var load_target := throttle * (0.16 if _shift > 0.07 else 1.0)
	_load = lerpf(_load, load_target, 1.0 - exp(-19.0 * delta))
	var tone: Array = TONE.get(car.get_meta("visual_variant", "hero"), TONE.hero)
	var pitch: float = tone[0]
	var game = _director._game
	var parked: bool = is_instance_valid(game) and game.state in [MatchState.LOBBY, MatchState.RESULTS]
	if role == -1:
		_traffic(pitch, speed, alive and not parked, delta)
		return
	_underpass(delta)
	var gain := 0.0
	if alive and car.is_visible_in_tree() and not parked:
		gain = .42 if role == 0 else .31
		if not car.input_enabled:
			gain *= .49
	var boost := car.nitro_active and alive
	if boost and not _boosting and combat == null:
		# Combatant already emits the ignition cue in combat playlists.
		AudioDirector.play_boost(car.global_position)
	_heat_feedback(boost, delta)
	_release_cd = maxf(0, _release_cd - delta)
	if not boost and _boosting and _spool > .25 and _release_cd == 0.0 and alive:
		_director.play("boost_release", car.global_position, -3.0, .78 + .37 * _spool)
		_release_cd = .34
	_spool = move_toward(_spool, float(boost), delta * (2.6 if boost else 4.7))
	_boosting = boost
	# Three firing rates reduce pitch stretching. Equal-power crossfades
	# keep the exhaust audible as one independent recording gives way to another.
	var idle := 1.0 - smoothstep(990.0, 1880.0, rpm)
	var high := smoothstep(2760.0, 4610.0, rpm)
	# At the limiter, a short fuel cut puts a pulse in the exhaust note.
	# Transients get a little more room without moving the user's bus gains.
	_pulse = fmod(_pulse + delta * 9.4, 1.0)
	var cut := smoothstep(.961, .995, rpm / RPM_HIGH) * (1.0 - smoothstep(.0, .32, _pulse))
	var motor := gain * (.53 + _load * .45) * (1.0 - .3 * cut) * db_to_linear(-.38 * _director._duck)
	var rev := rpm * pitch * (1.0 - .017 * cut)
	# Let the engine catch as the wheels stop, then settle into a quiet,
	# irregular burble. Avoid a held note under the music at the grid.
	var resting := throttle < .06 and speed < 4.0 and not boost
	_settled = move_toward(_settled, float(resting), delta * (.7 if resting else 12.0))
	var age: float = _director._clock + role * 1.37
	var breath := .027 * sin(2.8 * age) + .016 * sin(5.15 * age)
	var idle_level := lerpf(.37, .138, smoothstep(.1, 1.0, _settled))
	var focus := db_to_linear(-3.0 * _director.signature_focus)
	_mix(0, sqrt(idle) * gain * idle_level * focus, (rev / RPM_IDLE) * (1.0 + breath), delta)
	motor *= focus
	_mix(1, sqrt(1.0 - idle - high) * motor, rev / 2400.0, delta)
	_mix(2, sqrt(high) * motor * tone[1], rev / 4800.0, delta)
	var boost_pitch := .61 + .22 * _spool + speed / 431.0
	_mix(3, gain * (.68 + .37 * _spool) if boost else 0.0, boost_pitch, delta)
	_contact(delta, gain)


## Probe real geometry, including bridges that may disappear mid-race.
## One ray per local seat every eighth of a second. Bypass the DSP outdoors.
func _underpass(delta: float) -> void:
	_probe_delay -= delta
	if _probe_delay <= 0.0:
		_probe_delay = .125
		var origin := car.global_position + Vector3.UP * .38
		var query := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.UP * 13, 1, [car.get_rid()])
		var hit := car.get_world_3d().direct_space_state.intersect_ray(query)
		_roof = hit.get("collider") is StaticBody3D
	var amount := move_toward(cover, 1.0 if _roof else 0.0, delta * (5.6 if _roof else 2.9))
	if amount != cover:
		_reflection.wet = .16 * amount
		if cover == 0.0 or amount == 0.0:
			AudioServer.set_bus_effect_enabled(_cabin, 0, amount > 0.0)
		cover = amount


func _traffic(pitch: float, speed: float, alive: bool, delta: float) -> void:
	# This voice is a pass-by, not an extra idling engine. The old
	# three always-on 0.52x loops could sustain one note indefinitely.
	var moving := smoothstep(4.0, 26.0, speed)
	var level := maxf(moving, _load * .5) if alive and car.is_visible_in_tree() else 0.0
	_passing = move_toward(_passing, level, delta * 6.5)
	if _passing <= .001:
		if _pass_by.playing:
			_pass_by.stop()
		return
	_pass_by.global_position = _director.listener_position(car.global_position)
	_pass_by.pitch_scale = clampf(rpm * pitch / 2400.0, .52, 2.36)
	_pass_by.volume_db = -17.0 + 5.0 * _load + linear_to_db(_passing) - 5.0 * _director.signature_focus
	if not _pass_by.playing:
		_pass_by.play()


func _contact(delta: float, gain: float) -> void:
	if car.airborne:
		_flight += delta
		_fall = maxf(_fall, -car.linear_velocity.y)
	else:
		if _flight > .14 and _fall > 3.5 and gain > .22:
			var force := clampf(_fall / 16.0, .28, 1.0)
			_director.play("landing", car.global_position, linear_to_db(force), 1.24 - force * .41)
		_fall = 0.0
		_flight = 0.0
	var speed := clampf(car.speed_kmh / 160.0, 0.0, 1.2)
	var grounded := car.grounded_wheels > 0 and car.input_enabled
	var slide := smoothstep(2.3, 13.0, car.slip) if grounded else 0.0
	if grounded:
		if car.handbrake:
			slide = maxf(slide, .57 * speed)
		if car.forward_speed > 5.0 and car.throttle < -.55:
			slide = maxf(slide, .42 * speed)
	_surface = lerpf(_surface, 1.0 if _on_sand() else 0.0, 1.0 - exp(-12 * delta))
	# A side rubbing a static surface produces a sustained rasp. Wheel
	# suspension does not count as chassis contact in this raycast model.
	var rubbing := false
	if car.contact_monitor and grounded and speed > .12 and car.get_contact_count() > 0:
		var state := PhysicsServer3D.body_get_direct_state(car.get_rid())
		if state:
			for i in state.get_contact_count():
				if state.get_contact_local_normal(i).y < .65 and state.get_contact_collider_object(i) is StaticBody3D:
					rubbing = true
					break
	_scraping = move_toward(_scraping, 1.0 if rubbing else 0.0, delta * 6.7)
	var wet: float = _director._rain_amount * (1.0 - cover)
	gain *= 1.45
	var roll := minf(1.0, speed * 1.4) * gain if grounded else 0.0
	_mix(4, roll * (.23 + .2 * wet), .49 + speed * .84, delta)
	_mix(5, gain * slide * (.57 - .38 * _surface), .78 + slide * .21 + speed * .11, delta)
	_mix(6, _surface * (slide * gain * .48 + roll * .22), .67 + speed * .55, delta)
	_mix(7, gain * _scraping * speed * .48, .74 + speed * .55, delta)


func _on_sand() -> bool:
	if car._wheels.size() < 3 or not car._wheels[2].is_colliding():
		return false
	var body = car._wheels[2].get_collider()
	if not body or body.name != "Ground":
		return false
	var id: String = MapRegistry.active().id
	if id in ["wafra", "jal"]:
		var p: Vector3 = car._wheels[2].get_collision_point()
		return loose_surface(id, Vector2(p.x, p.z))
	return id in ["junkyard", "canyon", "mutla", "flare_field"]


## Match the painted tarmac in wafra_land and jal_land. Use the existing
## suspension probe so the terrain beneath a flyover never bleeds through.
static func loose_surface(id: String, p: Vector2) -> bool:
	var q := p.abs()
	if id == "wafra":
		q = q.min((q - Vector2(480, 480)).abs())
		return minf(q.x, q.y) > 10.0 and absf(p.length() - 792.0) > 10.0
	return minf(q.x, q.y) > 10.0 and absf(p.length() - 832.0) > 10.0


func _mix(index: int, level: float, pitch: float, delta: float) -> void:
	var p := _layers[index]
	if p.stream == null:
		return
	var smooth := lerpf(p.volume_linear, level, 1.0 - exp(-29.0 * delta))
	if smooth < .002 and level < .002:
		p.volume_db = -80.0
		if p.playing:
			p.stop()
		return
	p.volume_linear = smooth
	p.pitch_scale = clampf(pitch, .3, 2.45)
	if not p.playing:
		p.play()

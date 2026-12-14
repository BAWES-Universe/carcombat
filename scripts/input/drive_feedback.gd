extends Node

## Local output only. Effects observe real car and match events, never feed
## input back into simulation and never run on bots or remote cars.
var game
var _channels: Array[Channel] = []
var _celebrating := false
var _last_gate := 0
var _focused := true


## One controller, one motor mix. Feedback always has a short hardware timeout
## so it stops even when the game loses focus, stalls or changes scenes.
class Channel:
	# Each signature has a first impact, a measured gap, then a reply.
	# Vector3 values are weak motor, strong motor and duration in seconds.
	# Entry two is the reply onset in ms, aligned with the cabin audio.
	const STRIKES := {
		"hero": [Vector3(.74, .92, .115), 160, Vector3(.22, .66, .13)],
		"raider": [Vector3(.78, .23, .064), 110, Vector3(.92, .33, .09)],
		"scrap": [Vector3(.25, .90, .13), 210, Vector3(.39, .82, .09)],
		"desert": [Vector3(.49, .69, .18), 240, Vector3(.58, .91, .14)],
		"police": [Vector3(.92, .21, .045), 100, Vector3(.75, .26, .064)],
		"toxic": [Vector3(.85, .31, .14), 220, Vector3(.23, .84, .135)],
	}
	var _reply_at := 0
	var _reply := Vector3.ZERO
	var car: CarController
	var combat: Combatant
	var device := -1
	var _has_light := false
	var _shown := Color.BLACK
	var _until := 0
	var _strength := 0.0
	var _boost := false
	var _fall := 0.0
	var _shots := 0
	var _sequence := 0

	func _init(driver: CarController) -> void:
		car = driver
		combat = car.get_node_or_null("Combat")
		if combat:
			combat.hit_taken.connect(_hit)
			combat.died.connect(_wrecked)
			car.child_entered_tree.connect(_watch_special)
			_watch_special(car.get_node_or_null("Specials"))

	func _watch_special(node: Node) -> void:
		if node is SpecialWeapons and not node.fired.is_connected(_special):
			node.fired.connect(_special)
			node.signature_ready.connect(_signature_ready)

	func _signature_ready() -> void:
		# Rising double tap. Leave the strong motor to hits and activation.
		var now := Time.get_ticks_msec()
		if pulse(0.38, 0.09, 0.052, now):
			_reply_at = now + 120
			_reply = Vector3(0.54, 0.13, 0.072)

	func _special(kind: String) -> void:
		if kind != "special":
			pulse(0.74, 0.42, 0.16)
			return
		# SpecialWeapons.fired only arrives after a successful activation.
		var rack := car.get_node_or_null("Specials") as SpecialWeapons
		if not rack or not rack.signature or not STRIKES.has(rack.signature.variant):
			return
		var variant: String = rack.signature.variant
		var audio = car.get_node_or_null("CarAudio")
		if audio:
			audio.play_signature(variant)
		var strike: Array = STRIKES[variant]
		var attack: Vector3 = strike[0]
		var now := Time.get_ticks_msec()
		if pulse(attack.x, attack.y, attack.z, now):
			_reply_at = now + int(strike[1])
			_reply = strike[2]

	func _reply_if_due(now: int) -> void:
		if not _reply_at or now < _reply_at:
			return
		# Drop stale beats after a long frame, focus loss or device change.
		if now - _reply_at < 90:
			pulse(_reply.x, _reply.y, _reply.z, now)
		_reply_at = 0

	func _hit(info: Dictionary) -> void:
		var amount := float(info.get("amount", 0))
		if amount > 0:
			pulse(0.32, clampf(amount / 40.0, 0.16, 0.9), 0.13)

	func _wrecked(_victim, _killer, _kind: String) -> void:
		_reply_at = 0
		pulse(0.65, 1.0, 0.33)

	func assign(id: int) -> void:
		if device == id:
			return
		if device >= 0:
			stop()
			show_light(Color.BLACK)
		device = id
		_has_light = id >= 0 and Input.has_joy_light(id)
		if id < 0:
			return
		_fall = 0.0
		_boost = car.nitro_active
		if combat:
			_sequence = combat.shot_seq
			_shots = combat.shots_fired

	func show_light(color: Color) -> void:
		if not UserSettings.pad_light:
			color = Color.BLACK
		if _has_light and color != _shown:
			Input.set_joy_light(device, color)
			_shown = color

	func stop() -> void:
		_reply_at = 0
		if device >= 0 and _until > 0:
			Input.stop_joy_vibration(device)
		_until = 0

	func pulse(weak: float, strong: float, duration: float, now := Time.get_ticks_msec()) -> bool:
		if device < 0 or UserSettings.rumble <= 0:
			return false
		var strength := maxf(weak, strong)
		# A rapid fire tick should never drown out a collision or goal.
		if now < _until and strength < _strength:
			return false
		_strength = strength
		_until = now + roundi(duration * 1000)
		Input.start_joy_vibration(device, weak * UserSettings.rumble, strong * UserSettings.rumble, duration)
		return true

	func drive() -> void:
		if _reply_at:
			_reply_if_due(Time.get_ticks_msec())
		if car.nitro_active and not _boost:
			pulse(0.32, 0.39, 0.18)
		_boost = car.nitro_active
		if car.airborne:
			_fall = maxf(_fall, -car.linear_velocity.y)
		elif _fall > 0.0:
			if _fall > 4.0:
				pulse(0.17, minf(_fall / 22.0, 0.85), 0.13)
			_fall = 0.0
		if combat and combat.shot_seq != _sequence:
			# Firing an empty slot shouldn't generate recoil. Observe the shot
			# that actually left the car, not a held trigger or predicted input.
			if combat.shot_seq - _sequence > combat.shots_fired - _shots:
				pulse(0.64, 0.36, 0.13)
			else:
				pulse(0.19, 0.02, 0.04)
			_sequence = combat.shot_seq
			_shots = combat.shots_fired


func _init(match_game) -> void:
	name = "DriveFeedback"
	game = match_game


func _ready() -> void:
	if game.options.get("player_autopilot", false):
		set_physics_process(false)
		return
	if game is HeatballMode:
		for slot in game.seats:
			_channels.append(Channel.new(game.cars[slot]))
		game.ball.struck.connect(_touch)
	elif (game.mode_id() == "clash" or (game is OnlineMode and game.couch_session)):
		for seat in game.seats:
			_channels.append(Channel.new(seat.car))
	else:
		_channels.append(Channel.new(game.player_car))
	Input.joy_connection_changed.connect(_on_pad_change)
	set_physics_process(not Input.get_connected_joypads().is_empty())


func _on_pad_change(id: int, connected: bool) -> void:
	set_physics_process(connected or not Input.get_connected_joypads().is_empty())
	if connected:
		return
	var lost := -1
	for i in _channels.size():
		if _channels[i].device == id:
			_channels[i].assign(-1)
			lost = i
	# The pad may vanish before the first feedback tick, while unfocused,
	# or on the results screen just before a couch rematch.
	if SeatInput.missing_pad(game):
		lost = 1
	if lost < 0 or game is OnlineMode:
		return
	if lost == 0 and game.state not in [GameMode.COUNTDOWN, GameMode.PLAYING]:
		return
	var menu := game.main.get_node_or_null("MatchMenu") as MatchMenu
	if menu:
		if lost == 1:
			menu.open_pause("P2 disconnected. Reconnect a controller to continue.")
		else:
			menu.open_pause("Controller disconnected. Reconnect or use the keyboard.")


func _exit_tree() -> void:
	for channel in _channels:
		channel.assign(-1)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		for channel in _channels:
			channel.assign(-1)
	elif what == NOTIFICATION_PAUSED:
		for channel in _channels:
			channel.stop()


func _touch(car: CarController, speed: float) -> void:
	for channel in _channels:
		if channel.car == car:
			channel.pulse(0.23, clampf(speed / 45.0, 0.2, 0.88), 0.16)


func _color(i: int, channel: Channel) -> Color:
	if _celebrating:
		return Color.WHITE
	if channel.combat and channel.combat.health <= channel.combat.max_health * 0.25:
		return Color("ff0718")
	if game.mode_id() == "bounty" and game.bounty.marked(game.combatants) == channel.combat:
		return Color("ffcb1a")
	return FurnaceBay.COLORS[i] if _channels.size() == 2 else Color("ff5c18")


func _physics_process(_delta: float) -> void:
	if not _focused:
		return
	var was_celebrating := _celebrating
	_celebrating = game is HeatballMode and game.celebration > 0.0
	if game is OnlineMode and game.pitch:
		_celebrating = game.pitch.celebration > 0.0
	var gate: int = game.index if game.mode_id() == "rush" else 0
	for i in _channels.size():
		var channel := _channels[i]
		var controls := channel.car.input_source as LocalCarInput
		var pad := controls.prompt_device() if controls != null else -1
		channel.assign(pad)
		if pad < 0:
			continue
		if _celebrating and not was_celebrating:
			channel.pulse(0.65, 0.79, 0.3)
		if gate > _last_gate:
			channel.pulse(0.51, 0.14, 0.09)
		if game.state == GameMode.PLAYING and channel.car.input_enabled:
			channel.drive()
		channel.show_light(_color(i, channel))
	_last_gate = gate

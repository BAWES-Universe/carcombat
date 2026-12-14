extends CanvasLayer

## Optional, local practice at Safat. Score the actual car and a live rocket
## instead of accepting key presses. No player profile, ranking or custom physics.
const D := preload("res://scripts/ui/ui_theme.gd")
const SELECTOR := preload("res://scripts/input/weapon_selector.gd")
const LABELS := ["LEVEL FLIGHT", "FRONT FLIP", "DODGE THE ROCKET", "DRIFT TO BOOST", "FREEZE THE RIVAL"]
const PASSED := ["WHEELS DOWN", "FLIP LANDED", "CLEAN MISS", "AFTERBURN", "TARGET FROZEN"]
const START := Vector3(10, 0.8, 106)
const INBOUND := 3.2
var game: GameMode
var car: CarController
var rival: Combatant
var board: Control
var stage := 0
var _round := -1
var _elapsed := 0.0
var _complete := 0.0
var _fired := false
var _dodge := false
var _lift := false
var _charged := false
var _release_gas := false
var _reason := ""
var _retry := 0.0
var _missile: Projectile


static func options() -> Dictionary:
	return {"mode": "deathmatch", "map": "safat", "seed": 965, "bots": 1, "round_time": 3600,
		"kill_target": 99, "autostart": true, "hitstop": false, "countdown": 0.0,
		"drills": true, "career": false}


func _init(g: GameMode) -> void:
	name = "FlightSchool"
	game = g
	car = g.player_car
	rival = game.bots[0]


func _ready() -> void:
	layer = 6
	board = Control.new()
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.draw.connect(_draw_board)
	add_child(board)
	add_to_group("rocket_listener")
	game.player.hit_taken.connect(_on_hit)
	_reset()


func _reset() -> void:
	if is_instance_valid(_missile):
		_missile.queue_free()
	_missile = null
	_round = game.round_index
	_elapsed = 0.0
	_complete = 0.0
	_dodge = false
	_lift = false
	_charged = false
	_fired = false
	_retry = 0.0
	rival.car.get_node("Brain").enabled = false
	rival.read_player_input = false
	rival.want_mg = false
	rival.want_rocket = false
	# Keep the instructor off the flight line until the dodge / freeze lessons.
	var mark := Vector3(-30, 0.8, 80)
	if stage == 2:
		mark = START + Vector3.FORWARD * 46
	elif stage == 4:
		mark = START + Vector3.FORWARD * 24
	for c in [game.player, rival]:
		SpecialWeapons.of(c).clear()
		c.reset_for_round(Transform3D(Basis.IDENTITY, START) if c == game.player else Transform3D(Basis(Vector3.UP, PI), mark))
	# The previous lesson teaches holding the gas. Start the launch clock only
	# once the driver has let go, including after a failed dodge.
	_release_gas = stage == 2 and car.throttle > 0.0
	if _release_gas:
		car.input_enabled = false
	# No accidental fire before the ordnance drill.
	game.player.read_player_input = stage == 4
	if stage == 4:
		var rack := SpecialWeapons.of(game.player)
		rack.give("homing")
		rack.give("freeze")
	game.cam.snap_to_target()


func on_rocket_fired(shooter, rocket) -> void:
	if shooter == rival and stage == 2:
		_missile = rocket


func _on_hit(info: Dictionary) -> void:
	if stage == 2 and info.weapon == "ROCKET" and info.amount > 0:
		_retry_with("Jump on LAUNCH, then tap jump again with a side direction.")


func _retry_with(reason: String) -> void:
	_retry = 1.35
	_reason = reason


func _pass() -> void:
	_complete = 1.5
	AudioDirector.play_sfx("armed", car.global_position)


func _physics_process(dt: float) -> void:
	board.queue_redraw()
	if _round != game.round_index:
		stage = 0
		_reset()
	if stage == LABELS.size():
		return
	if _release_gas:
		# Do not consume pending jump taps by sampling another drive frame.
		var controls := car.active_input() as LocalCarInput
		if controls and not controls.pressed("drive_forward"):
			_release_gas = false
			car.input_enabled = true
		return
	if _retry > 0.0:
		_retry -= dt
		if _retry <= 0.0:
			_reset()
		return
	if _complete > 0.0:
		_complete -= dt
		if _complete <= 0.0:
			stage += 1
			_reset()
		return
	_elapsed += dt
	if not game.player.alive or not rival.alive or car.position.distance_to(START) > 90.0:
		_retry_with("Back to the runway")
		return
	match stage:
		0, 1:
			if car.airborne and car.jumped and car.throttle > 0.25:
				_lift = true
			if car.dodging:
				_dodge = true
			if car.grounded_wheels >= 3 and not car.jumped and not car.dodging:
				var correct_move := not _dodge if stage == 0 else (_dodge and car._dodge_fwd > 0)
				if _lift and correct_move:
					_pass()
				# A stick-only flip must not count toward a later jump.
				_lift = false
				_dodge = false
		2:
			if not _fired and _elapsed >= INBOUND:
				rival.car.heat = 70.0
				# A fresh lock makes the very first dodge forgiving. Standard rocket physics.
				rival.lock_time = 0.0
				_fired = rival.fire_rocket()
			if _fired and car.dodging and absf(car.linear_velocity.x) > 8:
				_dodge = true
			if _elapsed >= INBOUND + 1.6:
				if _dodge and (not is_instance_valid(_missile) or _missile.global_position.z > car.position.z + 4):
					_pass()
				else:
					_retry_with("Dodge sideways after launch")
		3:
			if car.drifting and car.heat >= 5.0:
				_charged = true
			if _charged and car.nitro_active:
				_pass()
			elif car.heat < 0.5:
				_charged = false
		4:
			if SpecialWeapons.of(rival).frozen > 0.0:
				_pass()
			elif SpecialWeapons.of(game.player).count("freeze") == 0:
				# Allow the last bolt to arrive before retrying.
				if SpecialWeapons.of(game.player).get_cooldown() <= 0.0:
					_retry_with("Face the rival before firing")


func _draw_board() -> void:
	var done := stage == LABELS.size()
	var controls := car.active_input() as LocalCarInput
	if not controls:
		return
	var pad := controls.prompt_device() >= 0
	var title: String = "RUNWAY CLEAR" if done else LABELS[stage]
	var accent := D.GOLD
	var keys: Array = []
	var verbs: Array = []
	var detail := ""
	var jump := controls.label("jump")
	var drive := controls.label("drive_forward")
	var turn := controls.label("steer_right")
	if turn == "—":
		turn = controls.label("steer_left")
	var pitch := controls.label("air_pitch_up" if UserSettings.invert_y else "air_pitch_down")
	var gas_key := UserSettings.display_key("drive_forward")
	var linked := not pad and gas_key > 0 and gas_key == UserSettings.display_key("air_pitch_down")
	match stage:
		0:
			keys = [drive, jump]
			verbs = ["HOLD", "HOLD FOR HEIGHT"]
			detail = "Stay on the gas to fly level. Release and press it again to pitch." if linked else "Hold the throttle with no steering or pitch until you land."
		1:
			keys = [drive, jump, drive if linked else pitch, jump]
			verbs = ["DRIVE", "JUMP", "KEEP HELD" if linked else "PITCH DOWN", "AGAIN"]
			detail = "Tap twice for speed. Release the direction for a double jump."
		2:
			keys = [jump, turn, jump]
			verbs = ["TAP", "HOLD SIDE", "TAP AGAIN"]
			var count := ceili(INBOUND - _elapsed)
			title = "DODGE   /   %d" % count if count > 0 else "LAUNCH"
			detail = "Wait for launch, then dodge left or right."
			accent = D.GOLD if count > 0 else D.HOT
			if _release_gas:
				title = "RELEASE GAS"
				detail = "Let go of the throttle to start the countdown."
				keys = [drive]
				verbs = ["RELEASE"]
		3:
			keys = [drive, turn, controls.label("powerslide"), controls.label("boost")]
			verbs = ["GAS", "TURN", "SLIDE", "BOOST"]
			detail = "Release slide and hold boost." if _charged else "Slide at speed to earn Heat. Spend it before it cools."
		4:
			var slot := SELECTOR.slot_for("freeze", car.get_node_or_null("Specials"))
			var direct := controls.label(slot) if slot != &"" else "—"
			if controls.loadout.selected == "freeze":
				keys = [controls.label("weapon_fire")]
				verbs = ["FIRE FREEZE"]
				title = "FREEZE SELECTED"
				detail = "Aim with the nose of the car. Tap fire for one shot."
				if controls.label("mg_fire") != "—":
					keys.push_front(controls.label("mg_fire"))
					verbs.push_front("HOLD MG")
					detail = "You can keep firing the machine gun as you launch Freeze."
				if controls.loadout.release_required:
					keys = [controls.label("weapon_fire")]
					verbs = ["RELEASE"]
					detail = "Release the selected weapon trigger. Tap again to shoot."
			else:
				# Teach the short way round the current rack, including a wrap.
				var belt := controls.loadout.available(car)
				var ahead := posmod(belt.find("freeze") - belt.find(controls.loadout.selected), belt.size())
				var step := controls.label("weapon_next")
				var previous := controls.label("weapon_prev")
				if step == "—" or (previous != "—" and ahead > belt.size() - ahead):
					step = previous
				if step != "—":
					keys.append(step)
					verbs.append("CYCLE TO FREEZE")
				if direct != "—":
					keys.append(direct)
					verbs.append("SELECT FREEZE")
				detail = "Pickups fill the first open slot. Choose the snowflake for Freeze."
		_:
			keys = [D.pad_label("START", controls.prompt_device()) if pad else "ESC"]
			verbs = ["RESTART OR LEAVE"]
			detail = "All five drills complete. Try another run or head to the arena."
	if keys.is_empty() or keys.has("—"):
		detail = "A control for this drill is unbound. Open Settings from the pause menu."
		keys = [D.pad_label("START", controls.prompt_device()) if pad else "ESC"]
		verbs = ["PAUSE"]
	if _complete > 0.0 or _retry > 0.0:
		title = PASSED[stage] if _complete > 0.0 else "TRY AGAIN"
		keys = []
		detail = "Drill complete" if _complete > 0.0 else _reason
	if done or _complete > 0.0:
		accent = D.ICE
	D.plate(board, Rect2(266, 18, 748, 118), Color("091422f3"), 17)
	D.slashes(board, Vector2(306, 39), 34, 2, accent)
	D.type(board, Vector2(333, 52), "SAFAT", 19, accent, true)
	D.type(board, Vector2(333, 75), "FLIGHT SCHOOL", 14, D.SOFT)
	var font := HudIcons.display_font()
	board.draw_string(font, Vector2(462, 67), title, HORIZONTAL_ALIGNMENT_CENTER, 398, 32, D.IVORY)
	for i in LABELS.size():
		var color := D.ICE if i < stage else (accent if i == stage else Color("374557"))
		D.plate(board, Rect2(874 + i * 22, 45, 18, 15), color, 4)
	board.draw_string(ThemeDB.fallback_font, Vector2(274, 94), detail, HORIZONTAL_ALIGNMENT_CENTER, 732, 17, D.IVORY)
	if not keys.is_empty():
		D.hint_row(board, Vector2(640, 117), keys, verbs, accent, 16)

extends RefCounted
class_name UserSettings

## Player settings (#25): graphics quality preset, per-bus volume, key rebinding,
## steer sensitivity / invert-Y. Persisted to user://settings.cfg — the same file
## NetSession uses for [online] host/database, so every save loads the existing
## file first and only touches our sections. Volume is dual-written in trunk's
## [audio] Bus=0..100 format too, so AudioDirector's boot read agrees with us. Defaults are exactly today's
## behaviour: a missing file changes nothing.
##
## Applied at boot and live through SettingsMenu.

const PATH := "user://settings.cfg"
const FPS_LIMITS := [0, 30, 40, 45, 60, 90, 120, 144, 165, 240]

## One preset system: the same [video] quality key and names PostFX / the #55 arena kits read.
const QUALITIES := ["performance", "balanced", "cinematic"]
const DEFAULT_QUALITY := "balanced"
const _OLD_QUALITY := {"low": "performance", "medium": "balanced", "high": "cinematic"}

## Bus name -> [cfg key, default dB at 100%]. Defaults mirror
## AudioDirector.ensure_buses(); 100% means "as shipped", not 0 dB flat.
const BUSES := {
	"Master": ["master", 0.0],
	"Music": ["music", -8.0],
	"SFX": ["sfx", 0.0],
	"Engine": ["engine", -3.0],
}

## One source for driving, match controls, hints and the binding editor.
## Each row stores title, keyboard/mouse, pad, tab. Preserve old physical key
## and SDL button numbers on disk. Negative mouse codes, axis directions above
## the SDL button range. Zero key / -1 pad represent explicitly empty slots.
const AXIS := 100  # + axis * 2 + direction (negative 0, positive 1)
const TABS := ["ARSENAL", "SLOTS", "DRIVE", "VIEW"]
const ACTIONS := {
	"mg_fire": ["Machine gun  ·  hold", -MOUSE_BUTTON_LEFT, JOY_BUTTON_LEFT_SHOULDER, 0],
	"weapon_fire": ["Fire selected", -MOUSE_BUTTON_RIGHT, JOY_BUTTON_RIGHT_SHOULDER, 0],
	"weapon_next": ["Next weapon", -MOUSE_BUTTON_WHEEL_DOWN, JOY_BUTTON_DPAD_RIGHT, 0],
	"weapon_prev": ["Previous weapon", -MOUSE_BUTTON_WHEEL_UP, JOY_BUTTON_DPAD_LEFT, 0],
	"weapon_last": ["Last weapon", KEY_Q, -1, 0],
	"field_map": ["Field map", KEY_M, JOY_BUTTON_BACK, 0],
	"upgrade_1": ["Upgrade armor", KEY_F, JOY_BUTTON_DPAD_UP, 0],
	"upgrade_2": ["Upgrade speed", KEY_G, JOY_BUTTON_DPAD_DOWN, 0],
	"upgrade_3": ["Upgrade damage", KEY_H, JOY_BUTTON_LEFT_STICK, 0],

	"slot_1": ["Heat rocket", KEY_1, -1, 1],
	"slot_2": ["Pickup slot 2", KEY_2, -1, 1],
	"slot_3": ["Pickup slot 3", KEY_3, -1, 1],
	"slot_4": ["Pickup slot 4", KEY_4, -1, 1],
	"slot_5": ["Pickup slot 5", KEY_5, -1, 1],
	"slot_6": ["Pickup slot 6", KEY_6, -1, 1],
	"slot_7": ["Select signature", KEY_R, -1, 1],

	"drive_forward": ["Drive forward", KEY_W, AXIS + 2 * JOY_AXIS_TRIGGER_RIGHT + 1, 2],
	"drive_back": ["Reverse / brake", KEY_S, AXIS + 2 * JOY_AXIS_TRIGGER_LEFT + 1, 2],
	"steer_left": ["Steer left", KEY_A, AXIS + 2 * JOY_AXIS_LEFT_X, 2],
	"steer_right": ["Steer right", KEY_D, AXIS + 2 * JOY_AXIS_LEFT_X + 1, 2],
	"jump": ["Jump / flip", KEY_SPACE, JOY_BUTTON_A, 2],
	"boost": ["Boost", KEY_SHIFT, JOY_BUTTON_B, 2],
	"powerslide": ["Powerslide / air roll", KEY_CTRL, JOY_BUTTON_X, 2],
	"air_pitch_down": ["Pitch nose down", 0, AXIS + 2 * JOY_AXIS_LEFT_Y, 2],
	"air_pitch_up": ["Pitch nose up", 0, AXIS + 2 * JOY_AXIS_LEFT_Y + 1, 2],
	"air_roll_left": ["Air roll left", KEY_Z, -1, 2],
	"air_roll_right": ["Air roll right", KEY_X, -1, 2],

	"cam_target": ["Track rival / ball", KEY_E, JOY_BUTTON_RIGHT_STICK, 3],
	"cam_rear": ["Rear view  ·  hold", KEY_C, JOY_BUTTON_Y, 3],
	"cam_center": ["Center view", KEY_V, -1, 3],
	"cam_look_left": ["Look left", 0, AXIS + 2 * JOY_AXIS_RIGHT_X, 3],
	"cam_look_right": ["Look right", 0, AXIS + 2 * JOY_AXIS_RIGHT_X + 1, 3],
	"cam_look_up": ["Look up", 0, AXIS + 2 * JOY_AXIS_RIGHT_Y, 3],
	"cam_look_down": ["Look down", 0, AXIS + 2 * JOY_AXIS_RIGHT_Y + 1, 3],
	"free_cursor": ["Free cursor  ·  hold", KEY_ALT, -1, 3],
}

## Air pitch follows throttle on keyboard until given a distinct binding.
const PITCH_LINK := {"air_pitch_down": "drive_forward", "air_pitch_up": "drive_back"}
const RESERVED_KEYS := [KEY_ESCAPE, KEY_F1, KEY_F2, KEY_F3, KEY_BRACKETLEFT, KEY_BRACKETRIGHT]
const RESERVED_PAD := [JOY_BUTTON_START, JOY_BUTTON_GUIDE]
const MOUSE_NAMES := {
	MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB",
	MOUSE_BUTTON_WHEEL_UP: "WHEEL UP", MOUSE_BUTTON_WHEEL_DOWN: "WHEEL DN",
	MOUSE_BUTTON_WHEEL_LEFT: "WHEEL L", MOUSE_BUTTON_WHEEL_RIGHT: "WHEEL R",
	MOUSE_BUTTON_XBUTTON1: "M4", MOUSE_BUTTON_XBUTTON2: "M5",
}

const FOLIAGE := ["auto", "low", "medium", "high"]
const TERRAIN := ["auto", "light", "full"]
static var foliage := "auto"
static var terrain := "auto"
static var deck := OS.get_environment("SteamDeck") == "1"
static var quality := DEFAULT_QUALITY
static var volumes := {"master": 1.0, "music": 1.0, "sfx": 1.0, "engine": 1.0}
static var driver_voices := true
static var driver_captions := true
static var key_overrides := {}          ## action -> physical key or mouse code
static var pad_overrides := {}          ## action -> button or directed pad axis
## Empty follows P1. A first P2 edit takes a complete snapshot, including
## unbound actions, so a later P1 swap cannot silently change P2's layout.
static var p2_layout := {}
static var sensitivity := 1.0           ## steer strength multiplier (LocalCarInput)
static var invert_y := false            ## flips air pitch (LocalCarInput)
static var mouse_sensitivity := 1.0     ## camera only, independent of steering
static var mouse_invert_y := false
static var stick_sensitivity := 1.0
static var stick_invert_y := false
static var controls_revision := 0
const PROMPT_STYLES := ["auto", "playstation", "xbox"]
static var prompt_style := "auto"
static var p2_prompt_style := "auto"
static var rumble := 1.0
static var pad_light := true
static var reduced_motion := false
static var show_fps := false            ## FPS overlay (#28), F3 / settings switch
static var fullscreen := OS.has_feature("windows") and not OS.is_debug_build()
static var frame_limit := 0
static var vsync := true
static var save_error := OK
static var _launch_cap := -1
static var _launch_sync := DisplayServer.VSYNC_ENABLED
static var _loaded := false


## The arena is built before the menu loads. Resolve the same preset in both
## places, including first boot on Deck and profiles from the old settings UI.
static func video_quality(cfg: ConfigFile) -> String:
	var fallback := "performance" if deck else DEFAULT_QUALITY
	var q := str(cfg.get_value("video", "quality", ""))
	if q == "" and cfg.has_section_key("graphics", "quality"):
		q = str(_OLD_QUALITY.get(str(cfg.get_value("graphics", "quality")), fallback))
	return q if q in QUALITIES else fallback


static func load_settings() -> void:
	var cfg := ConfigFile.new()
	var status := cfg.load(PATH)
	quality = video_quality(cfg)
	if status == OK:
		var f := str(cfg.get_value("video", "foliage", "auto"))
		var t := str(cfg.get_value("video", "terrain", "auto"))
		foliage = f if f in FOLIAGE else "auto"
		terrain = t if t in TERRAIN else "auto"
		for bus in BUSES:
			var key: String = BUSES[bus][0]
			if cfg.has_section_key("audio", key):
				volumes[key] = clampf(float(cfg.get_value("audio", key, 1.0)), 0.0, 1.0)
			elif cfg.has_section_key("audio", bus):
				# Trunk's old volume panel / AudioDirector format: [audio] Bus=0..100
				# absolute linear. Convert to fraction of the shipped level.
				var abs_pct := clampf(float(cfg.get_value("audio", bus)), 0.0, 100.0) / 100.0
				volumes[key] = clampf(abs_pct / db_to_linear(float(BUSES[bus][1])), 0.0, 1.0)
		driver_voices = bool(cfg.get_value("audio", "driver_voices", true))
		driver_captions = bool(cfg.get_value("audio", "driver_captions", true))
		_load_bindings(cfg)
		sensitivity = clampf(float(cfg.get_value("input", "sensitivity", 1.0)), 0.5, 2.0)
		invert_y = bool(cfg.get_value("input", "invert_y", false))
		mouse_sensitivity = clampf(float(cfg.get_value("input", "mouse_sensitivity", 1.0)), 0.2, 3.0)
		mouse_invert_y = bool(cfg.get_value("input", "mouse_invert_y", false))
		stick_sensitivity = clampf(float(cfg.get_value("input", "stick_sensitivity", 1.0)), 0.2, 3.0)
		stick_invert_y = bool(cfg.get_value("input", "stick_invert_y", false))
		var style := str(cfg.get_value("input", "prompt_style", "auto"))
		prompt_style = style if style in PROMPT_STYLES else "auto"
		var p2_style := str(cfg.get_value("input", "p2_prompt_style", "auto"))
		p2_prompt_style = p2_style if p2_style in PROMPT_STYLES else "auto"
		pad_light = bool(cfg.get_value("input", "pad_light", true))
		rumble = clampf(float(cfg.get_value("input", "rumble", 1.0)), 0.0, 1.0)
		fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
		reduced_motion = bool(cfg.get_value("video", "reduced_motion", false))
		var cap = cfg.get_value("video", "frame_limit", 0)
		frame_limit = cap if cap is int and cap in FPS_LIMITS else 0
		var sync = cfg.get_value("video", "vsync", true)
		vsync = sync if sync is bool else true
		show_fps = bool(cfg.get_value("graphics", "show_fps", false))
	_loaded = true


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	# Never replace a damaged or unreadable file containing other sections.
	save_error = cfg.load(PATH)
	if save_error != OK and save_error != ERR_FILE_NOT_FOUND:
		return
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "foliage", foliage)
	cfg.set_value("video", "terrain", terrain)
	cfg.set_value("audio", "driver_voices", driver_voices)
	cfg.set_value("audio", "driver_captions", driver_captions)
	if cfg.has_section_key("graphics", "quality"):
		cfg.erase_section_key("graphics", "quality")
	for bus in BUSES:
		var key: String = BUSES[bus][0]
		cfg.set_value("audio", key, volumes[key])
		# Keep trunk's [audio] Bus=0..100 keys (read by AudioDirector on boot)
		# in sync with the same resulting level, so boot order doesn't matter.
		var pct: float = volumes[key]
		var abs_pct := 0.0 if pct <= 0.001 else 100.0 * db_to_linear(float(BUSES[bus][1]) + linear_to_db(pct))
		cfg.set_value("audio", bus, clampf(abs_pct, 0.0, 100.0))
	for action in ACTIONS:
		if key_overrides.has(action):
			cfg.set_value("controls", action, int(key_overrides[action]))
		elif cfg.has_section_key("controls", action):
			cfg.erase_section_key("controls", action)
		if pad_overrides.has(action):
			cfg.set_value("controls_pad", action, int(pad_overrides[action]))
		elif cfg.has_section_key("controls_pad", action):
			cfg.erase_section_key("controls_pad", action)
	if cfg.has_section("controls_pad_2"):
		cfg.erase_section("controls_pad_2")
	for action in p2_layout:
		cfg.set_value("controls_pad_2", action, p2_layout[action])
	cfg.set_value("input", "bindings", 2)
	cfg.set_value("input", "stick_sensitivity", stick_sensitivity)
	cfg.set_value("input", "stick_invert_y", stick_invert_y)
	cfg.set_value("input", "sensitivity", sensitivity)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("input", "mouse_invert_y", mouse_invert_y)
	cfg.set_value("input", "prompt_style", prompt_style)
	cfg.set_value("input", "p2_prompt_style", p2_prompt_style)
	cfg.set_value("input", "rumble", rumble)
	cfg.set_value("input", "pad_light", pad_light)
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "reduced_motion", reduced_motion)
	cfg.set_value("video", "frame_limit", frame_limit)
	cfg.set_value("video", "vsync", vsync)
	# Stage the complete file beside the original so an interrupted write
	# leaves the last successfully saved preferences intact.
	save_error = cfg.save(PATH + ".tmp")
	if save_error == OK:
		save_error = DirAccess.rename_absolute(ProjectSettings.globalize_path(PATH + ".tmp"),
			ProjectSettings.globalize_path(PATH))


static func reset_defaults() -> void:
	quality = video_quality(ConfigFile.new())
	foliage = "auto"
	terrain = "auto"
	volumes = {"master": 1.0, "music": 1.0, "sfx": 1.0, "engine": 1.0}
	driver_voices = true
	driver_captions = true
	key_overrides.clear()
	pad_overrides.clear()
	p2_layout.clear()
	sensitivity = 1.0
	invert_y = false
	mouse_sensitivity = 1.0
	mouse_invert_y = false
	stick_invert_y = false
	stick_sensitivity = 1.0
	reduced_motion = false
	show_fps = false
	frame_limit = 0
	vsync = true
	fullscreen = OS.has_feature("windows") and not OS.is_debug_build()
	prompt_style = "auto"
	p2_prompt_style = "auto"
	rumble = 1.0
	pad_light = true
	save_settings()


## Boot entry point (main.gd): load once, then apply audio + controls + graphics.
## `root` is the main scene node, searched for the environment / sun.
static func apply_all(root: Node) -> void:
	if not _loaded:
		load_settings()
	apply_audio()
	apply_controls()
	apply_graphics(root)
	apply_window()


static func apply_window() -> void:
	if DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
		return
	apply_pacing()
	var current := DisplayServer.window_get_mode()
	var full := fullscreen and "--safe-display" not in OS.get_cmdline_user_args()
	if full != (current in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)


## Preserve engine launch caps and disabled V-sync. Godot consumes these flags
## before game scripts can read the command line. The physics rate stays fixed.
static func apply_pacing() -> void:
	if DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
		return
	if _launch_cap < 0:
		_launch_cap = Engine.max_fps
		_launch_sync = DisplayServer.window_get_vsync_mode()
	var cap := 60 if "--safe-display" in OS.get_cmdline_user_args() else frame_limit
	Engine.max_fps = _launch_cap if _launch_cap > 0 else cap
	var sync := _launch_sync if vsync else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != sync:
		DisplayServer.window_set_vsync_mode(sync)


static func apply_audio() -> void:
	AudioDirector.ensure_buses()
	for bus in BUSES:
		var idx := AudioServer.get_bus_index(bus)
		if idx < 0:
			continue
		var pct: float = volumes[BUSES[bus][0]]
		if pct <= 0.001:
			AudioServer.set_bus_mute(idx, true)
		else:
			AudioServer.set_bus_mute(idx, false)
			AudioServer.set_bus_volume_db(idx, float(BUSES[bus][1]) + linear_to_db(pct))


## Replay the legacy overrides as swaps so, for example, a saved F for jump
## moves the new armor purchase to Space. Preserve dedicated MG overrides.
## The selected trigger inherits rocket, or special when rocket was untouched.
## Current files store the complete swap, including any unbound side.
static func _load_bindings(cfg: ConfigFile) -> void:
	key_overrides.clear()
	pad_overrides.clear()
	p2_layout.clear()
	var legacy := int(cfg.get_value("input", "bindings", 1)) < 2
	for pad in [false, true]:
		var section := "controls_pad" if pad else "controls"
		var overrides := pad_overrides if pad else key_overrides
		for action in ACTIONS:
			var name: String = action
			if legacy and action == "weapon_fire":
				name = "rocket_fire" if cfg.has_section_key(section, "rocket_fire") else "special_fire"
			elif legacy and action in ["weapon_next", "weapon_prev"]:
				name = action.replace("weapon_", "special_")
			if not cfg.has_section_key(section, name):
				continue
			var code := int(cfg.get_value(section, name))
			if pad:
				if not _valid_pad(code):
					continue
			elif code in RESERVED_KEYS or (code < 0 and not MOUSE_NAMES.has(-code)) or not allows_key(action, code):
				continue
			if legacy:
				# Never migrate a wheel pulse onto a hold action.
				var other := conflict(action, pad, code)
				if pad or other == "" or allows_key(other, display_key(action)):
					rebind(action, pad, code)
			else:
				overrides[action] = code
	# Older layouts could use R for another action while keeping the old
	# default 7. Preserve both keys. Explicit swaps and clears win as usual.
	if not key_overrides.has("slot_7") and conflict("slot_7", false, KEY_R) != "":
		key_overrides["slot_7"] = KEY_7
	if cfg.has_section("controls_pad_2"):
		for action in ACTIONS:
			var code := int(cfg.get_value("controls_pad_2", action, pad_code(action)))
			p2_layout[action] = code if _valid_pad(code) else pad_code(action)


static func _valid_pad(code: int) -> bool:
	return code not in RESERVED_PAD and (code >= -1 and code < JOY_BUTTON_MAX \
		or code >= AXIS and code < AXIS + AXIS_NAMES.size())


static func action_for(action: String, seat: int) -> String:
	return "p2_" + action if seat == 1 and not p2_layout.is_empty() else action


static func ensure_actions() -> void:
	if not InputMap.has_action("weapon_fire"):
		if not _loaded:
			load_settings()
		apply_controls()


static func apply_controls() -> void:
	ensure_ui_pad_actions()
	for action in ACTIONS:
		_apply_pad(action, pad_code(action))
		var alias := "p2_" + str(action)
		if not p2_layout.is_empty():
			_apply_pad(alias, pad_code(action, 1))
		elif InputMap.has_action(alias):
			InputMap.erase_action(alias)
		var code := display_key(action)
		if code > 0:
			var key := InputEventKey.new()
			key.physical_keycode = code
			InputMap.action_add_event(action, key)
		elif code < 0:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = -code
			InputMap.action_add_event(action, mouse)
	controls_revision += 1


static func _apply_pad(action: String, pad: int) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action, 0.2)
	if pad >= AXIS:
		var motion := InputEventJoypadMotion.new()
		motion.device = -1
		motion.axis = (pad - AXIS) >> 1
		motion.axis_value = 1.0 if pad % 2 else -1.0
		InputMap.action_add_event(action, motion)
	elif pad >= 0:
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = pad
		InputMap.action_add_event(action, button)


static func display_key(action: String) -> int:
	if not ACTIONS.has(action):
		return 0
	if PITCH_LINK.has(action) and not key_overrides.has(action):
		return display_key(PITCH_LINK[action])
	return key_overrides.get(action, ACTIONS[action][1])


static func pad_code(action: String, seat := 0) -> int:
	if seat == 1 and p2_layout.has(action):
		return p2_layout[action]
	return pad_overrides.get(action, ACTIONS[action][2]) if ACTIONS.has(action) else -1


## A wheel notch is a pulse. Never put a held action on the wheel, even
## indirectly by swapping the wheel off a different action.
static func allows_key(action: String, code: int) -> bool:
	if -code < MOUSE_BUTTON_WHEEL_UP or -code > MOUSE_BUTTON_WHEEL_RIGHT:
		return true
	return action != "mg_fire" and (ACTIONS[action][3] in [0, 1] or action in ["jump", "cam_center", "cam_target"])


static func conflict(action: String, pad: bool, code: int, seat := 0) -> String:
	if code == (-1 if pad else 0):
		return ""
	for other in ACTIONS:
		if other == action:
			continue
		if pad:
			if pad_code(other, seat) == code:
				return other
		elif display_key(other) == code:
			# Let the player restore linked W/S without displacing throttle.
			if PITCH_LINK.get(action, "") == other or PITCH_LINK.get(other, "") == action:
				continue
			return other
	return ""


static func _assign(action: String, pad: bool, code: int, seat: int) -> void:
	if seat == 1:
		p2_layout[action] = code
		return
	var overrides := pad_overrides if pad else key_overrides
	var default_code: int = ACTIONS[action][2 if pad else 1]
	if not pad and PITCH_LINK.has(action):
		default_code = display_key(PITCH_LINK[action])
	if code == default_code:
		overrides.erase(action)
	else:
		overrides[action] = code


## Called by the editor after confirming any loss of a binding. Save/apply
## once at the end of the swap so inputs and seat caches change together.
static func rebind(action: String, pad: bool, code: int, seat := 0) -> void:
	if seat == 1:
		if not pad:
			return
		if p2_layout.is_empty():
			for entry in ACTIONS:
				p2_layout[entry] = pad_code(entry)
	var other := conflict(action, pad, code, seat)
	if not other.is_empty():
		var old := pad_code(action, seat) if pad else display_key(action)
		if not pad and PITCH_LINK.has(action) and not key_overrides.has(action):
			old = 0  # the shared key stays with throttle
		_assign(other, pad, old, seat)
	_assign(action, pad, code, seat)
	if not pad:
		# Re-link in both directions, including when drive moved onto pitch.
		for pitch in PITCH_LINK:
			if display_key(pitch) != 0 and display_key(pitch) == display_key(PITCH_LINK[pitch]):
				key_overrides.erase(pitch)


static func set_pad_override(action: String, button: int, seat := 0) -> void:
	rebind(action, true, button, seat)
	apply_controls()


## Godot's built-in ui_up/down/left/right carry D-pad + stick, but ui_accept
## and ui_cancel ship keyboard-only (Enter/Space, Escape) — so a pad could
## move menu focus yet never confirm or go back (#27). Add A / B once;
## every menu (front end, car select, settings, pause, results) inherits it.
## Wildcard device -1 also accepts replacement controllers after a reconnect.
static func ensure_ui_pad_actions() -> void:
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var action: String = pair[0]
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var present := false
		for ev in InputMap.action_get_events(action):
			if ev is InputEventJoypadButton and ev.button_index == pair[1]:
				present = true
		if not present:
			var jb := InputEventJoypadButton.new()
			jb.device = -1
			jb.button_index = pair[1]
			InputMap.action_add_event(action, jb)


const PAD_BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "BACK", JOY_BUTTON_START: "START",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-UP", JOY_BUTTON_DPAD_DOWN: "D-DOWN",
	JOY_BUTTON_DPAD_LEFT: "D-LEFT", JOY_BUTTON_DPAD_RIGHT: "D-RIGHT",
}
const AXIS_NAMES := ["LS LEFT", "LS RIGHT", "LS UP", "LS DOWN", "RS LEFT", "RS RIGHT",
	"RS UP", "RS DOWN", "LT", "LT", "RT", "RT"]


static func pad_label(action: String, seat := 0) -> String:
	var code := pad_code(action, seat)
	if code >= AXIS and code - AXIS < AXIS_NAMES.size():
		return AXIS_NAMES[code - AXIS]
	return PAD_BUTTON_NAMES.get(code, "PAD %d" % code) if code >= 0 else "—"


static func keyboard_label(action: String) -> String:
	return key_label(display_key(action))


static func key_label(code: int) -> String:
	if code <= 0:
		return MOUSE_NAMES.get(-code, "—")
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(code)
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(code))


## Graphics preset, applied live: PostFX owns what each preset means (MSAA, render scale, glow,
## SSAO / SSIL / SSR / fog / DOF on Forward+). Arena detail density and sun shadow range are read
## by the map kits when a map loads, so those follow on the next match. Save before calling:
## PostFX.quality() reads the file (and honours a --quality= override).
static func apply_graphics(root: Node) -> void:
	if root == null:
		return
	var we := _find(root, "WorldEnvironment") as WorldEnvironment
	var cam := _find(root, "ChaseCam") as Camera3D
	if we != null and we.environment != null:
		PostFX.apply(we.environment, cam)


static func _find(root: Node, node_name: String) -> Node:
	if root.name == node_name:
		return root
	for child in root.get_children():
		var hit := _find(child, node_name)
		if hit != null:
			return hit
	return null


## The shadow-casting directional light (MapRegistry names it "Sun"; the fill
## light "Fill" never casts).
static func _find_sun(root: Node) -> DirectionalLight3D:
	return _find(root, "Sun") as DirectionalLight3D

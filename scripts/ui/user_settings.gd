extends RefCounted
class_name UserSettings

## Player settings (#25): graphics quality preset, per-bus volume, key rebinding,
## steer sensitivity / invert-Y. Persisted to user://settings.cfg — the same file
## NetSession uses for [online] host/database, so every save loads the existing
## file first and only touches our sections. Volume is dual-written in trunk's
## [audio] Bus=0..100 format too, so AudioDirector's boot read agrees with us. Defaults are exactly today's
## behaviour: a missing file changes nothing.
##
## Applied on boot from main.gd (UserSettings.apply_all) and live from the
## settings menu. Key overrides replace only the keyboard events of an action;
## pad overrides (#27) replace only its joypad-button events (analog axes and
## mouse events from CarController.ensure_actions() /
## SpecialWeapons.ensure_actions() are left alone).

const PATH := "user://settings.cfg"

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

## Rebindable actions: action -> [menu label, default physical keycodes].
## Defaults mirror CarController.ensure_actions() / SpecialWeapons.ensure_actions();
## mg_fire / rocket_fire are new named actions (#25) replacing the hardcoded
## J/LMB and K/RMB reads in LocalCarInput (same defaults).
const ACTIONS := {
	"drive_forward": ["Drive forward", [KEY_W, KEY_UP]],
	"drive_back": ["Drive back / brake", [KEY_S, KEY_DOWN]],
	"steer_left": ["Steer left", [KEY_A, KEY_LEFT]],
	"steer_right": ["Steer right", [KEY_D, KEY_RIGHT]],
	"jump": ["Jump / flip", [KEY_SPACE]],
	"boost": ["Boost", [KEY_SHIFT]],
	"powerslide": ["Powerslide / air roll", [KEY_CTRL]],
	"mg_fire": ["Machine gun", [KEY_J]],
	"rocket_fire": ["Rocket", [KEY_K]],
	"special_fire": ["Special weapon", [KEY_E, KEY_L]],
	"special_next": ["Next special", [KEY_Q, KEY_TAB]],
	"special_prev": ["Previous special", []],
	"field_map": ["Wafra map", [KEY_M]],
}

## Air pitch shares the drive keys by default; keep it in sync when they move.
const _PITCH_SYNC := {"drive_forward": "air_pitch_down", "drive_back": "air_pitch_up"}

static var quality := DEFAULT_QUALITY
static var volumes := {"master": 1.0, "music": 1.0, "sfx": 1.0, "engine": 1.0}
static var key_overrides := {}          ## action -> physical keycode (int)
static var pad_overrides := {}          ## action -> joypad button index (int), #27
static var sensitivity := 1.0           ## steer strength multiplier (LocalCarInput)
static var invert_y := false            ## flips air pitch (LocalCarInput)
static var mouse_sensitivity := 1.0     ## camera only, independent of steering
static var mouse_invert_y := false
const PROMPT_STYLES := ["auto", "playstation", "xbox"]
static var prompt_style := "auto"
static var rumble := 1.0
static var pad_light := true
static var reduced_motion := false
static var show_fps := false            ## FPS overlay (#28), F3 / settings switch
static var fullscreen := OS.has_feature("windows") and not OS.is_debug_build()
static var _loaded := false


static func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		var q := str(cfg.get_value("video", "quality", ""))
		if q == "" and cfg.has_section_key("graphics", "quality"):
			q = str(_OLD_QUALITY.get(str(cfg.get_value("graphics", "quality")), DEFAULT_QUALITY))
		quality = q if q in QUALITIES else DEFAULT_QUALITY
		for bus in BUSES:
			var key: String = BUSES[bus][0]
			if cfg.has_section_key("audio", key):
				volumes[key] = clampf(float(cfg.get_value("audio", key, 1.0)), 0.0, 1.0)
			elif cfg.has_section_key("audio", bus):
				# Trunk's old volume panel / AudioDirector format: [audio] Bus=0..100
				# absolute linear. Convert to fraction of the shipped level.
				var abs_pct := clampf(float(cfg.get_value("audio", bus)), 0.0, 100.0) / 100.0
				volumes[key] = clampf(abs_pct / db_to_linear(float(BUSES[bus][1])), 0.0, 1.0)
		key_overrides.clear()
		for action in ACTIONS:
			var code := int(cfg.get_value("controls", action, 0))
			if code > 0:
				key_overrides[action] = code
		pad_overrides.clear()
		for action in ACTIONS:
			var btn := int(cfg.get_value("controls_pad", action, -1))
			if btn >= 0:
				pad_overrides[action] = btn
		sensitivity = clampf(float(cfg.get_value("input", "sensitivity", 1.0)), 0.5, 2.0)
		invert_y = bool(cfg.get_value("input", "invert_y", false))
		mouse_sensitivity = clampf(float(cfg.get_value("input", "mouse_sensitivity", 1.0)), 0.2, 3.0)
		mouse_invert_y = bool(cfg.get_value("input", "mouse_invert_y", false))
		var style := str(cfg.get_value("input", "prompt_style", "auto"))
		prompt_style = style if style in PROMPT_STYLES else "auto"
		pad_light = bool(cfg.get_value("input", "pad_light", true))
		rumble = clampf(float(cfg.get_value("input", "rumble", 1.0)), 0.0, 1.0)
		fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
		reduced_motion = bool(cfg.get_value("video", "reduced_motion", false))
		show_fps = bool(cfg.get_value("graphics", "show_fps", false))
	_loaded = true


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(PATH)   # keep [online] and anything else already in the file
	cfg.set_value("video", "quality", quality)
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
	cfg.set_value("input", "sensitivity", sensitivity)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("input", "mouse_invert_y", mouse_invert_y)
	cfg.set_value("input", "prompt_style", prompt_style)
	cfg.set_value("input", "rumble", rumble)
	cfg.set_value("input", "pad_light", pad_light)
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "reduced_motion", reduced_motion)
	cfg.save(PATH)


static func reset_defaults() -> void:
	quality = DEFAULT_QUALITY
	volumes = {"master": 1.0, "music": 1.0, "sfx": 1.0, "engine": 1.0}
	key_overrides.clear()
	pad_overrides.clear()
	sensitivity = 1.0
	invert_y = false
	mouse_sensitivity = 1.0
	mouse_invert_y = false
	reduced_motion = false
	show_fps = false
	fullscreen = OS.has_feature("windows") and not OS.is_debug_build()
	prompt_style = "auto"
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
	var current := DisplayServer.window_get_mode()
	if fullscreen != (current in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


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


## mg_fire / rocket_fire did not exist as actions before #25 (hardcoded J/K +
## mouse in LocalCarInput). Register them with the same defaults, plus the
## gamepad buttons they never had (#27): MG on LB (hold it while RT drives —
## opposite hands), rocket on Y (tap; A/B/X are jump/boost/powerslide and RB
## is the special). If the settings menu or project.godot defines them first,
## that wins.
static func ensure_weapon_actions() -> void:
	var defs := {
		"mg_fire": [KEY_J, MOUSE_BUTTON_LEFT, JOY_BUTTON_LEFT_SHOULDER],
		"rocket_fire": [KEY_K, MOUSE_BUTTON_RIGHT, JOY_BUTTON_Y],
	}
	for action in defs:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = defs[action][0]
		InputMap.action_add_event(action, ev)
		var mb := InputEventMouseButton.new()
		mb.button_index = defs[action][1]
		InputMap.action_add_event(action, mb)
		var jb := InputEventJoypadButton.new()
		jb.device = -1
		jb.button_index = defs[action][2]
		InputMap.action_add_event(action, jb)


static func apply_controls() -> void:
	ensure_ui_pad_actions()
	CarController.ensure_actions()
	SpecialWeapons.ensure_actions()
	ensure_weapon_actions()
	for action in ACTIONS:
		if key_overrides.has(action):
			_set_action_keys(action, [int(key_overrides[action])])
		else:
			_set_action_keys(action, ACTIONS[action][1])
		if pad_overrides.has(action):
			_set_action_pad(action, int(pad_overrides[action]))
		elif PAD_DEFAULTS.has(action):
			_set_action_pad(action, int(PAD_DEFAULTS[action]))
		else:
			_set_action_pad(action, -1)   # axis-only action: drop stray buttons
	# Air pitch follows the drive keys (its defaults are W/S, same as driving).
	for drive_action in _PITCH_SYNC:
		var keys: Array = [int(key_overrides[drive_action])] if key_overrides.has(drive_action) \
			else ACTIONS[drive_action][1]
		_set_action_keys(_PITCH_SYNC[drive_action], keys)


## Replace only the keyboard events of an action; joypad/mouse events stay.
static func _set_action_keys(action: String, keycodes: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			InputMap.action_erase_event(action, ev)
	for code in keycodes:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		InputMap.action_add_event(action, ev)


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


## Shipped pad buttons for the rebindable actions, mirroring
## CarController.ensure_actions() / SpecialWeapons.ensure_actions() /
## ensure_weapon_actions(). apply_controls restores these when no override
## is set, so Reset Defaults really resets the pad too. Actions absent here
## are analog (stick/triggers) with no shipped button.
const PAD_DEFAULTS := {
	"jump": JOY_BUTTON_A, "boost": JOY_BUTTON_B, "powerslide": JOY_BUTTON_X,
	"mg_fire": JOY_BUTTON_LEFT_SHOULDER, "rocket_fire": JOY_BUTTON_Y,
	"special_fire": JOY_BUTTON_RIGHT_SHOULDER,
	"special_next": JOY_BUTTON_DPAD_RIGHT, "special_prev": JOY_BUTTON_DPAD_LEFT,
	"field_map": JOY_BUTTON_BACK,
}


## Replace only the joypad-button events of an action; analog axes (stick
## steer, triggers) and mouse events stay, so rebinding a button onto an
## axis action adds a digital alternative instead of killing the stick.
static func _set_action_pad(action: String, button: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton:
			InputMap.action_erase_event(action, ev)
	if button < 0:
		return
	var jb := InputEventJoypadButton.new()
	jb.device = -1
	jb.button_index = button
	InputMap.action_add_event(action, jb)


## Bind a pad button to an action (#27). A button already overridden onto
## another action is stolen from it, so one press never fires two actions
## through overrides. (A shipped default on the same button still applies —
## reset defaults or rebind that action too.)
static func set_pad_override(action: String, button: int) -> void:
	for other in pad_overrides.keys():
		if other != action and int(pad_overrides[other]) == button:
			pad_overrides.erase(other)
	pad_overrides[action] = button


const PAD_BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "BACK", JOY_BUTTON_START: "START",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-UP", JOY_BUTTON_DPAD_DOWN: "D-DOWN",
	JOY_BUTTON_DPAD_LEFT: "D-LEFT", JOY_BUTTON_DPAD_RIGHT: "D-RIGHT",
}
const PAD_AXIS_NAMES := {
	JOY_AXIS_LEFT_X: "L-STICK", JOY_AXIS_LEFT_Y: "L-STICK",
	JOY_AXIS_RIGHT_X: "R-STICK", JOY_AXIS_RIGHT_Y: "R-STICK",
	JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT",
}


## The pad binding shown in the menu for an action, read from the live
## InputMap so it always matches what the pad actually does: button first,
## else the analog axis, else "—".
static func pad_label(action: String) -> String:
	if not InputMap.has_action(action):
		return "—"
	var axis := ""
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton:
			return PAD_BUTTON_NAMES.get(ev.button_index, "PAD %d" % ev.button_index)
		if ev is InputEventJoypadMotion and axis == "":
			axis = PAD_AXIS_NAMES.get(ev.axis, "AXIS %d" % ev.axis)
	return axis if axis != "" else "—"


## The key shown in the menu for an action: the override, else the first default.
static func display_key(action: String) -> int:
	if key_overrides.has(action):
		return int(key_overrides[action])
	var defaults: Array = ACTIONS[action][1]
	return int(defaults[0]) if not defaults.is_empty() else 0


static func key_label(code: int) -> String:
	if code <= 0:
		return "—"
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

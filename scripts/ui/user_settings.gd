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
## gamepad and mouse events from CarController.ensure_actions() /
## SpecialWeapons.ensure_actions() are left alone.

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
}

## Air pitch shares the drive keys by default; keep it in sync when they move.
const _PITCH_SYNC := {"drive_forward": "air_pitch_down", "drive_back": "air_pitch_up"}

static var quality := DEFAULT_QUALITY
static var volumes := {"master": 1.0, "music": 1.0, "sfx": 1.0, "engine": 1.0}
static var key_overrides := {}          ## action -> physical keycode (int)
static var sensitivity := 1.0           ## steer strength multiplier (LocalCarInput)
static var invert_y := false            ## flips air pitch (LocalCarInput)
static var show_fps := false            ## FPS overlay (#28), F3 / settings switch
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
		sensitivity = clampf(float(cfg.get_value("input", "sensitivity", 1.0)), 0.5, 2.0)
		invert_y = bool(cfg.get_value("input", "invert_y", false))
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
	cfg.set_value("input", "sensitivity", sensitivity)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.save(PATH)


static func reset_defaults() -> void:
	quality = DEFAULT_QUALITY
	volumes = {"master": 1.0, "music": 1.0, "sfx": 1.0, "engine": 1.0}
	key_overrides.clear()
	sensitivity = 1.0
	invert_y = false
	show_fps = false
	save_settings()


## Boot entry point (main.gd): load once, then apply audio + controls + graphics.
## `root` is the main scene node, searched for the environment / sun.
static func apply_all(root: Node) -> void:
	if not _loaded:
		load_settings()
	apply_audio()
	apply_controls()
	apply_graphics(root)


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
## mouse in LocalCarInput). Register them with the same defaults; if the
## settings menu or project.godot ever defines them first, that wins.
static func ensure_weapon_actions() -> void:
	var defs := {"mg_fire": [KEY_J, MOUSE_BUTTON_LEFT], "rocket_fire": [KEY_K, MOUSE_BUTTON_RIGHT]}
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


static func apply_controls() -> void:
	CarController.ensure_actions()
	SpecialWeapons.ensure_actions()
	ensure_weapon_actions()
	for action in ACTIONS:
		if key_overrides.has(action):
			_set_action_keys(action, [int(key_overrides[action])])
		else:
			_set_action_keys(action, ACTIONS[action][1])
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


## The key shown in the menu for an action: the override, else the first default.
static func display_key(action: String) -> int:
	if key_overrides.has(action):
		return int(key_overrides[action])
	var defaults: Array = ACTIONS[action][1]
	return int(defaults[0]) if not defaults.is_empty() else 0


static func key_label(code: int) -> String:
	if code <= 0:
		return "—"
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

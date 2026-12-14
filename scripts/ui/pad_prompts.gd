extends RefCounted
## SDL uses the same button numbers for all controllers. Convert only for
## display, after resolving the actual action and split-screen seat.

const PS_NAMES := {
	"A": "CROSS", "B": "CIRCLE", "X": "SQUARE", "Y": "TRIANGLE",
	"LB": "L1", "RB": "R1", "LT": "L2", "RT": "R2",
	"START": "OPTIONS", "BACK": "CREATE",
}
const XBOX_NAMES := {"START": "MENU", "BACK": "VIEW", "L3": "LS", "R3": "RS"}
const FACES := {
	"CROSS": Color("8cd6ff"), "CIRCLE": Color("ff8c88"),
	"SQUARE": Color("ffa6e3"), "TRIANGLE": Color("70f1cc")
}
const ARROWS := {"D-UP": 0, "D-RIGHT": 1, "D-DOWN": 2, "D-LEFT": 3}
const INK := Color("0a1526")
static var _last := -1
static var _families := {}
static var _translated := {}
static var _seat_ids: Array[int] = []


static func is_sony(name: String, vendor: int, guid: String, raw_name := "") -> bool:
	# SDL GUID bytes 4..5 encode a USB vendor in little-endian order.
	# A generic "Wireless Controller" name by itself is ambiguous.
	if vendor == 0x054c or (guid.length() == 32 and guid.substr(8, 4).to_lower() == "4c05"):
		return true
	var lower := (name + " " + raw_name).to_lower()
	for token in ["dualsense", "dualshock", "playstation", "ps5 controller", "ps4 controller", "ps3 controller"]:
		if lower.contains(token):
			return true
	return false


## Resolve by device even when a different player last moved the cursor.
## Keep Start/Back on legacy and unidentified ABXY pads. A newer Xbox has
## Menu/View, and Share on a DualShock 4 became Create on a DualSense.
static func native_family(title: String, guid: String, info: Dictionary) -> String:
	var raw := str(info.get("raw_name", ""))
	var lower := (title + " " + raw).to_lower()
	var vendor := int(info.get("vendor_id", 0))
	var product := int(info.get("product_id", 0))
	if is_sony(title, vendor, guid, raw):
		if product == 0x0268 or lower.contains("ps3") or lower.contains("playstation(r)3") or lower.contains("dualshock 3"):
			return "ps3"
		if product in [0x05c4, 0x09cc, 0x0ba0] or lower.contains("ps4") or lower.contains("dualshock"):
			return "ps4"
		return "playstation"
	if product == 0x028e or lower.contains("360"):
		return "legacy"
	if vendor == 0x045e or lower.contains("xbox") or lower.contains("steam deck"):
		return "xbox"
	return "legacy"


## Steam Input may present a PlayStation pad as a virtual Xbox. The Steam
## gamepad index is independent of Godot's SDL device number. Never guess
## it from pad order. Controls themselves continue to use SDL exclusively.
static func steam_family(api: Object, info: Dictionary) -> String:
	var index := int(info.get("steam_input_index", info.get("xinput_index", -1)))
	if index < 0:
		return ""
	var handle: int = api.getControllerForGamepadIndex(index)
	if not handle:
		return ""
	# ESteamInputType IDs from Steamworks / GodotSteam 4.24.
	match api.getInputTypeForHandle(handle):
		2: return "legacy"  # Xbox 360
		3, 14, 15: return "xbox"  # Xbox One, Deck and SteamOS handheld
		5: return "ps4"
		12: return "ps3"
		13: return "playstation"
	return ""


static func refresh_steam(api: Object) -> void:
	_watch_devices()
	_translated.clear()
	for id in Input.get_connected_joypads():
		var kind := steam_family(api, Input.get_joy_info(id))
		if kind:
			_translated[id] = kind


static func _watch_devices() -> void:
	if not Input.joy_connection_changed.is_connected(_connection):
		Input.joy_connection_changed.connect(_connection)


static func _connection(device: int, connected: bool) -> void:
	if not connected and device in _seat_ids:
		_seat_ids.clear()
	_families.erase(device)
	_translated.erase(device)
	if not connected and _last == device:
		_last = -1


static func observe(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		_last = event.device
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.65:
		_last = event.device
	elif event is InputEventMouseMotion and event.screen_relative.length_squared() >= 4.0:
		_last = -2
	elif (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed():
		_last = -2


static func active_device() -> int:
	_watch_devices()
	if _last == -2:
		return -2
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return -1
	return _last if _last in pads else pads[0]


static func using_pad() -> bool:
	# A family override identifies a translated pad. Keyboard input still
	# gets keyboard hints, including when that pad remains plugged in.
	var id := active_device()
	return id >= 0 or (id == -1 and UserSettings.prompt_style != "auto")


## With two pads the manual legend setting follows each seat independently.
## One pad retains the original setting even when P1 takes the keyboard.
static func paired(pair: Array[int]) -> void:
	_seat_ids = pair.duplicate()


static func second_device() -> int:
	if _seat_ids.size() == 2 and _seat_ids[1] >= 0:
		return _seat_ids[1] if _seat_ids[0] >= 0 else -1
	var pads := Input.get_connected_joypads()
	return pads[1] if pads.size() > 1 else -1


static func family(device := -1) -> String:
	_watch_devices()
	if device < 0:
		device = active_device()
		if device < 0:
			var pads := Input.get_connected_joypads()
			device = pads[0] if pads else -1
	if UserSettings.prompt_style != "auto" or UserSettings.p2_prompt_style != "auto":
		var style := UserSettings.p2_prompt_style if device >= 0 and device == second_device() else UserSettings.prompt_style
		if style != "auto":
			return style
	if device < 0:
		return "xbox"
	if _translated.has(device):
		return _translated[device]
	if not _families.has(device):
		if device not in Input.get_connected_joypads():
			return "xbox"
		_families[device] = native_family(Input.get_joy_name(device), Input.get_joy_guid(device), Input.get_joy_info(device))
	return _families[device]


static func is_playstation(device := -1) -> bool:
	return family(device) in ["playstation", "ps4", "ps3"]


static func label(key: String, device := -1) -> String:
	var kind := family(device)
	match kind:
		"ps4":
			if key == "BACK":
				return "SHARE"
		"ps3":
			if key in ["START", "BACK"]:
				return "START" if key == "START" else "SELECT"
		"xbox":
			return XBOX_NAMES.get(key, key)
		"legacy":
			return key if key in ["START", "BACK"] else XBOX_NAMES.get(key, key)
	return PS_NAMES.get(key, key)


## Before P2 joins there is no owning seat. Both controllers can add a
## player. Show both legends in a mixed pair, deduplicated on matching pads.
static func join_keys(pads: Array = Input.get_connected_joypads(), keyboard := not using_pad()) -> Array[String]:
	var keys: Array[String] = []
	if keyboard:
		keys.append("P")
	for i in mini(2, pads.size()):
		var key := label("START", pads[i])
		if key not in keys:
			keys.append(key)
	if keys.is_empty():
		keys.append(label("START"))
	return keys


static func draw_join(ci: CanvasItem, rect: Rect2, tint: Color) -> void:
	var keys := join_keys()
	var h := 28.0
	var total := -6.0
	for key in keys:
		total += width(key, h) + 6.0
	if total > rect.size.x:
		h = floorf(h * (rect.size.x - 6 * keys.size()) / total)
		total = -6.0
		for key in keys:
			total += width(key, h) + 6.0
	var x := rect.end.x - total
	for key in keys:
		var w := width(key, h)
		draw_key(ci, Vector2(x + w / 2, rect.get_center().y), key, tint, h)
		x += w + 6.0


static func width(key: String, h: float) -> float:
	if FACES.has(key) or ARROWS.has(key) or key == "D-PAD":
		return h
	var px := roundi(h * 0.52)
	var length := ThemeDB.fallback_font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return maxf(h, length + h * (1.45 if key in ["MENU", "OPTIONS"] else 0.67))


## Original geometric marks. No reliance on the active font having Unicode
## symbols. The silhouette, as well as the colour, identifies each button.
static func draw_key(ci: CanvasItem, p: Vector2, key: String, tint: Color, h := 28.0) -> void:
	if FACES.has(key):
		var col: Color = FACES[key]
		var pen := maxf(1.5, h * 0.084)
		var r := h * 0.24
		ci.draw_circle(p, h * 0.52, INK, true, -1, true)
		ci.draw_arc(p, h * 0.47, 0, TAU, 32, Color(col, 0.56), h * 0.045, true)
		match key:
			"CROSS":
				for sign_x: int in [-1, 1]:
					var v := Vector2(sign_x, 1) * r * 0.94
					ci.draw_line(p - v, p + v, col, pen, true)
			"CIRCLE":
				ci.draw_arc(p, r, 0, TAU, 28, col, pen, true)
			"SQUARE":
				ci.draw_rect(Rect2(p - Vector2.ONE * r * 0.89, Vector2.ONE * r * 1.78), col, false, pen, true)
			"TRIANGLE":
				var top := p + Vector2.UP * r * 1.16
				ci.draw_polyline(PackedVector2Array([
					top, p + Vector2(1.08, 0.77) * r, p + Vector2(-1.08, 0.77) * r, top
				]), col, pen, true)
		return
	if ARROWS.has(key) or key == "D-PAD":
		ci.draw_circle(p, h * 0.53, INK, true, -1, true)
		for n in 4:
			var v := Vector2.UP.rotated(n * PI / 2)
			var active: bool = key == "D-PAD" or n == ARROWS.get(key)
			var wing := v.orthogonal() * h * 0.115
			var outer := p + v * h * 0.42
			var inner := p + v * h * 0.17
			ci.draw_colored_polygon(PackedVector2Array([
				outer + wing, outer - wing, inner - wing, p + v * h * 0.06, inner + wing
			]), tint if active else Color(tint, 0.27))
		return
	var px := roundi(h * 0.52)
	var w := width(key, h)
	var corner := p - Vector2(w, h) * 0.5
	var k := h * 0.18
	ci.draw_colored_polygon(PackedVector2Array([
		corner + Vector2(k, 0), corner + Vector2(w, 0), corner + Vector2(w, h - k),
		corner + Vector2(w - k, h), corner + Vector2(0, h), corner + Vector2(0, k)
	]), tint)
	var ink := Color("fff3de") if tint.get_luminance() < 0.35 else INK
	if key in ["MENU", "OPTIONS"]:
		# Match the physical three bars on a modern Menu / Options key.
		var axis := Vector2.RIGHT if key == "MENU" else Vector2.DOWN
		for offset: int in [-1, 0, 1]:
			var mid := Vector2(corner.x + h * 0.59, p.y) + axis.orthogonal() * offset * h * 0.18
			ci.draw_line(mid - axis * h * 0.21, mid + axis * h * 0.21, ink, maxf(1.2, h * 0.077), true)
		corner.x += h * 0.78
		w -= h * 0.78
	ci.draw_string(ThemeDB.fallback_font, (corner + Vector2(0, h * 0.68)).round(), key,
		HORIZONTAL_ALIGNMENT_CENTER, w, px, ink)

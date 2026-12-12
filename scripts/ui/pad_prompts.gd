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
static var _playstation := {}


static func is_sony(name: String, vendor: int, guid: String, raw_name := "") -> bool:
	# SDL GUID bytes 4..5 encode a USB vendor in little-endian order.
	# A generic "Wireless Controller" name by itself is ambiguous.
	if vendor == 0x054c or (guid.length() == 32 and guid.substr(8, 4).to_lower() == "4c05"):
		return true
	var lower := (name + " " + raw_name).to_lower()
	for token in ["dualsense", "dualshock", "playstation", "ps5 controller", "ps4 controller"]:
		if lower.contains(token):
			return true
	return false


static func _connection(device: int, connected: bool) -> void:
	_playstation.erase(device)
	if connected:
		_last = device
	elif _last == device:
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
	if not Input.joy_connection_changed.is_connected(_connection):
		Input.joy_connection_changed.connect(_connection)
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


static func is_playstation(device := -1) -> bool:
	if UserSettings.prompt_style != "auto":
		return UserSettings.prompt_style == "playstation"
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return false
	if device < 0:
		device = _last if _last in pads else pads[0]
	if device not in pads:
		return false
	if not _playstation.has(device):
		var info := Input.get_joy_info(device)
		_playstation[device] = is_sony(
			Input.get_joy_name(device), int(info.get("vendor_id", 0)),
			Input.get_joy_guid(device), str(info.get("raw_name", ""))
		)
	return _playstation[device]


static func label(key: String, device := -1) -> String:
	return PS_NAMES.get(key, key) if is_playstation(device) else XBOX_NAMES.get(key, key)


static func width(key: String, h: float) -> float:
	if FACES.has(key) or ARROWS.has(key) or key == "D-PAD":
		return h
	var px := roundi(h * 0.52)
	var length := ThemeDB.fallback_font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return maxf(h, length + h * 0.67)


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
	ci.draw_string(ThemeDB.fallback_font, (corner + Vector2(0, h * 0.68)).round(), key,
		HORIZONTAL_ALIGNMENT_CENTER, w, px, Color("fff3de") if tint.get_luminance() < 0.35 else INK)

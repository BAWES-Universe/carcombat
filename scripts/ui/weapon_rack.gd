extends RefCounted

## One instrument per seat. Read the actual trigger selection and confirmed
## ammo separately. A pickup entering the belt does not steal the trigger.
const SELECTOR := preload("res://scripts/input/weapon_selector.gd")
const D := preload("res://scripts/ui/race_instruments.gd")
const LABELS := preload("res://scripts/ui/supply_labels.gd")
const ART := preload("res://scripts/ui/rack_art.gd")
const SHEET := preload("res://assets/ui/rack.png")
const WIDTH := 414.0
const READY := Color("93ffd3")
const PLATE := Color("071220f5")
const DIM := Color("8ca5ba")
const WEAPONS := SpecialWeapons.WEAPONS
const SLOT_WIDTH := 49.0
const NUMBERED := 6
const UNLOCK_SECONDS := 3.0

var selected := "rocket"
var mg_available := false
var belt := ["rocket"]
var _controls: LocalCarInput
var _bindings: LocalCarInput
var _inventory: SpecialWeapons
var rounds := 0
var rockets := 0
var state := ""
var ice_label := ""
var ice_time := 0.0
var _ice_span := 1.0
var rocket_ready := false
var needs_heat := false
var _dry := 0.0
var _cooldown := 0.0
var _recovery := 0.0
var _swap := 0.0
var _reloaded := 0.0
var _signature_range := false
var _range_wait := 0.0
var _picked := ""
var _added := 0
var _catch := 0.0
var _unlock := 0.0
var _ammo := {}
var _heat := -1.0
var _gain := 0.0
var _gain_hold := 0.0
var _time := 0.0
var _source := 0


## Query line of sight only on the physics tick, only while a pulse is selected.
func check_range(driver: Combatant, delta: float) -> void:
	if selected != "special" or not driver.alive:
		_range_wait = 0.0
		return
	_range_wait -= delta
	if _range_wait <= 0.0:
		var sp: SpecialWeapons = driver.car.get_node_or_null("Specials")
		_signature_range = sp != null and sp.signature_in_range()
		_range_wait = 0.1


func update(driver: Combatant, delta: float) -> void:
	_time += delta
	_swap = maxf(0, _swap - delta)
	_reloaded = maxf(0, _reloaded - delta)
	_catch = maxf(0, _catch - delta)
	_unlock = maxf(0, _unlock - delta)
	_gain_hold = maxf(0, _gain_hold - delta)
	var car: CarController = driver.car
	var sp: SpecialWeapons = car.get_node_or_null("Specials")
	_inventory = sp
	if _source != driver.get_instance_id() or not driver.alive:
		_source = driver.get_instance_id()
		_heat = car.heat
		_ammo.clear()
		_catch = 0
		_unlock = 0
		_gain_hold = 0
		_dry = 0.0
		belt = ["rocket"]
		_range_wait = 0
		_signature_range = false
	if car.heat > _heat:
		_gain = (_gain if _gain_hold > 0.65 else 0.0) + car.heat - _heat
		_gain_hold = 1.0
	_heat = car.heat
	rockets = floori(_heat / maxf(1, driver.rocket_heat_cost))
	var blocked := driver.ceasefire or driver.stunned > 0 or not driver.alive
	# Teach at the failed input, then let the gain count replace the hint.
	if car.nitro and _heat <= 0.5 and driver.alive and driver.stunned <= 0:
		_dry = 1.2
	else:
		_dry = maxf(0, _dry - delta)
	needs_heat = _dry > 0 and _heat <= 0.5 and driver.alive and driver.stunned <= 0
	var can_launch := not blocked and rockets > 0 and driver.get_rocket_cooldown() <= 0
	if can_launch and not rocket_ready:
		_reloaded = 0.32
	rocket_ready = can_launch
	var received := false
	var changed := sp != null and sp.ammo != _ammo
	if changed:
		for kind in sp.ammo:
			var increase: int = sp.count(kind) - int(_ammo.get(kind, 0))
			if increase > 0 and kind == "special" and sp.signature:
				# Separate from normal receipts. A simultaneous pickup can't
				# bury a driver's moment, or re-arm it on the next snapshot.
				_unlock = UNLOCK_SECONDS
				received = true
			elif increase > 0 and WEAPONS.has(kind):
				_picked = kind
				_added = increase
				_catch = 2.1
				received = true
		_ammo = sp.ammo.duplicate()
		if not _ammo.has("special"):
			_unlock = 0

	_controls = car.active_input() as LocalCarInput
	# Scripted takeovers replace the driving source, never the seat's bindings.
	_bindings = car.input_source as LocalCarInput
	mg_available = not blocked and label("mg_fire") != "—"
	var active := _controls.loadout.selected if _controls else (sp.current if sp else "")
	# Acknowledged depletion may arrive between the input and render ticks.
	if active != "rocket" and (not sp or sp.count(active) <= 0):
		active = "rocket"
	var wait := sp.get_cooldown() if sp else 0.0
	if wait > _cooldown:
		# Specials share recovery even when switching after a last shot.
		_recovery = maxf(wait, WEAPONS.get(selected, {}).get("cd", 0.0))
	elif wait <= 0:
		_recovery = 0
	_cooldown = wait
	if active != selected:
		_swap = 0.24
		selected = active
		if not received:
			_catch = 0
		_range_wait = 0
		_signature_range = false
	rounds = _count(selected)
	if changed:
		belt = _controls.loadout.available(car) if _controls else ["rocket"] + sp.held_list()
	if driver.ceasefire:
		state = "LOCKED"
	elif blocked:
		state = "FROZEN" if driver.alive else "WRECKED"
	elif _controls and _controls.loadout.release_required:
		state = "RELEASE"
	elif _controls and label("weapon_fire") == "—":
		state = "UNBOUND"
	elif selected == "rocket" and rockets == 0:
		state = "NEED HEAT"
	elif selected == "rocket" and not rocket_ready:
		state = _timer(driver.get_rocket_cooldown())
	elif selected == "special" and sp.awaiting_signature():
		state = "LINKING"
	elif wait > 0 and WEAPONS.has(selected):
		state = _timer(wait)
	elif selected == "special" and sp.signature and not _signature_range:
		state = "AT %d HP" % int(driver.max_health - 20) if sp.signature.variant == "scrap" else "GET CLOSE"
	else:
		state = "READY"
	_update_ice(driver, sp)


## Warn a driver before they waste a second bolt. The trigger remains live
## for chip damage or a shot at another rival. Keep each seat independent.
func _update_ice(driver: Combatant, sp: SpecialWeapons) -> void:
	ice_label = ""
	ice_time = 0.0
	if not driver.alive or driver.ceasefire:
		return
	if driver.stunned > 0.0:
		ice_label = "THAW IN"
		ice_time = driver.stunned
		_ice_span = SpecialOrdnance.FREEZE_SECONDS
		return
	if selected == "freeze" and is_instance_valid(driver.target) and driver.target.alive:
		var guard := SpecialWeapons.guard_left(driver.target)
		if driver.target.shield > guard:
			ice_label = "FOE SHIELDED"
			ice_time = driver.target.shield
			_ice_span = 3.0
			return
		if guard > 0.0:
			ice_label = "FOE STUN IMMUNE"
			ice_time = guard
			_ice_span = SpecialOrdnance.FREEZE_SECONDS + SpecialWeapons.THAW_GUARD
			return
	if sp and sp.freeze_guard > 0.0:
		ice_label = "STUN IMMUNE"
		ice_time = sp.freeze_guard
		_ice_span = SpecialWeapons.THAW_GUARD


func _timer(seconds: float) -> String:
	return "%.1f S" % (ceilf(seconds * 10.0) * 0.1)


func _count(kind: String) -> int:
	return rockets if kind == "rocket" else int(_ammo.get(kind, 0))


func label(action: String) -> String:
	return _bindings.label(action) if _bindings else UITheme.action_label(action)


func slot_label(kind: String) -> String:
	var action := SELECTOR.slot_for(kind, _inventory)
	return label(action) if action != &"" else "—"


func draw(ci: CanvasItem, size: Vector2, driver: Combatant, split := false) -> void:
	var h := 62.0 if split else 72.0
	var pos := size - Vector2(WIDTH + 23, h + (25 if split else 21))
	var sp: SpecialWeapons = driver.car.get_node_or_null("Specials")
	var info := CarRoster.info(sp.signature.variant) if sp and sp.signature else {}
	_machine_gun(ci, pos, h, driver)
	_main(ci, pos + Vector2(147, 0), h, info, driver)
	var strip_h := 45.0 if split else 51.0
	var strip := pos - Vector2(0, strip_h + 6)
	_belt(ci, strip, strip_h, driver)
	_controls_panel(ci, strip + Vector2(SLOT_WIDTH * NUMBERED + 2, 0), strip_h, sp, info)
	var empty := _controls.loadout.empty_slot(sp) if _controls else ""
	if empty != "":
		# An unowned shortcut gets its own receipt. The live trigger plate
		# continues to show precisely what the next click will fire.
		var origin := Vector2(26, 38) if split else strip + Vector2(WIDTH - 246, -50)
		D.field(ci, Rect2(origin, Vector2(246, 39)), PLATE)
		var text := "EMPTY   /   FIND A PICKUP"
		var mark := origin + Vector2(24, 19)
		if empty == "special":
			text = "OFF IN THIS MODE"
			if info:
				var remaining := ceili(sp.signature.THRESHOLD - sp.signature.charge)
				text = "DEAL %d MORE DAMAGE" % remaining
			_glyph(ci, "special", mark, 15)
		else:
			ci.draw_line(mark - Vector2(7, 0), mark + Vector2(7, 0), D.CYAN, 3)
			ci.draw_line(mark - Vector2(0, 7), mark + Vector2(0, 7), D.CYAN, 3)
		D.label(ci, origin + Vector2(139, 19), text, 17, D.GOLD)
	elif ice_time > 0.0 and (ice_label != "STUN IMMUNE" or (_catch <= 0 and _unlock <= 0)):
		var origin := Vector2(26, 38) if split else strip + Vector2(WIDTH - 272, -51)
		var color := D.GOLD if ice_label.begins_with("FOE") else D.CYAN
		D.field(ci, Rect2(origin, Vector2(272, 43)), PLATE)
		_glyph(ci, "freeze", origin + Vector2(24, 21), 15)
		D.label(ci, origin + Vector2(121, 18), ice_label, 17, color)
		D.label(ci, origin + Vector2(235, 18), _timer(ice_time), 20, D.IVORY)
		_track(ci, origin + Vector2(46, 34), 211, clampf(ice_time / _ice_span, 0, 1), color)
	elif _unlock > 0 and info and not driver.ceasefire:
		_signature_banner(ci, strip, info, split)
	elif _catch > 0 and not driver.ceasefire and _ammo.has(_picked):
		_collection(ci, strip, split)


# Fit custom long key names without shrinking normal controller prompts.
static func _key(ci: CanvasItem, p: Vector2, key: String, color: Color, h: float, max_width: float) -> void:
	if key in ["WHEEL UP", "WHEEL DN", "WHEEL L", "WHEEL R"]:
		# Use a roller with a direction arrow. Text labels at belt size
		# leave little room for the distinction between up and down.
		var axis := Vector2.UP if key == "WHEEL UP" else Vector2.DOWN
		if key in ["WHEEL L", "WHEEL R"]:
			axis = Vector2.LEFT if key == "WHEEL L" else Vector2.RIGHT
		var wheel := p - Vector2(8, 0)
		ci.draw_arc(wheel + Vector2(0, 3), 7, 0, PI, 12, color, 1.6, true)
		ci.draw_arc(wheel - Vector2(0, 3), 7, -PI, 0, 12, color, 1.6, true)
		for side in [-7, 7]:
			ci.draw_line(wheel + Vector2(side, -3), wheel + Vector2(side, 3), color, 1.6, true)
		ci.draw_rect(Rect2(wheel - Vector2(2, 7), Vector2(4, 8)), color)
		var at := p + Vector2(9, 0)
		var cross := axis.orthogonal() * 5.0
		ci.draw_line(at - axis * 6, at + axis * 6, color, 2, true)
		ci.draw_polyline([at - cross, at + axis * 6, at + cross], color, 2, true)
		return
	var size := minf(h, h * max_width / UITheme.PADS.width(key, h))
	UITheme.PADS.draw_key(ci, p, key, color, size)


# Keep the original pickup silhouettes at one sprite each in both viewports.
# The driver emblem, MG and Heat rocket use their own vector stamps.
static func _stamp(ci: CanvasItem, kind: String, p: Vector2, r: float, tint: Color, emblem: String) -> void:
	var i := ART.STAMPS.find(kind)
	if i < 0:
		ART.draw(ci, kind, p, r, tint, emblem)
		return
	var half := Vector2.ONE * r * (100.0 / 84.0)
	ci.draw_texture_rect_region(SHEET, Rect2(p - half, half * 2), Rect2(i * 200, 0, 200, 200))


static func _glyph(ci: CanvasItem, kind: String, p: Vector2, r: float, modulate := Color.WHITE) -> void:
	var i := ART.GLYPHS.find(kind)
	if i < 0:
		HudIcons.draw(ci, kind, p, r, HudIcons.color_for(kind) * modulate)
		return
	var half := Vector2.ONE * r * (64.0 / 48.0)
	ci.draw_texture_rect_region(SHEET, Rect2(p - half, half * 2), Rect2(i * 128, 224, 128, 128), modulate)


static func _track(ci: CanvasItem, start: Vector2, width: float, fill: float, tint: Color) -> void:
	ci.draw_rect(Rect2(start, Vector2(width, 4)), Color("394957"))
	if fill > 0:
		ci.draw_rect(Rect2(start, Vector2(width * fill, 4)), tint)


# The MG has a dedicated trigger. Its readiness never depends on selected
# ammo, Heat, the belt recovery timer or a held secondary trigger.
func _machine_gun(ci: CanvasItem, p: Vector2, h: float, driver: Combatant) -> void:
	var pulse := clampf(driver.get_mg_cooldown() * driver.mg_rate, 0, 1) if mg_available else 0.0
	var accent := D.GOLD.lerp(D.IVORY, pulse) if mg_available else DIM
	var tile := Rect2(p, Vector2(145, h))
	D.plate(ci, tile, accent, accent.darkened(0.38), 11)
	D.plate(ci, tile.grow(-2), PLATE.lerp(accent, 0.15 + pulse * 0.2), PLATE, 11)
	var kick := 0.0 if UserSettings.reduced_motion else pulse * 2
	_stamp(ci, "mg", p + Vector2(28, h * 0.5 - kick), 20, accent, "")
	D.label(ci, p + Vector2(76, h * 0.29), "MG", 27, D.IVORY if mg_available else DIM)
	_ammo_label(ci, "mg", p + Vector2(111, h * 0.29), 33, accent)
	var key := label("mg_fire")
	_key(ci, p + Vector2(68, h * 0.71), key, D.IVORY if mg_available else DIM, 25, 44)
	D.label(ci, p + Vector2(112, h * 0.71), "HOLD" if mg_available else "OFF", 16, accent)


# Selection and its fire button remain in a fixed location beside the MG.
func _main(ci: CanvasItem, p: Vector2, h: float, info: Dictionary, driver: Combatant) -> void:
	var tint := HudIcons.color_for(selected)
	var ready := state == "READY"
	var swap := _swap / 0.24
	var phase := swap * swap
	var kick := sin(swap * PI) * 0.12 - phase * 0.25
	if UserSettings.reduced_motion:
		kick = 0.0
	var accent := tint.lerp(D.IVORY, phase)
	var tile := Rect2(p, Vector2(WIDTH - 147, h))
	D.plate(ci, tile, accent, accent.darkened(0.3), 11)
	D.plate(ci, tile.grow(-2), PLATE.lerp(accent, 0.16 + 0.21 * phase), PLATE, 11)
	D.plate(ci, Rect2(p + Vector2(2, 2), Vector2(66, h - 4)), accent.darkened(0.35),
		D.INK.lerp(accent, 0.16), 11)
	var center := p + Vector2(35, h * 0.5)
	_stamp(ci, selected, center, h * 0.35 * (1.0 + kick), accent, info.get("emblem", "flame"))
	var title: String = WEAPONS[selected].name if WEAPONS.has(selected) else LABELS.title(selected)
	if selected == "special" and info:
		title = info.signature
	var top := p + Vector2(70, h * 0.29)
	var px := 24 if h < 70 else 27
	var width := D.SMALL.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	px = mini(px, floori(px * 91.0 / maxf(1, width)))
	ci.draw_string(D.SMALL, (top + Vector2(0, px * 0.35)).round(), title,
		HORIZONTAL_ALIGNMENT_LEFT, -1, px, D.IVORY)
	_ammo_label(ci, selected, top + Vector2(115, 0), 32 if h < 70 else 37, accent)
	var bottom := p + Vector2(127, h * 0.7)
	var status := READY if ready else D.GOLD
	if ready:
		ci.draw_polyline(PackedVector2Array([bottom + Vector2(-56, 0), bottom + Vector2(-51, 5),
			bottom + Vector2(-42, -6)]), READY, 2.5, true)
	D.label(ci, bottom, state, 20 if h < 70 else 22, status)
	if selected == "rocket" and not rocket_ready:
		_track(ci, p + Vector2(67, h - 8), 124, _rocket_fill(driver), tint)
	elif _recovery > 0 and WEAPONS.has(selected):
		_track(ci, p + Vector2(67, h - 8), 124, clampf(1 - _cooldown / _recovery, 0, 1), tint)
	# A short label and the actual binding stay in one fixed location.
	var trigger := p + Vector2(231, h * 0.36)
	ci.draw_line(p + Vector2(207, 6), p + Vector2(197, h - 6), Color(accent, 0.5), 1.5)
	_key(ci, trigger, label("weapon_fire"), D.IVORY if ready else DIM, 26, 49)
	D.label(ci, p + Vector2(228, h * 0.76), "FIRE", 17, accent if ready else DIM)


func _rocket_fill(driver: Combatant) -> float:
	var reload := 1.0 - clampf(driver.get_rocket_cooldown() / maxf(driver.rocket_cooldown, 0.01), 0, 1)
	return minf(reload, clampf(_heat / maxf(1, driver.rocket_heat_cost), 0, 1))


func _ammo_label(ci: CanvasItem, kind: String, p: Vector2, px: int, tint: Color) -> void:
	if kind == "mg":
		var radius := px * 0.16
		for side in [-1, 1]:
			ci.draw_arc(p + Vector2(side * radius, 0), radius, 0, TAU, 16, tint, px * 0.11, true)
	else:
		var count := _count(kind)
		D.label(ci, p, str(count), px, tint if count else D.ALERT)


# This cell always occupies the far end of the strip. The signature lives
# outside numbered pockets and a single previous detent from the rocket.
func _controls_panel(ci: CanvasItem, p: Vector2, h: float, sp: SpecialWeapons, info: Dictionary) -> void:
	var w := WIDTH - SLOT_WIDTH * NUMBERED - 2
	var center := p + Vector2(w * 0.5, h * 0.25)
	if info and _count("special") > 0:
		var equipped := selected == "special"
		var color := D.IVORY if equipped else D.GOLD
		var pulse := clampf((_unlock - UNLOCK_SECONDS + 0.5) * 2, 0, 1)
		D.plate(ci, Rect2(p, Vector2(w, h)), color, D.GOLD, 6)
		if not equipped:
			D.plate(ci, Rect2(p, Vector2(w, h)).grow(-2), Color("7a500e").lerp(D.GOLD, pulse), D.INK, 6)
		var ink := D.INK if equipped else D.IVORY
		_glyph(ci, "special", center - Vector2(38, 0), 9, Color.BLACK if equipped else Color.WHITE)
		if equipped:
			D.label(ci, center + Vector2(12, 0), "SPECIAL", 16, ink)
			_cycle_keys(ci, center + Vector2(0, h * 0.48), ink)
		else:
			D.label(ci, center + Vector2(12, 0), info.signature, 16, ink)
			var cue := pickup_prompt("special")
			_key(ci, p + Vector2(24, h * 0.73), cue[0], ink, 20, 32)
			D.label(ci, p + Vector2(74, h * 0.73), cue[1], 15, ink)
		return
	D.field(ci, Rect2(p, Vector2(w, h)), PLATE, 5)
	_cycle_keys(ci, center, D.IVORY)
	var base := p + Vector2(0, h * 0.69)
	if info:
		var fraction: float = sp.signature.charge / sp.signature.THRESHOLD
		D.label(ci, base + Vector2(41, 0), info.signature, 14, D.IVORY)
		D.label(ci, base + Vector2(93, 0), "%d%%" % floori(fraction * 100), 14, D.GOLD)
		_track(ci, p + Vector2(6, h - 5), w - 14, fraction, D.GOLD)
	elif _controls and _controls.loadout.last in belt and _controls.loadout.last != selected and label("weapon_last") != "—":
		_key(ci, base + Vector2(23, 1), label("weapon_last"), D.IVORY, 18, 32)
		D.label(ci, base + Vector2(59, 1), "LAST", 15, D.IVORY)
		_glyph(ci, _controls.loadout.last, base + Vector2(95, 1), 10)
	else:
		_key(ci, base + Vector2(20, 1), label("cam_target"), D.CYAN, 17, 31)
		D.label(ci, base + Vector2(73, 1), "TARGET CAM", 14, D.IVORY)


func _cycle_keys(ci: CanvasItem, center: Vector2, color: Color) -> void:
	for side in [-1, 1]:
		var key := label("weapon_prev" if side < 0 else "weapon_next")
		_key(ci, center + Vector2(39 * side, 0), key, color, 20, 33)
	D.label(ci, center, "CYCLE", 15, color)


# Reuse one set of positions and resolved prompts per seat. Keeping all
# backgrounds, atlas regions and font runs together lets the renderer batch
# them even when the two drivers carry completely different inventories.
class Slot:
	var kind: String
	var key: String
	var icon: Vector2
	var radius: float
	var number: Vector2
	var ammo: Vector2
	var size: int

var _slots: Array[Slot] = []


# Numbered cells never move. A spent round leaves a dim vacancy and
# cycling skips it. The next new pickup lights that exact position.
func _belt(ci: CanvasItem, p: Vector2, h: float, driver: Combatant) -> void:
	var span := SLOT_WIDTH
	while _slots.size() < NUMBERED:
		_slots.append(Slot.new())
	for j in NUMBERED:
		var slot := _slots[j]
		slot.kind = "rocket" if j == 0 else (_inventory.pockets[j - 1] if _inventory else "")
		slot.key = label(SELECTOR.SLOTS[j])
		var kind := slot.kind
		if kind.is_empty():
			var hole := p + Vector2(j * span, 0)
			D.plate(ci, Rect2(hole, Vector2(span - 1, h)), Color("122133cf"), Color("0a121dce"), 5)
			slot.icon = hole + Vector2(span * 0.5, h * 0.5)
			continue
		var current := kind == selected
		var color := HudIcons.color_for(kind)
		var gain := clampf((_catch - 1.6) * 2, 0, 1) if _picked == kind else 0.0
		if kind == "rocket":
			gain = maxf(gain, _reloaded / 0.32)
		var base := p + Vector2(j * span, -4 if current else 0)
		var tile := Rect2(base, Vector2(span - 1, h))
		var edge := color.lerp(D.IVORY, gain)
		var body := PLATE.lerp(edge, (0.28 if current else 0.06) + 0.32 * gain)
		if current:
			D.plate(ci, tile, D.IVORY, color, 5)
			tile = tile.grow(-2)
			var at := tile.position + Vector2(tile.size.x * 0.5, tile.size.y + 1)
			ci.draw_colored_polygon([at + Vector2(-8, 0), at + Vector2(8, 0), at + Vector2(0, 7)], color)
		D.plate(ci, tile, body, PLATE, 5)
		var cap := D.IVORY if current else D.STEEL
		if slot.key.length() == 1 and slot.key != "—":
			D.plate(ci, Rect2(base + Vector2(4, h - 21), Vector2(17, 18)), cap, cap, 2)
			slot.number = base + Vector2(12, h - 12)
			slot.icon = base + Vector2(span * 0.54, h * 0.33)
			slot.radius = h * 0.25
			slot.ammo = base + Vector2(span - 13, h - 12)
			slot.size = 19
		elif slot.key not in ["", "—"]:
			# A custom mouse, stick or multi-character binding gets the full row.
			_key(ci, base + Vector2(span * 0.48, h - 12), slot.key, cap, 18, span - 9)
			slot.number = Vector2.INF
			slot.icon = base + Vector2(16, 13)
			slot.radius = 10
			slot.ammo = base + Vector2(span - 12, 13)
			slot.size = 18
		else:
			slot.number = Vector2.INF
			slot.icon = base + Vector2(15, h * 0.5)
			slot.radius = 11
			slot.ammo = base + Vector2(span - 11, h * 0.5)
			slot.size = 18
		if kind == "rocket" and not rocket_ready:
			_track(ci, base + Vector2(5, h - 4), span - 11, _rocket_fill(driver), D.HOT)
	for slot in _slots:
		if not slot.kind.is_empty():
			_glyph(ci, slot.kind, slot.icon, slot.radius)
	for slot in _slots:
		if slot.kind.is_empty():
			if slot.key.length() == 1:
				D.label(ci, slot.icon, slot.key, 17, DIM)
			else:
				_key(ci, slot.icon, slot.key, DIM, 16, span - 7)
		elif slot.number.is_finite():
			D.label(ci, slot.number, slot.key, 16, D.INK)
	for slot in _slots:
		if not slot.kind.is_empty():
			_ammo_label(ci, slot.kind, slot.ammo, slot.size, D.IVORY)


## Prefer a direct slot. Otherwise teach the shortest *bound* direction
## around the belt. A remap may leave one or both cycle actions unassigned.
func pickup_prompt(kind: String) -> Array:
	if selected == kind:
		var verb := "FIRE" if state == "READY" else "WAIT"
		if state in ["GET CLOSE", "RELEASE", "UNBOUND"]:
			verb = state
		return [label("weapon_fire"), verb]
	var direct := slot_label(kind)
	if direct != "—":
		return [direct, "SELECT"]
	var next := label("weapon_next")
	var prev := label("weapon_prev")
	var steps := posmod(belt.find(kind) - belt.find(selected), belt.size())
	if prev != "—" and (next == "—" or steps * 2 > belt.size()):
		return [prev, "CYCLE ×%d" % (belt.size() - steps)]
	if next != "—":
		return [next, "CYCLE ×%d" % steps]
	return ["—", "UNBOUND"]


## The same roster name, emblem and effect used by the Garage. A short
## sweep settles into the persistent gold cell. No viewport or particle node.
func _signature_banner(ci: CanvasItem, p: Vector2, info: Dictionary, split: bool) -> void:
	var h := 56 if split else 76
	var age := UNLOCK_SECONDS - _unlock
	var phase: float = 0.0 if UserSettings.reduced_motion else pow(1.0 - clampf(age * 4, 0, 1), 3)
	var at := Vector2(26, 36) if split else p - Vector2(0, h + 10)
	at.x += phase * (-40 if split else 40)
	var box := Rect2(at, Vector2(WIDTH, h))
	var ink: Color = info.accent
	D.plate(ci, box, D.IVORY.lerp(D.GOLD, 1.0 - phase), D.GOLD, 9)
	D.plate(ci, box.grow(-2), D.INK.lerp(ink, 0.28), D.INK, 9)
	var crest := at + Vector2(42, h * 0.5)
	var r := h * 0.40
	# Nested lozenges echo the woven ring around a fired signature.
	for i in [0, 1, 2]:
		var size: float = r * (1.0 - i * 0.14)
		ci.draw_colored_polygon([crest + Vector2.UP * size, crest + Vector2.RIGHT * size,
			crest + Vector2.DOWN * size, crest + Vector2.LEFT * size], [D.GOLD, D.INK, ink.darkened(0.6)][i])
	HudIcons.draw_emblem(ci, info.emblem, crest, r * 0.49, D.IVORY)
	var text := at + Vector2(78, 0)
	var px := 26 if split else 31
	var width := D.SMALL.get_string_size(info.signature, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	ci.draw_string(D.SMALL, text + Vector2(0, h * 0.48), info.signature,
		HORIZONTAL_ALIGNMENT_LEFT, -1, mini(px, floori(139.0 * px / width)), D.IVORY)
	D.plate(ci, Rect2(text + Vector2(145, h * 0.10), Vector2(92, h * 0.39)), D.GOLD, D.GOLD, 4)
	var badge := "ARMED" if selected == "special" else "UNLOCKED"
	D.label(ci, text + Vector2(191, h * 0.29), badge, 17, D.INK)
	var tip: String = info.effect.to_upper().trim_suffix(".")
	var fit := mini(18, floori(18 * 234.0 / maxf(1, D.SMALL.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x)))
	ci.draw_string(D.SMALL, text + Vector2(0, h * 0.84), tip, HORIZONTAL_ALIGNMENT_LEFT, -1, fit, D.IVORY)
	var key := at + Vector2(WIDTH - 52, h * 0.35)
	var cue := pickup_prompt("special")
	_key(ci, key, cue[0], D.GOLD, h * 0.42, 68)
	D.label(ci, key + Vector2(0, h * 0.40), cue[1], 16, D.IVORY)


func _collection(ci: CanvasItem, p: Vector2, split: bool) -> void:
	var k := clampf((_catch - 1.84) / 0.26, 0, 1) if not UserSettings.reduced_motion else 0.0
	var a := clampf(_catch * 4, 0, 1)
	var title: String = WEAPONS[_picked].name + "   +%d" % _added
	var tip: String = LABELS.TIPS.get(_picked, "")
	var prompt := pickup_prompt(_picked)
	var binding: String = prompt[0]
	var cue: String = prompt[1]
	var tint := HudIcons.color_for(_picked)
	var w := 300
	var h := 45 if split else 52
	var origin := p + Vector2(WIDTH - w - k * k * 40, -10 - h)
	# The map caption occupies the rack's top edge in a half-height
	# viewport. Keep pickup notices out of the driver's line of fire.
	if split:
		origin = Vector2(26 + k * k * 40, 38)
	D.field(ci, Rect2(origin, Vector2(w, h)), Color(PLATE, a))
	LABELS.draw(ci, _picked, origin + Vector2(31, h * 0.5), h * 0.45, a)
	var center := origin + Vector2((w - 22) * 0.5, h * 0.5)
	D.label(ci, center + Vector2(0, -9), title, 18 if split else 20, Color(tint, a))
	var fit := minf(16, floorf((w - 139) / maxf(1.0, D.SMALL.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) * 16))
	D.label(ci, center + Vector2(0, 10), tip, int(fit), Color(D.IVORY, a))
	var key := origin + Vector2(w - 41, h * 0.5)
	_key(ci, key - Vector2(0, 8), binding, Color(DIM if cue == "WAIT" else tint, a), 21, 57)
	D.label(ci, key + Vector2(0, 11), cue, 14, Color(D.IVORY, a))


## The Heat meter and rocket slot draw from the same bank, never predicted ammo.
func draw_heat(ci: CanvasItem, p: Vector2, car: CarController, key: String) -> void:
	var flash := clampf((_gain_hold - 0.6) * 2.5, 0.0, 1.0)
	var color := D.CYAN if car.nitro_active else D.HOT.lerp(D.GOLD, flash)
	var gaining := _gain_hold > 0.0 and _gain >= 1.0
	if not gaining and not needs_heat and car.heat <= 0.5:
		return
	var origin := p - Vector2(82, 14)
	D.field(ci, Rect2(origin, Vector2(164, 28)), PLATE, 6)
	if needs_heat:
		_key(ci, p - Vector2(48, 0), key, D.GOLD, 20, 49)
		D.label(ci, p + Vector2(25, 0), "DRIFT FOR HEAT", 16, D.IVORY)
	elif gaining and not car.nitro_active:
		HudIcons.draw(ci, "heat", p - Vector2(53, 0), 10 + 3 * flash, color)
		var msg := "DRIFT" if car.drifting else "HEAT"
		D.label(ci, p + Vector2(7, 0), "%s   +%d" % [msg, roundi(_gain)], 19, color)
	else:
		_key(ci, p - Vector2(42, 0), key, D.IVORY, 20, 61)
		D.label(ci, p + Vector2(13, 0), "BOOST", 17, color)
		for n in 3:
			var v := p + Vector2(40 + n * 9, 0)
			var fade := fposmod(_time * 5 - n * 0.3, 1.0) if car.nitro_active else 0.45
			ci.draw_polyline(PackedVector2Array([v + Vector2(-4, -6), v, v + Vector2(-4, 6)]),
				Color(color, 0.4 + fade * 0.6), 3, true)

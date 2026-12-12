extends RefCounted

## One per local driver. Only the actual firing slot touches the large trigger
## plate. Everything above it follows the real cycle order, even when the
## server restores the inventory or the last shot auto-selects another kind.
const D := preload("res://scripts/ui/race_instruments.gd")
const LABELS := preload("res://scripts/ui/supply_labels.gd")
const ART := preload("res://scripts/ui/rack_art.gd")
const SHEET := preload("res://assets/ui/rack.png")
const WIDTH := 414.0
const READY := Color("93ffd3")
const PLATE := Color("071220f5")
const DIM := Color("8ca5ba")
const WEAPONS := SpecialWeapons.WEAPONS

var selected := ""
var reserves: Array = []
var rounds := 0
var rockets := 0
var state := ""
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
	_gain_hold = maxf(0, _gain_hold - delta)
	var car: CarController = driver.car
	var sp: SpecialWeapons = car.get_node_or_null("Specials")
	if _source != driver.get_instance_id() or not driver.alive:
		_source = driver.get_instance_id()
		_heat = car.heat
		_ammo.clear()
		_catch = 0
		_gain_hold = 0
		_dry = 0.0
		reserves.clear()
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
			if increase > 0 and WEAPONS.has(kind):
				_picked = kind
				_added = increase
				_catch = 2.1
				received = true
		_ammo = sp.ammo.duplicate()
	var active := sp.current if sp and WEAPONS.has(sp.current) and sp.count(sp.current) > 0 else ""
	var wait := sp.get_cooldown() if sp else 0.0
	if wait > _cooldown:
		# A shared cooldown persists even if the previous shot used the last round.
		_recovery = maxf(wait, WEAPONS.get(selected, {}).get("cd", 0.0))
	elif wait <= 0:
		_recovery = 0
	_cooldown = wait
	if active != selected:
		changed = true
		_swap = 0.24
		selected = active
		if not received:
			_picked = active
			_added = 0
			_catch = 1.4 if active else 0.0
		_range_wait = 0
		_signature_range = false
	rounds = sp.count(selected) if selected else 0
	if changed:
		reserves.clear()
		if sp and sp.has_any():
			var held := sp.held_list()
			var index := held.find(selected)
			for n in held.size() - int(index >= 0):
				reserves.append(held[(index + 1 + n) % held.size()])
	if driver.ceasefire:
		state = "LOCKED"
	elif blocked:
		state = "FROZEN" if driver.alive else "WRECKED"
	elif not selected:
		state = "FIND A PAD" if reserves.is_empty() else "CYCLE"
	elif wait > 0:
		state = "%.1f S" % (ceilf(wait * 10.0) * 0.1)
	elif selected == "special" and sp.signature and sp.signature.RANGES.has(sp.signature.variant) and not _signature_range:
		state = "GET CLOSE"
	else:
		state = "READY"


func draw(ci: CanvasItem, size: Vector2, driver: Combatant, keys: Array, split := false, mouse := false) -> void:
	var h := 66.0 if split else 80.0
	var pos := size - Vector2(WIDTH + 23, h + (25 if split else 21))
	var sp: SpecialWeapons = driver.car.get_node_or_null("Specials")
	var info := CarRoster.info(sp.signature.variant) if sp and sp.signature else {}
	_sidearms(ci, pos, h, driver, keys, mouse)
	_main(ci, pos + Vector2(168, 0), h, info, keys[2])
	_queue(ci, pos, sp, info, keys[3])
	if _catch > 0 and not driver.ceasefire and _ammo.has(_picked):
		_collection(ci, pos, info, keys, split)


# Fit custom long key names without shrinking normal controller prompts.
static func _key(ci: CanvasItem, p: Vector2, key: String, color: Color, h: float, max_width: float) -> void:
	var size := minf(h, h * max_width / UITheme.PADS.width(key, h))
	UITheme.PADS.draw_key(ci, p, key, color, size)


# Keep the layered silhouettes at one sprite each in both viewports. The
# dynamic driver emblem and the empty slot still use their original paths.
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


static func _mouse(ci: CanvasItem, p: Vector2, right: bool, tint: Color) -> void:
	ci.draw_polyline(PackedVector2Array([p + Vector2(-6, 3), p + Vector2(-6, -6),
		p + Vector2(-3, -9), p + Vector2(3, -9), p + Vector2(6, -6), p + Vector2(6, 3)]), tint, 1.5, true)
	ci.draw_arc(p + Vector2(0, 3), 6, 0, PI, 9, tint, 1.5, true)
	ci.draw_rect(Rect2(p + Vector2(1 if right else -5, -7), Vector2(4, 6)), tint)


func _sidearms(ci: CanvasItem, p: Vector2, h: float, driver: Combatant, keys: Array, mouse: bool) -> void:
	var blocked := driver.ceasefire or driver.stunned > 0 or not driver.alive
	var trigger := clampf(driver.get_mg_cooldown() * driver.mg_rate, 0, 1)
	var flash := _reloaded / 0.32 if rocket_ready else 0.0
	var heat := D.HOT.lerp(D.IVORY, flash) if rocket_ready else DIM
	var bullet := D.GOLD.lerp(D.IVORY, trigger) if not blocked else DIM
	for row in 2:
		var offset := p + Vector2(6 * (1 - row), row * h * 0.5)
		var color := heat if row else bullet
		D.field(ci, Rect2(offset, Vector2(170, h * 0.5 - 2)), PLATE, 6)
		D.plate(ci, Rect2(offset, Vector2(9, h * 0.5 - 2)), color, color.darkened(0.4), 6)
		var center := offset + Vector2(31, h * 0.25 - 1)
		_key(ci, center, keys[row], color, 22, 42)
		if mouse and UITheme.PADS.width(keys[row], 22) <= 28:
			_mouse(ci, center + Vector2(22, 0), row == 1, D.IVORY)
		var icon := center + Vector2(44, 0)
		if row == 0:
			_glyph(ci, "mg", icon + Vector2(1 - trigger, 0), 13, bullet)
			D.label(ci, center + Vector2(81, 0), "MG", 19, DIM if blocked else D.IVORY)
			for i in 2:
				ci.draw_arc(center + Vector2(107 + i * 12, 0), 6, 0, TAU, 16, bullet, 3, true)
		else:
			_glyph(ci, "rocket", icon + Vector2(2, -1), 12 + flash, heat)
			D.label(ci, center + Vector2(82, -3), "ROCKET", 16, DIM if blocked else D.IVORY)
			D.label(ci, center + Vector2(117, 0), str(rockets), 25, DIM if blocked else (D.IVORY if rockets else D.ALERT))
			var bank := center + Vector2(58, 9)
			var ready := 1.0 - clampf(driver.get_rocket_cooldown() / maxf(driver.rocket_cooldown, 0.01), 0, 1)
			var partial := clampf(_heat / maxf(1, driver.rocket_heat_cost), 0, 1)
			_track(ci, bank, 50, minf(ready, partial), D.HOT if not blocked else DIM)


static func _track(ci: CanvasItem, start: Vector2, width: float, fill: float, tint: Color) -> void:
	ci.draw_rect(Rect2(start, Vector2(width, 4)), Color("394957"))
	if fill > 0:
		ci.draw_rect(Rect2(start, Vector2(width * fill, 4)), tint)


func _main(ci: CanvasItem, p: Vector2, h: float, info: Dictionary, key: String) -> void:
	var tint := HudIcons.color_for(selected) if selected else DIM
	var ready := state == "READY"
	var s := _swap / 0.24
	var phase := s * s
	var kick := (sin(s * PI) * 0.15 - phase * 0.25)
	var name := "NO SPECIAL" if selected.is_empty() else str(WEAPONS[selected].name)
	if selected == "special" and info:
		name = info.signature
	var accent := tint.lerp(D.IVORY, phase)
	# Gold/ice/orange edge, then a much larger two-tone weapon stamp.
	var tile := Rect2(p, Vector2(246, h - 2))
	var cut := 12.0
	D.plate(ci, tile, accent, accent.darkened(0.35), cut)
	D.plate(ci, tile.grow(-2), PLATE.lerp(accent, 0.13 + 0.25 * phase), PLATE, cut)
	var chip := Rect2(p + Vector2(2, 2), Vector2(84, h - 6))
	D.plate(ci, chip, accent.darkened(0.35), D.INK.lerp(accent, 0.16), cut)
	for n in 2:
		var foot := p + Vector2(7 + 8 * n, h - 14)
		D.plate(ci, Rect2(foot, Vector2(7, 9)), accent, accent, 3)
	var center := p + Vector2(44 + phase * 17, h * 0.5 - 1)
	_stamp(ci, selected, center, h * 0.35 * (1.0 + kick), accent, info.get("emblem", "flame"))
	var top := p + Vector2(90, h * 0.26)
	var px := 23 if h < 70 else 26
	var long := D.SMALL.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	px = mini(px, floori(px * 105.0 / maxf(1, long)))
	ci.draw_string(D.SMALL, (top + Vector2(phase * 5, px * 0.35)).round(), name,
		HORIZONTAL_ALIGNMENT_LEFT, -1, px, D.IVORY)
	if rounds:
		D.label(ci, p + Vector2(215, h * 0.27), str(rounds), 32 if h < 70 else 38, accent)
	var bottom := p + Vector2(86, h * 0.69)
	var color := tint if ready else DIM
	_key(ci, bottom + Vector2(18, 0), key, color, 23, 41)
	var indicator := READY if ready else (D.GOLD if selected or state == "LOCKED" else DIM)
	D.label(ci, bottom + Vector2(91, 0), state, 18 if h < 70 else 20, indicator)
	if ready:
		ci.draw_polyline(PackedVector2Array([bottom + Vector2(46, 0), bottom + Vector2(50, 4),
			bottom + Vector2(57, -5)]), READY, 2.5, true)
	if _recovery > 0 and selected:
		_track(ci, p + Vector2(82, h - 9), 140, clampf(1 - _cooldown / _recovery, 0, 1), tint)


func _queue(ci: CanvasItem, p: Vector2, sp: SpecialWeapons, info: Dictionary, key: String) -> void:
	var top := p + Vector2(13, -39)
	if info and selected != "special":
		var f := sp.signature.charge / sp.signature.THRESHOLD
		var narrow := reserves.size() > 4
		var width := 118 if narrow else 164
		D.field(ci, Rect2(top, Vector2(width, 35)), PLATE)
		_glyph(ci, "special", top + Vector2(21, 15), 12)
		D.label(ci, top + Vector2(73, 14), info.signature, 16, D.GOLD if f >= 1 else D.IVORY)
		if not narrow:
			var status := "FULL" if f >= 1 else "%d%%" % floori(f * 100)
			D.label(ci, top + Vector2(137, 14), status, 16, D.GOLD)
		_track(ci, top + Vector2(8, 28), width - 20, f, D.GOLD)
	if reserves.is_empty():
		return
	# Next is always first after the key. No duplicates on two-item racks.
	var x := WIDTH - reserves.size() * 46.0 + 5
	var origin := p + Vector2(x, -39)
	D.field(ci, Rect2(origin - Vector2(53, 0), Vector2(56, 35)), PLATE)
	_key(ci, origin + Vector2(-31, 17), key, D.IVORY, 21, 32)
	ci.draw_polyline(PackedVector2Array([origin + Vector2(-13, 11), origin + Vector2(-8, 17),
		origin + Vector2(-13, 23)]), D.GOLD, 2.5, true)
	for j in reserves.size():
		var kind: String = reserves[j]
		var color := HudIcons.color_for(kind)
		var k := clampf((_catch - 1.6) * 2, 0, 1) if _picked == kind else 0.0
		var base := origin + Vector2(j * 46, -3 * k)
		D.field(ci, Rect2(base, Vector2(47, 35)), PLATE.lerp(color, 0.45 * k))
		D.plate(ci, Rect2(base + Vector2(6, 0), Vector2(40, 3)), color, color)
		_glyph(ci, kind, base + Vector2(16, 19), 11.8 + 2.5 * k)
		D.label(ci, base + Vector2(34, 18), str(_ammo.get(kind, 0)), 18, D.IVORY)


## The large plate stays the actual trigger. If the pickup went into
## reserve, put the driver's cycle binding beside the new item instead.
func _collection(ci: CanvasItem, p: Vector2, info: Dictionary, keys: Array, split: bool) -> void:
	var duration := 2.1 if _added else 1.4
	var k := clampf((_catch - duration + 0.26) / 0.26, 0, 1)
	var a := clampf(_catch * 4, 0, 1)
	var title: String = WEAPONS[_picked].name
	var tip: String = LABELS.TIPS.get(_picked, "")
	if _picked == "special" and info:
		title = info.signature + ("  EARNED" if _added else "")
		tip = info.effect.to_upper().trim_suffix(".")
	elif _added:
		title += "   +%d" % _added
	var active := selected == _picked
	var cue := ("FIRE" if state == "READY" else "WAIT") if active else "CYCLE"
	var tint := HudIcons.color_for(_picked)
	var w := 351 if _picked == "special" else 276
	var h := 45 if split else 52
	var origin := p + Vector2(WIDTH - w - k * k * 40, -44 - h)
	D.field(ci, Rect2(origin, Vector2(w, h)), Color(PLATE, a))
	LABELS.draw(ci, _picked, origin + Vector2(31, h * 0.5), h * 0.45, a)
	var center := origin + Vector2((w - 22) * 0.5, h * 0.5)
	D.label(ci, center + Vector2(0, -9), title, 18 if split else 20, Color(tint, a))
	var fit := minf(16, floorf((w - 139) / maxf(1.0, D.SMALL.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) * 16))
	D.label(ci, center + Vector2(0, 10), tip, int(fit), Color(D.IVORY, a))
	var key := origin + Vector2(w - 41, h * 0.5)
	_key(ci, key - Vector2(0, 8), keys[2 if active else 3], Color(DIM if cue == "WAIT" else tint, a), 21, 54)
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

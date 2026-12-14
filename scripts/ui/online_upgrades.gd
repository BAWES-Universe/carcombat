extends CanvasLayer
class_name OnlineUpgrades

## Shared upgrade bay. Online the server validates spending, offline SalvageField handles it.
## Brass nut + salvage count, then three tiles (armor / speed / firepower) with level pips and the
## next cost in gold. Bound upgrade actions (or a click) call buy_upgrade; the server checks the
## salvage and applies the effect (armor / firepower in its damage maths, speed in the move cap and,
## here, the car's top speed). Tiles light up when affordable.

const D := preload("res://scripts/ui/race_instruments.gd")
const STATS := ["armor", "speed", "firepower"]
const LABELS := preload("res://scripts/ui/supply_labels.gd")
const NAMES := ["ARMOR", "SPEED", "DAMAGE"]
const GAINS := [8, 5, 6]
const COLORS := {"armor": Color(0.45, 0.75, 1.0), "speed": Color(1.0, 0.8, 0.2), "firepower": Color(1.0, 0.4, 0.15)}
const ACTIONS := ["upgrade_1", "upgrade_2", "upgrade_3"]
const MAX_LEVEL := 3          ## rules::UPGRADE_MAX_LEVEL

var driver: Combatant  ## Seat-local buyer for offline split.
var field    ## Offline SalvageField, mutually exclusive with a network session.
var session: NetSession
var _overlay: Control
var _tiles: Array = []
var _flash := {}
var _clock := 0.0
var _last_balance := 0
var _gain := 0
var _gained_at := -10.0
var bought := 0               ## buy requests sent (tests read it)


static func cost(level: int) -> int:   ## rules::upgrade_cost
	return 2 + 2 * level


func _init(s: NetSession) -> void:
	session = s
	layer = 12


func _ready() -> void:
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_PASS
	_overlay.draw.connect(_draw)
	_overlay.gui_input.connect(_on_gui)
	add_child(_overlay)


func _buyer() -> Combatant:
	return driver if driver else field.game.player


func salvage() -> int:
	if field:
		return _buyer().salvage
	var me = session.player(session.mp_id) if session.mp_id else null
	return int(me.salvage) if me else 0


func level(stat: String) -> int:
	if field:
		return _buyer().upgrades[stat]
	var up = session.upgrades()
	return int(up.get(stat)) if up else 0


func can_buy(stat: String) -> bool:
	if field:
		return field.can_buy(_buyer(), stat)
	var l := level(stat)
	return l < MAX_LEVEL and salvage() >= cost(l)


func buy(stat: String) -> void:
	if (field or session.match_id) and can_buy(stat):
		if field:
			MatchAuthority.current().buy_upgrade(field, _buyer(), stat)
		else:
			session.buy_upgrade(stat)
		bought += 1
		_flash[stat] = _clock


func _seat() -> LocalCarInput:
	var game = field.game if field else get_parent()
	return game.player_car.input_source as LocalCarInput


func _physics_process(_delta: float) -> void:
	var seat := _seat()
	if not seat:
		return
	for i in ACTIONS.size():
		if seat.tapped(ACTIONS[i]) and visible:
			buy(STATS[i])


func _on_gui(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		for i in _tiles.size():
			if _tiles[i].has_point(ev.position):
				buy(STATS[i])


func _process(delta: float) -> void:
	_clock += delta
	if visible:
		var balance := salvage()
		if balance > _last_balance:
			_gain = balance - _last_balance
			_gained_at = _clock
		elif balance < _last_balance:
			_gained_at = -10.0
		_last_balance = balance
		_overlay.queue_redraw()
	else:
		_last_balance = 0
		_gained_at = -10.0


func _draw() -> void:
	var ci := _overlay
	var scale_ui := clampf(ci.size.y / 720.0, 0.5, 3.0)
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * scale_ui)
	var vp := ci.size / scale_ui
	var balance := salvage()
	_tiles.clear()
	if balance == 0 and level("armor") + level("speed") + level("firepower") == 0:
		return
	var c := Vector2(vp.x * 0.5 - 24, vp.y - 49)
	var slot := Vector2(105, 60)
	var seat := _seat()
	var pad := seat != null and seat.prompt_device() >= 0
	var mark := c - Vector2(165, 0)
	D.field(ci, Rect2(mark - Vector2(47, 30), Vector2(94, 60)), Color(D.INK, 0.94), 8)
	D.label(ci, mark - Vector2(0, 14), "SALVAGE", 15, D.GOLD)
	LABELS.draw(ci, "salvage", mark + Vector2(-20, 9), 17)
	D.label(ci, mark + Vector2(12, 9), str(balance), 26, D.IVORY)
	if _clock - _gained_at < 2.65:
		var toast := c - Vector2(0, 51)
		var alpha := clampf((2.65 - _clock + _gained_at) * 3, 0, 1)
		D.field(ci, Rect2(toast - Vector2(196, 16), Vector2(392, 32)), Color(D.INK, 0.93 * alpha))
		var prompt := "CHOOSE AN UPGRADE"
		if seat and not pad and UserSettings.display_key("free_cursor") != 0:
			prompt = "HOLD %s TO CLICK" % seat.label("free_cursor")
		D.label(ci, toast - Vector2(117, 0), "SALVAGE  +%d" % _gain, 19, Color(D.GOLD, alpha))
		D.label(ci, toast + Vector2(65, 0), prompt, 16, Color(D.IVORY, alpha))
	for i in STATS.size():
		var stat: String = STATS[i]
		var tier := level(stat)
		var affordable := can_buy(stat)
		var col: Color = COLORS[stat]
		var at := c + Vector2(-61 + i * 110, 0)
		var r := Rect2(at - slot * 0.5, slot)
		_tiles.append(Rect2(r.position * scale_ui, slot * scale_ui))
		var flash := clampf(1 - (_clock - float(_flash.get(stat, -1))) / 0.35, 0, 1)
		var bg := Color(D.INK, 0.94).lerp(col, 0.22 if affordable else 0.0)
		D.field(ci, r, bg.lerp(Color.WHITE, flash * 0.65), 8)
		if affordable:
			var border := Color(col, 0.82 + 0.18 * sin(_clock * 5))
			ci.draw_line(r.position + Vector2(8, 0), r.position + Vector2(slot.x, 0), border, 2)
		var tint := D.IVORY if affordable else D.STEEL
		var key: String = seat.label(ACTIONS[i]) if seat else UITheme.action_label(ACTIONS[i])
		var w := UITheme.PADS.width(key, 20)
		if w <= 37:
			UITheme.PADS.draw_key(ci, at + Vector2(-28, -14), key, tint, 20)
			D.label(ci, at + Vector2(12, -14), NAMES[i], 15, tint)
		else:
			UITheme.PADS.draw_key(ci, at + Vector2(0, -30), key, tint, 19)
			D.label(ci, at + Vector2(0, -12), NAMES[i], 15, tint)
		var gain: int = GAINS[i]
		D.label(ci, at + Vector2(-23, 7), "+%d%%" % gain, 16, col.lightened(0.3))
		if tier < MAX_LEVEL:
			LABELS.draw(ci, "salvage", at + Vector2(9, 7), 10)
			D.label(ci, at + Vector2(26, 7), str(cost(tier)), 18, D.GOLD if affordable else D.STEEL)
		else:
			D.label(ci, at + Vector2(18, 7), "MAX", 16, D.GOLD)
		for k in MAX_LEVEL:
			var pip := Rect2(at + Vector2(-39 + k * 25, 19), Vector2(22, 5))
			var on := col if k < tier else Color(D.STEEL, 0.27)
			D.plate(ci, pip, on, on, 2)

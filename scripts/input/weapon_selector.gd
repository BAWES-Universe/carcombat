extends RefCounted

## Human intent only. The combat simulation and the server still own rounds,
## Heat, cooldowns and the actual shot. Never change the trigger on a pickup.
## slot_7 retains its save ID. It is the dedicated driver action, outside
## the six number keys. It also stays reachable on a pad by cycling.
const SLOTS := [&"slot_1", &"slot_2", &"slot_3", &"slot_4", &"slot_5", &"slot_6", &"slot_7"]
var selected := "rocket"
var last := ""
var release_required := false
var _pull := false
var _mg_pull := false
var _mg_blocked := false
var _empty := ""
var _empty_until := 0
var _empty_pocket := -1


func empty_slot(sp: SpecialWeapons = null) -> String:
	if _empty.is_empty() or Time.get_ticks_msec() >= _empty_until:
		return ""
	# A pickup can fill the exact cell we just tapped before the notice
	# expires. Retire the notice permanently so it cannot mask the receipt.
	if sp and _empty_pocket >= 0:
		if not sp.pockets[_empty_pocket].is_empty():
			_empty = ""
	elif sp and sp.count(_empty) > 0:
		_empty = ""
	return _empty


func clear_edges() -> void:
	_empty = ""
	_pull = false
	_mg_pull = false
	_mg_blocked = true
	release_required = true


func reset() -> void:
	selected = "rocket"
	last = ""
	clear_edges()


func available(car) -> Array:
	var sp := car.get_node_or_null("Specials") as SpecialWeapons if car else null
	var belt := ["rocket"]
	if sp:
		for kind in sp.pockets:
			if not kind.is_empty():
				belt.append(kind)
		if sp.count("special") > 0:
			belt.append("special")
	return belt


static func slot_for(kind: String, sp: SpecialWeapons) -> StringName:
	if kind == "rocket":
		return SLOTS[0]
	if kind == "special":
		return SLOTS[-1]
	var index := sp.pockets.find(kind) if sp and not kind.is_empty() else -1
	return SLOTS[index + 1] if index >= 0 else &""


func _select(kind: String, seat, car, pocket := -1) -> void:
	_empty = ""
	if kind == selected:
		return
	if kind != "rocket":
		var sp := car.get_node_or_null("Specials") as SpecialWeapons if car else null
		if not sp or not sp.select(kind):
			# Empty number slots don't move another weapon under the trigger.
			_empty = kind if not kind.is_empty() else "pickup"
			_empty_pocket = pocket
			_empty_until = Time.get_ticks_msec() + 1050
			if car:
				AudioDirector.play_selector(car, "cycle", 0.56)
			return
	last = selected
	selected = kind
	# Rolling through the belt while firing must not spend the next item.
	_pull = false
	release_required = seat.pressed("weapon_fire")
	if car:
		if kind == "rocket":
			AudioDirector.play_selector(car, "cycle", 0.91)
		else:
			AudioDirector.play_selector(car, "rack_" + kind)


## Consume every detent in arrival order, even if several (and their releases)
## arrive between physics ticks. The seat filters echoes, axis repeats and UI.
func observe(seat, event: InputEvent, car) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if car:
		var combat := car.get_node_or_null("Combat") as Combatant
		if not combat or not combat.alive or not combat.read_player_input:
			return
	if event.is_action_pressed(UserSettings.action_for("mg_fire", seat.seat)):
		_mg_pull = true
		_mg_blocked = false
		return
	if event.is_action_pressed(UserSettings.action_for("weapon_fire", seat.seat)):
		_empty = ""
		_pull = true
		release_required = false
		return
	var forward := event.is_action_pressed(UserSettings.action_for("weapon_next", seat.seat))
	if forward or event.is_action_pressed(UserSettings.action_for("weapon_prev", seat.seat)):
		var step := 1 if forward else -1
		var belt := available(car)
		_select(belt[posmod(maxi(0, belt.find(selected)) + step, belt.size())], seat, car)
		return
	if event.is_action_pressed(UserSettings.action_for("weapon_last", seat.seat)):
		var belt := available(car)
		if belt.size() > 1:
			_select(last if last in belt else (belt[1] if selected == "rocket" else "rocket"), seat, car)
		return
	for i in SLOTS.size():
		if event.is_action_pressed(UserSettings.action_for(SLOTS[i], seat.seat)):
			if i == 0:
				_select("rocket", seat, car)
			elif i == SLOTS.size() - 1:
				_select("special", seat, car)
			else:
				var sp := car.get_node_or_null("Specials") as SpecialWeapons if car else null
				_select(sp.pockets[i - 1] if sp else "", seat, car, i - 1)
			return


## Combatant reads once per physics tick. MG and rockets support sustained
## fire; limited ammunition needs a new pull. A click shorter than a tick counts.
func sample(seat, car) -> Dictionary:
	# The primary is a second channel. Its cadence is independent of every
	# selection, ammo update and cooldown on the secondary belt.
	var held_mg: bool = seat.pressed("mg_fire")
	if not held_mg:
		_mg_blocked = false
	var mg := not _mg_blocked and (held_mg or _mg_pull)
	_mg_pull = false
	var held: bool = seat.pressed("weapon_fire")
	if not held:
		release_required = false
	var special := selected != "rocket"
	if special:
		var sp := car.get_node_or_null("Specials") as SpecialWeapons if car else null
		if not sp or sp.count(selected) <= 0:
			selected = "rocket"
			if last == selected:
				last = ""
			_pull = false
			release_required = held
			return {"mg": mg, "rocket": false, "special": false}
		# The existing ammo system also serves bots. A pickup or server row
		# may have changed its internal cursor since the last driver input.
		if sp.current != selected:
			sp.select(selected)
	var firing := not release_required and (_pull or (held and not special))
	_pull = false
	return {
		"mg": mg,
		"rocket": firing and selected == "rocket",
		"special": firing and special
	}

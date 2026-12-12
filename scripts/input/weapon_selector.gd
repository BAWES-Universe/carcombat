extends RefCounted

## Human intent only. The combat simulation and the server still own rounds,
## Heat, cooldowns and the actual shot. Never change the trigger on a pickup.
const ORDER := ["rocket", "power", "homing", "freeze", "napalm", "mines", "special"]
const SLOTS := [&"slot_1", &"slot_2", &"slot_3", &"slot_4", &"slot_5", &"slot_6", &"slot_7"]
var selected := "rocket"
var last := ""
var release_required := false
var _pull := false
var _mg_pull := false
var _mg_blocked := false
var _empty := ""
var _empty_until := 0


func empty_slot() -> String:
	return _empty if not _empty.is_empty() and Time.get_ticks_msec() < _empty_until else ""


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
	return ["rocket"] + (sp.held_list() if sp else [])


func _select(kind: String, seat, car) -> void:
	_empty = ""
	if kind == selected:
		return
	if kind != "rocket":
		var sp := car.get_node_or_null("Specials") as SpecialWeapons if car else null
		if not sp or not sp.select(kind):
			# Empty number slots don't move another weapon under the trigger.
			_empty = kind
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
			_select(ORDER[i], seat, car)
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

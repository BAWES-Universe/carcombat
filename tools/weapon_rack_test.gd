extends SceneTree
## Real split-screen firing paths and read-only instrument state. Run with
## godot --headless --fixed-fps 60 --path . -s tools/weapon_rack_test.gd
const PAD := 9
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		push_error("RACK: " + description)
		failures += 1


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _press(event: InputEvent) -> void:
	for down in [true, false]:
		event.pressed = down
		Input.parse_input_event(event.duplicate())
		Input.flush_buffered_events()


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	_press(event)


func _pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = button
	_press(event)


func _mouse(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	_press(event)


func _run() -> void:
	MatchMenu.launch(self, {"mode": "clash", "map": "junkyard", "bots": 0, "seed": 44, "countdown": 0.01})
	await _frames(8)
	var g = current_scene.game
	g.flow.tick(12.0)
	await _frames(3)
	var first: Combatant = g.seats[0]
	var second: Combatant = g.seats[1]
	var a = g.hud._racks[0]
	var b = g.hud._racks[1]
	var one := SpecialWeapons.of(first)
	var two := SpecialWeapons.of(second)
	_check(a != b and a.selected == "rocket" and b.selected == "rocket", "independent, always-available triggers")
	_check(a.belt == ["rocket"] and a.slot_label("mg") == "—", "MG is independent of the belt")
	var pair: Array[int] = [-1, PAD]
	for seat in g.seats:
		seat.car.input_source._pair = pair
	UserSettings.prompt_style = "playstation"
	one.give("homing")
	one.give("freeze")
	one.give("mines")
	two.give("freeze")
	two.give("napalm")
	first.car.heat = 0.0
	second.car.add_heat(41.0)
	await _frames(2)
	_check(a.selected == "rocket" and b.selected == "rocket", "pickups never replace a chosen weapon")
	_check(a.belt == ["rocket", "homing", "freeze", "mines"], "only held kinds in wheel order")
	_check(a.slot_label("freeze") == "3" and a.slot_label("mines") == "4", "stable direct selection keys")
	_check(a.label("weapon_fire") == "RMB" and b.label("weapon_fire") == "R1", "per-seat trigger prompts")
	_check(a.label("mg_fire") == "LMB" and b.label("mg_fire") == "L1", "separate MG prompts")
	# Camera cuts and scripted input must leave both pilots' labels alone.
	first.car.use_override = true
	second.car.use_override = true
	a.update(first, 0.0)
	b.update(second, 0.0)
	_check(a.label("mg_fire") == "LMB" and b.label("mg_fire") == "L1", "scripted motion preserves seat prompts")
	first.car.use_override = false
	second.car.use_override = false
	a.update(first, 0.0)
	b.update(second, 0.0)
	_check(a.pickup_prompt("freeze") == ["3", "SELECT"], "pickup teaches its actual slot")
	_check(b.pickup_prompt("napalm") == ["D-LEFT", "CYCLE ×1"], "pad pickup teaches shortest cycle")
	UserSettings.rebind("weapon_prev", true, -1, 1)
	UserSettings.rebind("slot_3", false, KEY_T)
	UserSettings.apply_controls()
	_check(a.pickup_prompt("freeze") == ["T", "SELECT"], "custom slot takes effect immediately")
	_check(b.pickup_prompt("napalm") == ["D-RIGHT", "CYCLE ×2"], "unbound direction uses the other route")
	UserSettings.rebind("weapon_prev", true, JOY_BUTTON_DPAD_LEFT, 1)
	UserSettings.rebind("slot_3", false, KEY_3)
	UserSettings.apply_controls()
	_check(not a.rocket_ready and a.rockets == 0 and b.rocket_ready, "Heat is seat-local")
	_key(KEY_1)
	_pad(JOY_BUTTON_DPAD_LEFT)
	await _frames(2)
	_check(a.state == "NEED HEAT" and a.selected == "rocket", "an empty rocket teaches its cost")
	_check(a.mg_available and b.mg_available, "an empty tank leaves the MG live")
	_check(b.selected == "napalm" and b.rounds == 3 and b.belt.size() == 3, "pad previous wraps independently")
	var boost := InputEventKey.new()
	boost.physical_keycode = KEY_SHIFT
	boost.pressed = true
	Input.parse_input_event(boost)
	Input.flush_buffered_events()
	await _frames(3)
	_check(a.needs_heat and not b.needs_heat, "empty boost calls out the correct seat's slide key")
	boost.pressed = false
	Input.parse_input_event(boost)
	Input.flush_buffered_events()
	first.car.add_heat(40.0)
	_key(KEY_2)
	await _frames(2)
	_check(not a.needs_heat and a.rocket_ready, "gaining Heat clears the hint")
	_check(a.selected == "homing" and a.rounds == 4 and a.state == "READY", "selected kind and ammo")
	_key(KEY_1)
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	await _frames(2)
	_check(a.selected == "mines" and a.rounds == 3, "reverse cycle wraps")
	one.give("power")
	await _frames(2)
	_check(a.selected == "mines" and a.slot_label("freeze") == "3", "power pickup keeps the active slot and hotkeys")
	_key(KEY_5)
	_pad(JOY_BUTTON_DPAD_RIGHT)
	await _frames(2)
	_check(a.selected == "power" and a.rounds == 1 and b.selected == "rocket", "both triggers changed")
	_check(a.pickup_prompt("power") == ["RMB", "FIRE"], "equipped weapon teaches the trigger")
	UserSettings.prompt_style = "xbox"
	_check(a.label("weapon_fire") == "RMB" and b.label("weapon_fire") == "RB", "Xbox pad keeps P1 on mouse")
	_check(b.label("mg_fire") == "LB", "Xbox MG on its own shoulder")
	_mouse(MOUSE_BUTTON_LEFT)
	_mouse(MOUSE_BUTTON_RIGHT)
	_pad(JOY_BUTTON_LEFT_SHOULDER)
	_pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(3)
	_check(first.get_mg_cooldown() > 0 and second.get_mg_cooldown() > 0, "both MG triggers fired alongside belt")
	_check(one.count("power") == 0 and a.selected == "rocket" and a.state == "READY", "last round returns to rocket")
	_check(not b.rocket_ready and b.rockets > 0 and b.state.ends_with(" S"), "rocket cooldown distinct from Heat")
	_key(KEY_2)
	await _frames(2)
	_check(a.selected == "homing" and a.state != "READY" and a.rounds == 4, "shared cooldown after last round")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	await _frames(3)
	_check(a.selected == "freeze" and a.state != "READY", "switching does not hide a cooldown")
	await _frames(63)
	_check(a.state == "READY" and b.rocket_ready, "recovery clocks complete")
	one.apply_freeze(0.2)
	await _frames(2)
	_check(not a.mg_available and b.mg_available, "freeze blocks only the affected MG")
	_check(a.state == "FROZEN" and not a.rocket_ready and b.state == "READY", "freeze blocks only one seat")
	await _frames(15)
	_check(a.state == "READY" and a.rounds == 2, "thaw preserves ammo")
	one.clear()
	await _frames(2)
	_check(a.selected == "rocket" and a.belt == ["rocket"] and a.rounds == a.rockets, "rocket Heat count after reset")
	one.equip_signature("raider")
	two.equip_signature("police")
	first.hit_dealt.emit({"amount": 64.0})
	_key(KEY_2)
	_check(first.car.input_source.loadout.empty_slot(one) == "pickup", "first free slot explains missing ammo")
	one.give("napalm")
	_check(first.car.input_source.loadout.empty_slot(one) == "", "filling that slot immediately retires EMPTY")
	await _frames(2)
	_check(a.slot_label("napalm") == "2" and a._unlock == 0, "first pickup takes 2, charge needs a full 65")
	_key(KEY_R)
	_check(first.car.input_source.loadout.empty_slot() == "special", "R explains a partial charge")
	first.hit_dealt.emit({"amount": 1.0})
	second.hit_dealt.emit({"amount": 65.0})
	one.give("freeze")
	await _frames(2)
	_check(a.selected == "rocket" and a._unlock > 2.9 and a._picked == "freeze", "simultaneous receipt cannot hide unlock")
	_check(a.pickup_prompt("special") == ["R", "SELECT"] and b.pickup_prompt("special") == ["D-LEFT", "CYCLE ×1"],
		"signature is a separate shortcut and one step back from the rocket")
	_key(KEY_R)
	_pad(JOY_BUTTON_DPAD_LEFT)
	await _frames(3)
	_check(a.selected == "special" and b.selected == "special" and one.count("special") == 1,
		"signature selection by key and D-pad doesn't auto-cast")
	_check(a.pickup_prompt("special") == ["RMB", "FIRE"], "earn cue follows live selection")
	_mouse(MOUSE_BUTTON_RIGHT)
	await _frames(3)
	_check(a.selected == "rocket" and a._unlock == 0 and b._unlock > 0,
		"using one seat's signature clears just that unlock")
	one.give("mines")
	one.give("power")
	one.give("homing")
	first.hit_dealt.emit({"amount": 65.0})
	UserSettings.rebind("slot_7", false, KEY_T)
	UserSettings.apply_controls()
	await _frames(3)
	_key(KEY_T)
	await _frames(2)
	_check(a.slot_label("special") == "T" and a.selected == "special" and a._unlock > 0,
		"rebound signature can be earned again and selected with full pickup pockets")
	print("WEAPON_RACK_RESULT failures=", failures)
	quit(failures)

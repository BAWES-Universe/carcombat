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
	_check(a.slot_label("freeze") == "4" and a.slot_label("mines") == "6", "stable direct selection keys")
	_check(a.label("weapon_fire") == "RMB" and b.label("weapon_fire") == "R1", "per-seat trigger prompts")
	_check(a.label("mg_fire") == "LMB" and b.label("mg_fire") == "L1", "separate MG prompts")
	_check(a.pickup_prompt("freeze") == ["4", "SELECT"], "pickup teaches its actual slot")
	_check(b.pickup_prompt("napalm") == ["D-LEFT", "CYCLE ×1"], "pad pickup teaches shortest cycle")
	UserSettings.rebind("weapon_prev", true, -1, 1)
	UserSettings.rebind("slot_4", false, KEY_T)
	UserSettings.apply_controls()
	_check(a.pickup_prompt("freeze") == ["T", "SELECT"], "custom slot takes effect immediately")
	_check(b.pickup_prompt("napalm") == ["D-RIGHT", "CYCLE ×2"], "unbound direction uses the other route")
	UserSettings.rebind("weapon_prev", true, JOY_BUTTON_DPAD_LEFT, 1)
	UserSettings.rebind("slot_4", false, KEY_4)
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
	_key(KEY_3)
	await _frames(2)
	_check(not a.needs_heat and a.rocket_ready, "gaining Heat clears the hint")
	_check(a.selected == "homing" and a.rounds == 4 and a.state == "READY", "selected kind and ammo")
	_key(KEY_1)
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	await _frames(2)
	_check(a.selected == "mines" and a.rounds == 3, "reverse cycle wraps")
	one.give("power")
	await _frames(2)
	_check(a.selected == "mines" and a.slot_label("freeze") == "4", "power pickup keeps the active slot and hotkeys")
	_key(KEY_2)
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
	_key(KEY_3)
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
	print("WEAPON_RACK_RESULT failures=", failures)
	quit(failures)

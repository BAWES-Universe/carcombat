extends SceneTree
## Real split-screen firing paths and read-only instrument state. Run with
## godot --headless --fixed-fps 60 --path . -s tools/weapon_rack_test.gd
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
	_check(a != b and a.selected == "" and b.rounds == 0, "each seat starts with an empty trigger")
	one.give("homing")
	one.give("freeze")
	one.give("mines")
	two.give("napalm")
	first.car.heat = 0.0
	second.car.add_heat(41.0)
	await _frames(2)
	_check(a.selected == "homing" and a.rounds == 4 and a.state == "READY", "selected kind and ammo")
	_check(a.reserves == ["freeze", "mines"], "only the remaining kinds appear once, in cycle order")
	_check(b.selected == "napalm" and b.rounds == 3 and b.reserves.is_empty(), "second seat independent")
	_check(not a.rocket_ready and a.rockets == 0 and b.rocket_ready, "Heat is seat-local")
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
	one.cycle(-1)
	await _frames(2)
	_check(not a.needs_heat and a.rocket_ready, "gaining Heat clears the hint")
	_check(a.selected == "mines" and a.reserves == ["homing", "freeze"], "reverse cycle wraps")
	one.give("power")
	await _frames(2)
	_check(a.selected == "power" and a.rounds == 1, "power pickup takes priority")
	_check(one.fire() and second.fire_rocket(), "actual weapons depart")
	await _frames(2)
	_check(a.selected == "homing" and a.state != "READY" and a.rounds == 4, "shared cooldown after last round")
	_check(not b.rocket_ready and b.rockets > 0, "rocket cooldown is distinct from Heat")
	one.cycle()
	await _frames(3)
	_check(a.selected == "freeze" and a.state != "READY", "switching does not hide a cooldown")
	await _frames(63)
	_check(a.state == "READY" and b.rocket_ready, "recovery clocks complete")
	one.apply_freeze(0.2)
	await _frames(2)
	_check(a.state == "FROZEN" and not a.rocket_ready and b.state == "READY", "freeze blocks only one seat")
	await _frames(15)
	_check(a.state == "READY" and a.rounds == 2, "thaw preserves ammo")
	one.clear()
	await _frames(2)
	_check(a.selected.is_empty() and a.reserves.is_empty() and a.rounds == 0, "empty slot after reset")
	print("WEAPON_RACK_RESULT failures=", failures)
	quit(failures)

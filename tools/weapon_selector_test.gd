extends SceneTree

## Exercise the real input dispatcher, arsenal, upgrade shop and simulation.
## Run with --headless --fixed-fps 60 --path . -s tools/weapon_selector_test.gd
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error("SELECTOR: " + description)


func _frames(count := 3) -> void:
	for i in count:
		await process_frame


func _press(code: int, down: bool) -> void:
	var e
	if code < 0:
		e = InputEventMouseButton.new()
		e.button_index = -code
	else:
		e = InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _tap(code: int) -> void:
	_press(code, true)
	_press(code, false)


func _run() -> void:
	MatchMenu.launch(self, {"map": "junkyard", "countdown": 0.0, "bots": 1,
		"seed": 965, "hitstop": false, "career": false, "autostart": true})
	await scene_changed
	UserSettings.reset_defaults()
	UserSettings.apply_controls()
	await _frames()
	var game = current_scene.game
	game.bots[0].car.get_node("Brain").enabled = false
	var driver: Combatant = game.player
	var car: CarController = driver.car
	var seat := car.active_input() as LocalCarInput
	var belt := seat.loadout
	var sp := SpecialWeapons.of(driver)
	game.salvage.set_balance(driver, 14)
	car.heat = 0
	car.add_heat(60)
	_check(sp.pockets.size() + 2 == belt.SLOTS.size() and belt.SLOTS.size() == SpecialWeapons.ORDER.size() + 1, "room for every pickup, rocket and signature")
	_check(belt.available(car) == ["rocket"] and seat.label("mg_fire") == "LMB", "both base weapons available at spawn")
	_tap(-MOUSE_BUTTON_LEFT)
	await _frames()
	_check(driver.shots_fired == 1 and car.heat == 60, "even a sub-tick click fires exactly one MG round")
	_tap(KEY_1)
	_tap(-MOUSE_BUTTON_RIGHT)
	await _frames()
	_check(driver.shots_fired == 1 and car.heat == 40 and driver.get_rocket_cooldown() > 0.0,
		"slot one spends only rocket Heat")
	_tap(-MOUSE_BUTTON_RIGHT)
	await _frames()
	_check(car.heat == 40 and driver.salvage == 14, "cooldown and no accidental number-row purchases")
	_tap(KEY_G)
	await _frames()
	_check(driver.salvage == 12 and driver.upgrades.speed == 1, "dedicated upgrade input")
	_tap(KEY_5)
	_check(belt.selected == "rocket" and belt.empty_slot() == "pickup", "empty shortcut explains the missing item")
	sp.give("mines", 1)
	sp.give("homing", 2)
	sp.give("freeze")
	_check(belt.selected == "rocket", "pickup never grabs the trigger")
	_check(sp.pockets == ["mines", "homing", "freeze", "", ""], "new kinds take the next free pocket")
	_check(belt.available(car) == ["rocket", "mines", "homing", "freeze"], "cycle follows pickup order")
	for i in 3:
		_tap(-MOUSE_BUTTON_WHEEL_DOWN)
	_check(belt.selected == "freeze", "wheel burst skips empty slots and counts all notches")
	_tap(-MOUSE_BUTTON_WHEEL_DOWN)
	_check(belt.selected == "rocket", "wrap to rocket")
	_tap(-MOUSE_BUTTON_WHEEL_UP)
	_check(belt.selected == "freeze", "reverse wraps")
	_tap(KEY_Q)
	_check(belt.selected == "rocket", "quick swap recalls previous selection")
	_press(-MOUSE_BUTTON_LEFT, true)
	await _frames(15)
	var bullets := driver.shots_fired
	_check(bullets >= 3, "held MG repeats")
	_press(-MOUSE_BUTTON_RIGHT, true)
	_tap(KEY_2)
	await _frames(12)
	_check(belt.release_required and sp.count("mines") == 1 and driver.shots_fired > bullets,
		"switching while holding both triggers pauses only the selected weapon")
	bullets = driver.shots_fired
	_press(-MOUSE_BUTTON_RIGHT, false)
	_press(-MOUSE_BUTTON_RIGHT, true)
	await _frames(9)
	_check(sp.count("mines") == 0 and belt.selected == "rocket" and driver.shots_fired > bullets,
		"last mine returns to rocket while MG continues")
	_press(-MOUSE_BUTTON_RIGHT, false)
	_press(-MOUSE_BUTTON_LEFT, false)
	bullets = driver.shots_fired
	_tap(KEY_3)
	await _frames(32)
	var row := {"ammo_power": 1, "ammo_homing": 2, "ammo_napalm": 0, "ammo_mines": 0, "ammo_freeze": 2}
	OnlineMode.sync_inventory(sp, row)
	_check(sp.pockets == ["power", "homing", "freeze", "", ""], "new confirmation fills first hole without shifting")
	_press(-MOUSE_BUTTON_RIGHT, true)
	await _frames(40)
	_check(sp.count("homing") == 1 and sp.count("power") == 1 and belt.selected == "homing",
		"a server-side power refill cannot hijack a held special")
	_press(-MOUSE_BUTTON_RIGHT, false)
	row.ammo_homing = 0
	OnlineMode.sync_inventory(sp, row)
	_tap(-MOUSE_BUTTON_RIGHT)
	await _frames()
	_check(belt.selected == "rocket" and belt.available(car) == ["rocket", "power", "freeze"]
		and driver.shots_fired == bullets, "server depletion cancels pending pull")
	_tap(KEY_4)
	driver.ceasefire = true
	_tap(-MOUSE_BUTTON_RIGHT)
	await _frames()
	driver.ceasefire = false
	await _frames()
	_check(sp.count("freeze") == 2, "no queued launch through ceasefire")
	UserSettings.rebind("slot_4", false, KEY_R)
	UserSettings.rebind("weapon_fire", false, -MOUSE_BUTTON_XBUTTON1)
	UserSettings.apply_controls()
	_tap(KEY_1)
	_tap(KEY_R)
	_tap(-MOUSE_BUTTON_RIGHT)
	await _frames()
	_check(sp.count("freeze") == 2 and belt.selected == "freeze" and game.round_index == 1,
		"rebound R does not restart, old click inactive")
	_tap(-MOUSE_BUTTON_XBUTTON1)
	await _frames()
	_check(sp.count("freeze") == 1, "thumb button launches selected weapon")
	sp.reset_for_round()
	driver.reset_for_round(car.global_transform)
	_check(belt.selected == "rocket", "round reset clears stale selection")
	_check(sp.pockets == ["", "", "", "", ""], "round reset clears pocket assignment")
	# Exercise a full authoritative snapshot, refills, loss and reacquisition.
	row.ammo_homing = 4
	row.ammo_napalm = 1
	row.ammo_mines = 2
	OnlineMode.sync_inventory(sp, row)
	var initial := sp.pockets.duplicate()
	row.ammo_homing = 8
	OnlineMode.sync_inventory(sp, row)
	_check(sp.pockets == initial and not initial.has(""), "full snapshot stacks without duplicating")
	row.ammo_homing = 0
	row.ammo_napalm = 0
	OnlineMode.sync_inventory(sp, row)
	sp.give("napalm")
	sp.give("homing")
	_check(sp.pockets == ["power", "napalm", "freeze", "homing", "mines"], "old slot indices never leak after reacquisition")
	sp.reset_for_round()
	driver.reset_for_round(car.global_transform)
	await _cadence(driver)
	unload_current_scene()
	await process_frame
	print("SELECTOR_DONE failures=", failures)
	quit(failures)


## Same duration, same physical hold. Changing slots, launching and exhausting
## rounds must never interrupt the rate limiter on the independent MG.
func _cadence(driver: Combatant) -> void:
	UserSettings.reset_defaults()
	UserSettings.apply_controls()
	var car: CarController = driver.car
	car.heat_decay = 0.0
	car.heat_cap_bleed = 0.0
	car.heat = 100.0
	var shots := driver.shots_fired
	_press(-MOUSE_BUTTON_LEFT, true)
	for i in 180:
		if i in [30, 90, 150]:
			_tap(-MOUSE_BUTTON_RIGHT)
		await physics_frame
	_press(-MOUSE_BUTTON_LEFT, false)
	_check(driver.shots_fired - shots == 30 and car.heat == 40,
		"three seconds of MG held plus three rocket taps preserves all 30 rounds")
	print("CADENCE mg=", driver.shots_fired - shots, " heat=", car.heat)

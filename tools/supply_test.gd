extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/supply_test.gd
## Test the actual rack, drive-over and wreck drop paths together.
const GUIDE := preload("res://scripts/ui/pit_guide.gd")
const LABELS := preload("res://scripts/ui/supply_labels.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		push_error("SUPPLIES: " + description)
		failures += 1


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _run() -> void:
	# Both sampled centres are outside the radius during a glancing,
	# airborne pass. The middle of the path crosses the visible badge.
	var a := Vector3(-0.6, 3.6, 3.39)
	var b := Vector3(0.6, 3.7, 3.39)
	_check(PickupField.contact(a, b, Vector3.ZERO, "freeze").is_finite(), "swept contact")
	_check(not PickupField.contact(a + Vector3.UP, b + Vector3.UP, Vector3.ZERO, "freeze").is_finite(),
		"the tall beacon is not collectible")
	_check(not PickupField.contact(Vector3(0, 3.7, 3.8), Vector3(0, 4.6, 3.0), Vector3.ZERO, "freeze").is_finite(),
		"horizontal and vertical overlaps must be simultaneous")
	var cards := []
	for item in GUIDE.CARDS:
		cards.append(item[0])
	for kind in LABELS.KINDS:
		_check(cards.count(kind) == 1 and LABELS.title(kind) != "", "one field guide entry per mark")
	MatchMenu.launch(self, {"map": "junkyard", "bots": 0, "countdown": 0.01, "autostart": true, "career": false})
	await _frames(8)
	var game = current_scene.game
	var driver: Combatant = game.player
	var field: PickupField = game.pickups
	var reader = game.hud._supply
	var rack = game.hud._rack
	for s in field.slots:
		_check(LABELS.KINDS[s.icon.frame] == s.kind and s.icon.texture == LABELS.SHEET, "badge matches pad")
		_check(s.icon.visibility_range_end == 180 and not s.node.has_node("Light"), "world budget")
	# The car and the pickup radius straddle two different negative grid cells.
	driver.car.global_transform = Transform3D(Basis.IDENTITY, Vector3(-24.5, 1, 68))
	driver.car.linear_velocity = Vector3.ZERO
	game.cam.snap_to_target()
	var at := Vector3(-23.5, 0, 67)
	field.spawn_at("homing", at)
	var slot: Dictionary = field.slots.back()
	var sp := SpecialWeapons.of(driver)
	driver.car.add_heat(50)
	await _frames(10)
	_check(rack.state == "LOCKED" and not rack.rocket_ready, "live truce blocks both triggers")
	_check(reader.kind == "homing" and reader.benefit(driver) == "LOCKED", "approach tag reports lock")
	game.salvage.add_drop(at, 2, 998)
	field.apply_pickup(slot, driver.car)
	game.salvage.apply_collection(998, driver)
	await _frames(8)
	_check(slot.ready and not sp.has_any() and driver.salvage == 0, "no claim during truce")
	_check(game.salvage.drops.has(998), "no lost wreck loot")
	game.flow.tick(12.1)
	await _frames(8)
	_check(rack.state == "READY" and rack.rocket_ready, "both triggers unlock")
	_check(not slot.ready and sp.count("homing") == 4, "pad across boundary collected once")
	_check(driver.salvage == 2 and not game.salvage.drops.has(998), "salvage collected once")
	game.salvage.bay.buy("armor")
	_check(driver.upgrades.armor == 1 and driver.salvage == 0, "salvage buys the marked upgrade")
	field.set_pad_ready(slot.id, false, 3.0)
	field.set_pad_ready(slot.id, false, 2.0)
	_check(field._rearming.count(slot) == 1, "repeated network state is idempotent")
	field.reset()
	_check(field._rearming.is_empty() and slot.icon.visible, "reset clears pending timers")
	var far := field.spawn_at("power", Vector3(500, 0, 700))
	field._update_visible()
	_check(not far.visible and slot.node.visible, "far field hibernates while the local pad stays visible")
	field.set_pad_ready(far.get_meta("pad_id"), false, 0.05)
	# Simulate a roof between a camera and the pad. The UI must not paint
	# through it, even though the navigation index still knows about the pad.
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	camera.look_at_from_position(at + Vector3(0, 8, 10), slot.icon.global_position)
	var probe := preload("res://scripts/ui/supply_reader.gd").new()
	var one := {"slots": [slot]}
	probe.update(camera, driver, one, 0.2)
	_check(probe.kind == "homing", "visible from the second camera")
	var roof := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(4, 0.5, 4)
	collider.shape = slab
	roof.add_child(collider)
	roof.position = camera.global_position.lerp(slot.icon.global_position, 0.5)
	current_scene.add_child(roof)
	driver.ceasefire = true
	await _frames(8)
	probe.update(camera, driver, one, 0.2)
	_check(probe.kind.is_empty(), "roof occludes the approach tag")
	_check(not field._reachable(camera.global_position, slot, driver.car), "solid cover blocks collection")
	_check(not far.visible and field.slots.back().ready, "hidden pad still re-arms")
	driver.ceasefire = false
	sp.give("power")
	field.spawn_at("power", at)
	await _frames(4)
	_check(field.slots.back().ready and field.full_kind(driver.car) == "power",
		"a full driver leaves the pad armed and gets a reason")
	field.reset()
	_check(field.full_kind(driver.car).is_empty(), "reset clears refusal receipts")
	# Online Heatball disables combat even after kickoff. Its separate
	# drive-over pads follow the kickoff lock, never the weapons truce.
	var pitch := preload("res://scripts/heatball/boost_pads.gd").new()
	current_scene.add_child(pitch)
	driver.ceasefire = true
	driver.car.input_enabled = true
	driver.car.heat = 0.0
	pitch.spawn_at("heat", at)
	await _frames(4)
	_check(not pitch.slots.back().ready and driver.car.heat > 40, "Heatball turbo during weapon lock")
	print("SUPPLY_RESULT failures=", failures)
	quit(failures)

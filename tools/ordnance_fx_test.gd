extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/ordnance_fx_test.gd
## Test the actual car, its overlays, and both local and remote special skins.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, text: String) -> void:
	print("  PASS " if ok else "  FAIL ", text)
	if not ok:
		failures += 1


func _run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var car := CarController.new()
	car.freeze = true
	car.use_override = true
	scene.add_child(car)
	var combat := Combatant.new()
	combat.is_player = true
	car.add_child(combat)
	var rack := SpecialWeapons.of(combat)
	rack.apply_freeze(0.2)
	var coat = rack._ice
	_check(coat != null and not coat._parts.is_empty(), "frost wraps the actual model")
	var parts: Array = coat._parts.duplicate()
	var growth: float = coat._coat.get_shader_parameter("growth")
	for i in 6:
		await physics_frame
	_check(coat._coat.get_shader_parameter("growth") > growth, "crystals grow over time")
	rack.apply_freeze(0.35)
	_check(rack._ice == coat and rack.frozen > 0.3, "re-freeze extends one existing layer")
	for i in 27:
		await physics_frame
	await process_frame
	_check(not is_instance_valid(coat) and rack.frozen == 0 and car.input_enabled,
		"thaw releases ice and steering")
	_check(parts.all(func(m): return m.material_overlay == null), "thaw restores paint")
	rack.apply_freeze(2.2)
	combat._die(null, "RAM")
	await process_frame
	await process_frame
	_check(rack.frozen == 0 and not car.input_enabled and parts.all(func(m): return m.material_overlay == null),
		"death clears frost without restoring control")
	for kind in ["homing", "power"]:
		var p := Projectile.new()
		p.damage = 0.0
		p.splash_damage = 0.0
		SpecialWeapons.dress_missile(p, kind)
		_check(p.weapon_name == kind.to_upper() and p.glow_color == SpecialWeapons.WEAPONS[kind].color
			and p.damage == 0.0 and p.splash_damage == 0.0, kind + " replica skin preserves zero damage")
		p.free()
	for kind in [SpecialOrdnance.FIRE_POOL, SpecialOrdnance.MINE]:
		var o := SpecialOrdnance.spawn(kind, combat, Vector3(0, 0, -35), Vector3.ZERO)
		scene.add_child(o)
		var radius := SpecialOrdnance.POOL_RADIUS if kind == SpecialOrdnance.FIRE_POOL else SpecialOrdnance.MINE_TRIGGER_R
		var disc = o.get_node("HazardRadius")
		_check(disc.mesh.size.is_equal_approx(Vector2.ONE * 2 * radius),
			"projected hazard diameter %s m" % (radius * 2))
		if kind == SpecialOrdnance.MINE:
			o._detonate(null)
	scene.queue_free()
	await process_frame
	print("ORDNANCE_FX_DONE fails=", failures)
	quit(failures)

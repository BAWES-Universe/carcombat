extends SceneTree

## godot --headless --fixed-fps 60 -s tools/driver_test.gd
## Exercise the actual garage / armor / specials path with a private test profile.
const PASS := preload("res://scripts/game/driver_pass.gd")
const DAMAGE := {"hero": 34, "desert": 14, "police": 8, "toxic": 19}
var _fails := 0


class RemoteAuthority extends MatchAuthority:
	func is_networked() -> bool:
		return true


func _check(label: String, ok: bool) -> void:
	print("  PASS " if ok else "  FAIL ", label)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var saved := PASS._record
	var path := PASS.save_path
	PASS.save_path = "user://driver-test-%d.cfg" % OS.get_process_id()
	PASS._record = ConfigFile.new()
	CarRoster.choose_pearl(true)
	_check("pearl locked before rank 2", not CarRoster.use_pearl())
	PASS._record.set_value("career", "xp", PASS.TIER)
	CarRoster.choose_pearl(true)
	PASS._record = null
	_check("pearl equipped and saved at rank 2", CarRoster.use_pearl())
	var m = load("res://main.tscn").instantiate()
	m.game_options = {"bots": 1, "autostart": true, "countdown": 0.0, "hitstop": false}
	root.add_child(m)
	await physics_frame
	await physics_frame
	var game = m.get_node("Game")
	var player = game.player
	var victim = game.bots[0]
	var specials := SpecialWeapons.of(player)
	player.read_player_input = false
	victim.car.get_node("Brain").enabled = false
	for person in [player, victim]:
		person.car.freeze = true
	_check("no fabricated signature ammo", specials.give("special") == 0 and not SpecialWeapons.is_weapon("special"))
	for id in CarRoster.ORDER:
		await _duel(id, player, victim, specials)
	await _counterplay(player, victim, specials)
	specials.clear()
	_check("round resets charge", specials.count("special") == 0 and specials.signature.charge == 0)
	# Let short-lived pulses and guards expire before checking for leaked effects.
	await create_timer(2.2).timeout
	var local := MatchAuthority.current()
	MatchAuthority.install(RemoteAuthority.new())
	player.car.global_position = Vector3(0, 40, 0)
	specials.clear()
	specials._cd = 0.0
	specials.give("mines", 1)
	_check("mine selected", specials.current == "mines" and specials.count("mines") == 1)
	_check("airborne mine retained outside server range", not specials.fire() and specials.count("mines") == 1)
	MatchAuthority.install(local)
	await _claim_and_end(game, player, victim, specials)
	m.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PASS.save_path))
	PASS.save_path = path
	PASS._record = saved
	print("DRIVER_DONE fails=", _fails)
	quit(_fails)


func _duel(id: String, p, rival, sp: SpecialWeapons) -> void:
	CarRoster.apply(p.car, p, id)
	var skin: CarVisual = p.car.get_node("Visual")
	var path := "car_%s_body.glb" % id
	_check(id + " body, decal and portrait", skin.body.scene_file_path.ends_with(path)
		and skin.pearl and ResourceLoader.exists(preload("res://scripts/ui/driver_faces.gd").path_for(id))
		and skin._markers.has("MG_L") and skin._markers.has("Rocket_R"))
	p.shield = 0.0
	p.car.global_position = Vector3(0, 20, 0)
	rival.car.global_position = Vector3(0, 20, -7)
	rival.max_health = 500
	rival.health = 500
	rival.shield = 1.0
	sp.clear()
	sp.signature.add_hit({"amount": 75.0, "victim": {"health": -62.0}})
	_check(id + " excludes overkill", sp.signature.charge == 13)
	sp.clear()
	sp._cd = 0.0
	sp.give("homing")
	var hit := {"amount": 65.0, "weapon": "MG", "attacker": p, "point": rival.car.global_position}
	rival.take_hit(hit.duplicate())
	_check(id + " shield stops charging", sp.signature.charge == 0)
	rival.shield = 0.0
	rival.take_hit(hit.duplicate())
	rival.take_hit(hit.duplicate())
	_check(id + " single charge keeps selection", sp.count("special") == 1 and sp.current == "homing")
	sp.cycle()
	_check(id + " carousel", sp.current == "special")
	p.health = 40.0
	p.car.heat = 0.0
	var local := MatchAuthority.current()
	MatchAuthority.install(RemoteAuthority.new())
	CarRoster.equip_signature(p, "hero" if id != "hero" else "raider")
	_check(id + " rejected without server authority", sp.signature.variant == id and not sp.fire())
	MatchAuthority.install(local)
	if id in DAMAGE:
		rival.car.global_position = Vector3(0, 20, -35)
		_check(id + " no target keeps charge", not sp.fire() and sp.count("special") == 1)
		rival.car.global_position = Vector3(0, 20, -7)
	var before: float = rival.health
	_check(id + " fires, no feedback charge", sp.fire() and sp.signature.charge == 0 and sp.current == "homing")
	if id in DAMAGE:
		var launch: Vector3 = p.car.global_position
		p.car.global_position += Vector3.RIGHT * 40.0
		for i in 38:
			await physics_frame
		_check(id + " 650ms warning, no early damage", rival.health == before and sp.signature.windup > 0.0)
		for i in 4:
			await physics_frame
		_check(id + " pulse damage", before - rival.health == DAMAGE[id])
		_check(id + " pays once at original position", sp.signature.origin == launch and sp.signature.windup == 0.0 and sp.signature.charge == 0.0)
	match id:
		"raider":
			_check("ghost run", p.car.heat == p.car.heat_max and p.shield == 2.0)
		"scrap":
			_check("drydock", p.health == 70 and p.shield == 1.0)
		"police":
			_check("whiteout", SpecialWeapons.of(rival).frozen > 1.0)
		"toxic":
			_check("black rain", p.health == 59)


func _counterplay(p, victim, sp: SpecialWeapons) -> void:
	sp.equip_signature("hero")
	p.car.global_position = Vector3.UP * 20.0
	for answer in ["dodge", "shield", "cancel"]:
		sp.reset_for_round()
		victim.car.global_position = p.car.global_position + Vector3.LEFT * 10.0
		victim.shield = 0.0
		var hp: float = victim.health
		sp.collected_charge(false)
		_check("Power grants partial charge", sp.signature.charge == 25 and sp.count("special") == 0)
		sp.collected_charge(true)
		_check("single supply charge, cast " + answer, sp.count("special") == 1 and sp.fire())
		match answer:
			"dodge": victim.car.global_position += Vector3.LEFT * 15.0
			"shield": victim.shield = 1.0
			"cancel": sp.reset_for_round()
		for i in 42:
			await physics_frame
		_check(answer + " avoids a telegraphed pulse", victim.health == hp and sp.signature.windup == 0.0)


func _claim_and_end(game, p, victim, sp: SpecialWeapons) -> void:
	sp.reset_for_round()
	sp.equip_signature("hero")
	p.car.global_position = Vector3.UP * 20.0
	victim.car.global_position = p.car.global_position + Vector3.LEFT * 8.0
	victim.shield = 0.0
	var field := game.pickups as PickupField
	var pad: Dictionary = field.slots.filter(func(s): return s.kind == "power").front()
	field.apply_pickup(pad, p.car)
	_check("Power claim also grants 25 charge", sp.count("power") == 1 and sp.signature.charge == 25)
	field.set_pad_ready(pad.id, true)
	field.apply_pickup(pad, p.car)
	_check("full magazine leaves the pad and cannot farm charge", pad.ready and sp.signature.charge == 25)
	p.hit_dealt.emit({"weapon": "MG", "amount": 40.0})
	sp.select("special")
	p.team = 1
	victim.team = 1
	_check("no friendly launch or payment", not sp.fire() and sp.count("special") == 1)
	victim.team = 2
	var hp: float = victim.health
	_check("hostile launch", sp.fire() and sp.signature.windup > 0.0)
	game._end_round()
	for i in 42:
		await physics_frame
	_check("no late pulse on the podium", victim.health == hp and sp.signature.windup == 0.0)

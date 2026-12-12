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
	_check("signature cannot be picked up", specials.give("special") == 0 and not SpecialWeapons.is_weapon("special"))
	for id in CarRoster.ORDER:
		_duel(id, player, victim, specials)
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
		and skin.pearl and ResourceLoader.exists("res://assets/drivers/%s.png" % id)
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
	_check(id + " barred online", sp.signature.variant == id and not sp.fire())
	MatchAuthority.install(local)
	if id in DAMAGE:
		rival.car.global_position = Vector3(0, 20, -35)
		_check(id + " no target keeps charge", not sp.fire() and sp.count("special") == 1)
		rival.car.global_position = Vector3(0, 20, -7)
	var before: float = rival.health
	_check(id + " fires, no feedback charge", sp.fire() and sp.signature.charge == 0 and sp.current == "homing")
	if id in DAMAGE:
		_check(id + " pulse damage", before - rival.health == DAMAGE[id])
	match id:
		"raider":
			_check("ghost run", p.car.heat == p.car.heat_max and p.shield == 2.0)
		"scrap":
			_check("drydock", p.health == 70 and p.shield == 1.0)
		"police":
			_check("whiteout", SpecialWeapons.of(rival).frozen > 1.0)
		"toxic":
			_check("black rain", p.health == 59)

extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/signature_show_test.gd
## Stage confirmed events without a network or hardware controller.
const SHOW := preload("res://scripts/ui/signature_show.gd")
const ART := preload("res://scripts/fx/signature_field.gd")
const INVITED := preload("res://scripts/game/challengers.gd")
const CHASE := preload("res://scripts/camera/chase_camera.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _person(game, at: Vector3, local: bool) -> Combatant:
	var body := RigidBody3D.new()
	body.position = at
	game.main.add_child(body)
	var person := Combatant.new()
	person.is_player = local
	body.add_child(person)
	game.combatants.append(person)
	if local:
		var camera := CHASE.new()
		camera.target = body
		game.main.add_child(camera)
		game.seats.append(person)
		game.cameras.append(camera)
	return person


func _run() -> void:
	var start_rate := Engine.time_scale
	var thrust := ART.release_phase(0.13)
	var held := ART.release_phase(0.46)
	var end := ART.release_phase(ART.RELEASE)
	_check(thrust >= 0.2 and held > thrust and held - thrust < 0.04 and end == 1.0,
		"wave kicks, suspends for a third of a second, then clears")
	var game = GameMode.create("clash")
	game.main = Node3D.new()
	root.add_child(game.main)
	var stage := SHOW.new(game)
	game.main.add_child(stage)
	var first := _person(game, Vector3(300, 0, 0), true)
	var second := _person(game, Vector3(10, 0, 0), true)
	var remote := _person(game, Vector3.ZERO, false)
	first.team = 1
	remote.team = 1
	INVITED.enroll(remote, INVITED.id(7))
	game.player = first
	game.flow.go(MatchState.LIVE)
	UserSettings.reduced_motion = false
	SHOW.cue(remote, "hero", Vector3(900, 0, 0), 16.0, 0.65)
	_check(stage._events.is_empty(), "no world or card work for a distant cast")
	SHOW.cue(remote, "hero", Vector3.ZERO, 16.0, 0.65)
	_check(stage._events.size() == 1, "second seat alone receives nearby cast")
	var pulse: SHOW.Cast = stage._events[0]
	_check(pulse.variant == "hero" and pulse.face == "amal" and pulse.callsign == "Amal",
		"guest uses her own face and the correct warning for her kit")
	_check(not pulse.danger(first, Vector3.ONE) and not pulse.danger(remote, Vector3.ZERO),
		"no alarm for allies or the owner")
	_check(pulse.danger(second, -second.car.position), "hostile in range")
	second.shield = 1.0
	_check(not pulse.danger(second, -second.car.position), "safe through impact")
	second.shield = 0.2
	second.car.linear_velocity = Vector3.LEFT * 30
	_check(pulse.danger(second, Vector3.LEFT * 26) and not pulse.danger(second, Vector3.RIGHT * 26),
		"warn on a closing trajectory with a shield about to expire")
	SHOW.resolve(remote, "hero", Vector3.ZERO, 16.0)
	_check(not pulse.danger(second, Vector3.ONE) and second.health == second.max_health,
		"visual payoff ends warnings without inflicting damage")
	_check(pulse.contacts.is_empty() and pulse.loss == 0, "no invented hit on wave release")
	SHOW.contact(remote, second, 0.0)
	SHOW.contact(remote, second, 25.0)
	SHOW.contact(remote, second, 25.0)
	_check(pulse.contacts.size() == 1 and pulse.loss == 25.0 and pulse.contacts[second.get_instance_id()] == 25.0,
		"only count positive confirmed losses, once per target")
	SHOW.cue(second, "police", second.car.position, 17, 0.65)
	var cam: CHASE = game.cameras[1]
	_check(cam._focus_offset(0.25) < 0 and game.cameras[0]._focus_offset(0.25) == 0,
		"camera pushes in on the caster's seat only")
	SHOW.resolve(second, "police", second.car.position, 17)
	_check(cam._focus_offset(0.05) > 0, "confirmed release widens the view")
	_check(cam._sweep != Vector3.ZERO and game.cameras[0]._sweep == Vector3.ZERO, "dolly stays in its seat")
	cam._mouse_yaw = 0.5
	_check(cam._focus_offset(0.16) == 0 and cam._sweep == Vector3.ZERO, "free look takes priority")
	cam._mouse_yaw = 0
	cam.signature_focus(0, "scrap")
	cam._focus_offset(0.3)
	_check(cam._sweep.z > 0 and is_equal_approx(Engine.time_scale, start_rate),
		"guard pulls in without slowing the game or other seat")
	UserSettings.reduced_motion = true
	_check(cam._focus_offset(0.05) == 0, "reduced motion immediately cancels lens movement")
	SHOW.cue(first, "scrap", first.car.position, 0, 0)
	SHOW.resolve(first, "scrap", first.car.position, 0)
	_check(game.cameras[0]._focus_offset(0.1) == 0, "instant guard respects reduced motion")
	stage._process(SHOW.LIFE)
	_check(stage._events.is_empty() and not stage.is_processing(), "receiver sleeps after holds expire")
	SHOW.cue(remote, "desert", Vector3.ZERO, 20, 0.65)
	var rim := stage._events[0].ring
	remote.alive = false
	stage._process(0.1)
	_check(stage._events.is_empty() and not rim.visible and rim.is_queued_for_deletion(),
		"destroyed attacker stops the warning on the HUD and ground")
	SHOW.cue(first, "toxic", first.car.position, 18, 0.65)
	game.flow.go(MatchState.RESULTS)
	stage._process(0.1)
	_check(stage._events.is_empty(), "match end clears cards")
	game.main.queue_free()
	game.free()
	await process_frame
	quit(1 if failures else 0)

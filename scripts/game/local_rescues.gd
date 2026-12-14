extends RefCounted
## Offline counterpart of server/carcombat/src/duos.rs. Use the local game
## clock so Pause, fast replays and low frame rates share one rescue window.
const DUOS := preload("res://scripts/game/duos.gd")
const WINDOW := 20.0
const HOLD := 3.0
const RADIUS := 10.0

var pending := {}
var _game: GameMode


func _init(game: GameMode) -> void:
	_game = game
	for c in game.combatants:
		c.defer_elimination = _strand


func reset() -> void:
	for c in _game.combatants:
		_release(c)
	pending.clear()


func _strand(c: Combatant, attacker, weapon: String) -> bool:
	if _game.state != GameMode.PLAYING or weapon in ["STORM", "ARENA", "FORFEIT"]:
		return false
	var wing: Combatant = DUOS.partner(_game, c)
	if not wing or not wing.alive:
		return false
	pending[c.net_id] = {"person": c, "wing": wing, "weapon": weapon, "physics": c.car.is_physics_processing(),
		"attacker": attacker, "remaining": WINDOW, "held": 0.0}
	c.health = 0.0
	c.shield = 0.0
	c.target = null
	SpecialWeapons.of(c).cancel_signature()
	DUOS.strand(c)
	# The immobilised rigid body cannot integrate forces. Letting its
	# suspension tick would bank three seconds of thrust for the revive.
	c.car.set_physics_process(false)
	if c.is_player:
		AudioDirector.play_sfx("impact_metal", Vector3.ZERO, -3.0, 0.7)
	return true


static func in_range(wing: Combatant, c: Combatant) -> bool:
	var offset := wing.car.global_position - c.car.global_position
	return (
		absf(offset.y) < 3.0 and offset.length_squared() <= RADIUS * RADIUS
		and wing.has_line_of_sight(c)
	)


func advance(delta: float) -> void:
	if pending.is_empty():
		return
	for row in pending.values():
		var c: Combatant = row.person
		var wing: Combatant = row.wing
		row.remaining -= delta
		if row.remaining <= 0 or _game.storm.distance_outside(c.car.global_position) > 0:
			expire(c)
		elif wing.alive and wing.stunned <= 0.0 and wing.car.linear_velocity.length_squared() <= 25.0 and in_range(wing, c):
			row.held += delta
			if row.held >= HOLD:
				_revive(c)
		else:
			row.held = 0.0


func _release(c: Combatant) -> void:
	if pending.has(c.net_id):
		c.car.set_physics_process(pending[c.net_id].physics)
		pending.erase(c.net_id)
	DUOS.release(c)


func expire(c: Combatant) -> void:
	if not pending.has(c.net_id):
		return
	var row: Dictionary = pending[c.net_id]
	_release(c)
	# Re-enter the normal kill pipeline once, preserving credit for the
	# original attacker even when the other car fell to a different driver.
	c._die(row.attacker, row.weapon)


func _revive(c: Combatant) -> void:
	_release(c)
	c.car.global_basis = Basis(Vector3.UP, c.car.global_rotation.y)
	c.car.linear_velocity = Vector3.ZERO
	c.car.angular_velocity = Vector3.ZERO
	c.health = c.max_health * 0.4
	c.shield = 1.5
	c.alive = true
	c.read_player_input = c.is_player and not _game.options.get("player_autopilot", false)
	c.car.input_enabled = true
	c._tag_visible(true)
	if c.is_player:
		AudioDirector.play_sfx("pickup_power", Vector3.ZERO, -2.0, 1.12)

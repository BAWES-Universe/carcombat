extends RefCounted
## Called by one confirmed cast, regardless of viewport count. One
## receiver per machine, spatial warning/impact per source.
const LINES := preload("res://scripts/audio/driver_lines.gd")
const RANGE := 90.0
const TELLS := ["hero", "desert", "police", "toxic"]


static func line(variant: String) -> String:
	return LINES.LINES.get(variant, {}).get("skill", "")


static func play(driver: Combatant, variant: String, origin: Vector3) -> void:
	if not is_instance_valid(driver) or not driver.is_inside_tree() or variant not in CarRoster.ORDER:
		return
	var mixer := AudioDirector._inst
	if not is_instance_valid(mixer) or not mixer._enabled:
		return
	var distance := 0.0 if driver.is_player else mixer._distance(origin)
	if distance > RANGE:
		return
	if variant in TELLS:
		# Four different lead-ins share the same rising three-beat warning.
		# The directional sound remains if dialogue and subtitles are muted.
		mixer.play("tell_" + variant, origin, -1.0 if driver.is_player else 1.0)
	var radio = driver.get_tree().get_first_node_in_group(&"driver_radio")
	if not radio:
		return
	var priority := 2 if driver.is_player else 0
	# Even our own line yields to a threat in one of the two views.
	if variant in TELLS and not driver.is_player:
		for seat in mixer._locals:
			if not is_instance_valid(seat):
				continue
			var combat := seat.get_node_or_null("Combat") as Combatant
			if combat and combat.alive and not Combatant.allied(combat, driver) \
					and seat.global_position.distance_squared_to(origin) < 26.0 * 26.0:
				priority = 3
	if radio.signature_call(driver, variant, distance, priority):
		mixer._featured_until = mixer._clock + 1.1


static func impact(_driver: Combatant, variant: String, origin: Vector3) -> void:
	if variant in CarRoster.ORDER:
		AudioDirector.play_sfx("sig_" + variant, origin, 1.0)

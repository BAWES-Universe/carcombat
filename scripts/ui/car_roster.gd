extends RefCounted
class_name CarRoster

## All six racers share the tuned chassis. The original small top speed
## and armor modifiers are the only passive gameplay changes.
const PASS := preload("res://scripts/game/driver_pass.gd")
const ORDER := ["hero", "raider", "scrap", "desert", "police", "toxic"]

const CARS := {
	"hero": {
		"name": "INFERNO", "driver": "GHALIA", "district": "JAHRA", "number": 27,
		"emblem": "flame", "accent": Color("ff773d"), "signature": "RED TIDE",
		"effect": "Blast rivals within 16 m.",
		"story": "She built her first V8 in her father's garage. He still keeps her first burnt piston.",
		"armor": 3, "speed": 3, "handling": 3, "special": 4
	},
	"raider": {
		"name": "RAIDER", "driver": "MISHAL", "district": "QURAIN", "number": 13,
		"emblem": "blades", "accent": Color("ffbb37"), "signature": "GHOST RUN",
		"effect": "Refill Heat and shield for 2 s.",
		"story": "A night courier with a perfect record. Even at rush hour, the karak arrives hot.",
		"armor": 2, "speed": 5, "handling": 4, "special": 2
	},
	"scrap": {
		"name": "SCRAPJAW", "driver": "RASHED", "district": "SHUWAIKH", "number": 64,
		"emblem": "gear", "accent": Color("b8d688"), "signature": "DRYDOCK",
		"effect": "Restore 30 armor under a 1 s shield.",
		"story": "A port welder racing on borrowed time. The crew's last tow truck is on the line.",
		"armor": 5, "speed": 1, "handling": 2, "special": 3
	},
	"desert": {
		"name": "SANDSTORM", "driver": "HESSA", "district": "MUTLA", "number": 81,
		"emblem": "sun", "accent": Color("ffdb80"), "signature": "SIROCCO",
		"effect": "Hurl rivals away in a 20 m gust.",
		"story": "A sandstorm trapped her family in Mutla. At twelve, she led them back by touch.",
		"armor": 3, "speed": 4, "handling": 3, "special": 2
	},
	"police": {
		"name": "ENFORCER", "driver": "BADER", "district": "SALMIYA", "number": 5,
		"emblem": "badge", "accent": Color("78caff"), "signature": "WHITEOUT",
		"effect": "Stun exposed rivals within 17 m.",
		"story": "The fastest man on Gulf Road retired to fish. His old crew bet he couldn't win again.",
		"armor": 4, "speed": 3, "handling": 3, "special": 3
	},
	"toxic": {
		"name": "SLUDGE", "driver": "NOOR", "district": "AHMADI", "number": 39,
		"emblem": "toxic", "accent": Color("baf848"), "signature": "BLACK RAIN",
		"effect": "Drain armor from rivals within 18 m.",
		"story": "The refinery's top chemist drives a car built from waste. The prize funds her next one.",
		"armor": 2, "speed": 3, "handling": 5, "special": 5
	},
}
const STATS := ["armor", "speed", "handling", "special"]


static func info(variant: String) -> Dictionary:
	return CARS.get(variant, CARS["hero"])


static func pearl_unlocked() -> bool:
	return PASS.rank() >= 2


static func use_pearl() -> bool:
	return pearl_unlocked() and PASS.book().get_value("garage", "pearl", false)


static func choose_pearl(enabled: bool) -> void:
	if pearl_unlocked():
		PASS.book().set_value("garage", "pearl", enabled)
		PASS.book().save(PASS.save_path)


static func health_mult(variant: String) -> float:
	return 1.0 + 0.10 * float(int(info(variant).armor) - 3)


static func speed_mult(variant: String) -> float:
	return 1.0 + 0.025 * float(int(info(variant).speed) - 3)


static func use_night(id: String) -> bool:
	return PASS.has_wrap(id) and bool(PASS.record(id, "wrap"))


static func finish(id: String) -> String:
	return "NIGHT" if use_night(id) else ("PEARL" if use_pearl() else "FACTORY")


static func cycle_finish(id: String) -> void:
	var options := ["FACTORY"]
	if pearl_unlocked():
		options.append("PEARL")
	if PASS.has_wrap(id):
		options.append("NIGHT")
	var chosen: String = options[(options.find(finish(id)) + 1) % options.size()]
	PASS.book().set_value("driver_" + id, "wrap", chosen == "NIGHT")
	PASS.book().set_value("garage", "pearl", chosen == "PEARL")
	PASS.book().save(PASS.save_path)


static func paint_driver(visual, id: String) -> void:
	if use_night(id):
		visual.set_night(true)
	elif use_pearl():
		visual.set_pearl(true)


## Apply the chosen look + small stat modifiers to the player's car. Safe to call repeatedly:
## the base values are stored as metadata the first time.
static func apply(car: RigidBody3D, combatant, variant: String) -> void:
	if car == null:
		return
	car.set_meta("visual_variant", variant)
	var vis = car.get_node_or_null("Visual")
	if vis != null and vis.has_method("apply_variant"):
		vis.apply_variant(variant)
		if not MatchAuthority.current().is_networked():
			paint_driver(vis, variant)
	if not car.has_meta("base_max_speed"):
		car.set_meta("base_max_speed", car.max_speed)
	car.max_speed = float(car.get_meta("base_max_speed")) * speed_mult(variant)
	if combatant != null:
		if not combatant.has_meta("base_max_health"):
			combatant.set_meta("base_max_health", combatant.max_health)
		combatant.max_health = float(combatant.get_meta("base_max_health")) * health_mult(variant)
		combatant.health = combatant.max_health
		equip_signature(combatant, variant)


static func equip_signature(combatant, variant: String) -> void:
	if not MatchAuthority.current().is_networked() and variant in ORDER:
		var sp := SpecialWeapons.of(combatant)
		if sp:
			sp.equip_signature(variant)

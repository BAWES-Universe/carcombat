extends RefCounted
class_name CarRoster

## Driver order also indexes saved story progress and server pilots. Append new entries
## and run server/tools/export_roster.gd when adding a driver or changing their chassis.
## Keep existing factory tokens stable for rooms and rematches from earlier builds.
const PASS := preload("res://scripts/game/driver_pass.gd")
const FINISHES := ["FACTORY", "PEARL", "NIGHT"]

const CARS := {
	"hero": {
		"chassis": "balanced", "factory": "balanced",
		"name": "INFERNO", "driver": "GHALIA", "role": "MECHANIC", "district": "JAHRA", "number": 27,
		"emblem": "flame", "accent": Color("ff773d"), "signature": "RED TIDE",
		"effect": "Blast rivals within 16 m.",
		"story": "She built her first V8 in her father's garage. He still keeps her first burnt piston.",
		"armor": 3, "speed": 3, "handling": 3, "special": 4
	},
	"raider": {
		"chassis": "speed", "factory": "speed",
		"name": "RAIDER", "driver": "MISHAL", "role": "NIGHT COURIER", "district": "QURAIN", "number": 13,
		"emblem": "blades", "accent": Color("ffbb37"), "signature": "GHOST RUN",
		"effect": "Refill Heat and shield for 2 s.",
		"story": "A night courier with a perfect record. Even at rush hour, the karak arrives hot.",
		"armor": 2, "speed": 5, "handling": 4, "special": 2
	},
	"scrap": {
		"chassis": "armor", "factory": "armor",
		"name": "SCRAPJAW", "driver": "RASHED", "role": "PORT WELDER", "district": "SHUWAIKH", "number": 64,
		"emblem": "gear", "accent": Color("b8d688"), "signature": "DRYDOCK",
		"effect": "Restore 30 armor under a 1 s shield.",
		"story": "A port welder racing on borrowed time. The crew's last tow truck is on the line.",
		"armor": 5, "speed": 1, "handling": 2, "special": 3
	},
	"desert": {
		"chassis": "balanced",
		"name": "SANDSTORM", "driver": "HESSA", "role": "PATHFINDER", "district": "MUTLA", "number": 81,
		"emblem": "sun", "accent": Color("ffdb80"), "signature": "SIROCCO",
		"effect": "Hurl rivals away in a 20 m gust.",
		"story": "A sandstorm trapped her family in Mutla. At twelve, she led them back by touch.",
		"armor": 3, "speed": 4, "handling": 3, "special": 2
	},
	"police": {
		"chassis": "armor",
		"name": "ENFORCER", "driver": "BADER", "role": "ANGLER", "district": "SALMIYA", "number": 5,
		"emblem": "badge", "accent": Color("78caff"), "signature": "WHITEOUT",
		"effect": "Stun exposed rivals within 17 m.",
		"story": "The fastest man on Gulf Road retired to fish. His old crew bet he couldn't win again.",
		"armor": 4, "speed": 3, "handling": 3, "special": 3
	},
	"toxic": {
		"chassis": "speed",
		"name": "SLUDGE", "driver": "NOOR", "role": "CHEMIST", "district": "AHMADI", "number": 39,
		"emblem": "toxic", "accent": Color("baf848"), "signature": "BLACK RAIN",
		"effect": "Drain armor from rivals within 18 m.",
		"story": "The refinery's top chemist drives a car built from waste. The prize funds her next one.",
		"armor": 2, "speed": 3, "handling": 5, "special": 5
	},
}
const STATS := ["armor", "speed", "handling", "special"]


static var ORDER := CARS.keys()
static var _tokens := {}


static func _static_init() -> void:
	ORDER.make_read_only()
	for id in ORDER:
		for finish_name in FINISHES:
			_tokens[wire(id, finish_name)] = [id, finish_name]


## One stable identifier in the existing match_player.car_variant string.
## Finishes convey appearance only. Their selection stays behind local unlocks.
static func wire(id: String, finish_name: String = "FACTORY") -> String:
	if id not in CARS or finish_name not in FINISHES:
		return ""
	if finish_name == "FACTORY":
		return CARS[id].get("factory", id)
	return id + "_" + finish_name.to_lower()


static func valid_wire(token: String) -> bool:
	return token in _tokens


static func from_wire(token: String) -> String:
	return _tokens[token][0] if valid_wire(token) else "hero"


static func wire_finish(token: String) -> String:
	return _tokens[token][1] if valid_wire(token) else "FACTORY"


static func chassis(token: String) -> String:
	return CARS[from_wire(token)].chassis


static func info(variant: String) -> Dictionary:
	return CARS.get(variant, CARS["hero"])


static func pearl_unlocked() -> bool:
	return PASS.rank() >= 2


static func use_pearl() -> bool:
	return pearl_unlocked() and PASS.book().get_value("garage", "pearl", false)


static func choose_pearl(enabled: bool) -> void:
	if pearl_unlocked():
		PASS.book().set_value("garage", "pearl", enabled)
		PASS.save()


static func health_mult(variant: String) -> float:
	return 1.0 + 0.10 * float(int(info(variant).armor) - 3)


static func speed_mult(variant: String) -> float:
	return 1.0 + 0.025 * float(int(info(variant).speed) - 3)


static func use_night(id: String) -> bool:
	return PASS.has_wrap(id) and bool(PASS.record(id, "wrap"))


static func finish(id: String) -> String:
	return "NIGHT" if use_night(id) else ("PEARL" if use_pearl() else "FACTORY")


static func finishes(id: String) -> Array:
	var options := ["FACTORY"]
	if pearl_unlocked():
		options.append("PEARL")
	if PASS.has_wrap(id):
		options.append("NIGHT")
	return options


static func cycle_finish(id: String) -> void:
	var options := finishes(id)
	var chosen: String = options[(options.find(finish(id)) + 1) % options.size()]
	PASS.book().set_value("driver_" + id, "wrap", chosen == "NIGHT")
	PASS.book().set_value("garage", "pearl", chosen == "PEARL")
	PASS.save()


static func paint_driver(visual, id: String) -> void:
	paint_finish(visual, id, finish(id))


## Reusing a turntable or remote car must also remove the previous driver's
## finish. Never gate a different seat's paint on this machine's unlocks.
static func paint_finish(visual, id: String, finish_name: String) -> void:
	if not visual is CarVisual:
		return
	if visual.variant != id or (finish_name == "FACTORY" and (visual.night or visual.pearl)):
		visual.apply_variant(id)
	if finish_name == "NIGHT" and not visual.night:
		visual.set_night(true)
	elif finish_name == "PEARL" and not visual.pearl:
		visual.set_pearl(true)


## Apply the chosen look + small stat modifiers to the player's car. Safe to call repeatedly:
## the base values are stored as metadata the first time.
static func apply(car: RigidBody3D, combatant, variant: String, finish_name: String = "") -> void:
	if car == null:
		return
	car.set_meta("visual_variant", variant)
	var vis = car.get_node_or_null("Visual")
	if vis != null and vis.has_method("apply_variant"):
		vis.apply_variant(variant)
		if not MatchAuthority.current().is_networked():
			paint_finish(vis, variant, finish_name if finish_name else finish(variant))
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

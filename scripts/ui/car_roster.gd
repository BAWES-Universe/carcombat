extends RefCounted
class_name CarRoster

## The six drivable looks (CarVisual.VARIANTS) as a select-screen roster (#32): name, emblem,
## accent colour and 1-5 ratings in the Twisted Metal 2 style (armor / speed / handling / special).
##
## Armor and Speed are real but deliberately small: apply() scales the combatant's max health
## (+/-10% per point from 3) and the car's top speed (+/-2.5% per point). Handling and Special are
## flavour for now — handling numbers live in config/car_tuning.tres and stay untouched so the
## logic_test baselines hold. Tests and tools never call apply(), so they keep the stock car.

const ORDER := ["hero", "raider", "scrap", "desert", "police", "toxic"]

const CARS := {
	"hero":   {"name": "INFERNO",   "emblem": "flame",  "accent": Color(1.0, 0.36, 0.1),
		"armor": 3, "speed": 3, "handling": 3, "special": 4},
	"raider": {"name": "RAIDER",    "emblem": "blades", "accent": Color(0.95, 0.62, 0.1),
		"armor": 2, "speed": 5, "handling": 4, "special": 2},
	"scrap":  {"name": "SCRAPJAW",  "emblem": "gear",   "accent": Color(0.62, 0.72, 0.38),
		"armor": 5, "speed": 1, "handling": 2, "special": 3},
	"desert": {"name": "SANDSTORM", "emblem": "sun",    "accent": Color(0.95, 0.78, 0.42),
		"armor": 3, "speed": 4, "handling": 3, "special": 2},
	"police": {"name": "ENFORCER",  "emblem": "badge",  "accent": Color(0.4, 0.62, 1.0),
		"armor": 4, "speed": 3, "handling": 3, "special": 3},
	"toxic":  {"name": "SLUDGE",    "emblem": "toxic",  "accent": Color(0.6, 0.95, 0.15),
		"armor": 2, "speed": 3, "handling": 5, "special": 5},
}

const STATS := ["armor", "speed", "handling", "special"]


static func info(variant: String) -> Dictionary:
	return CARS.get(variant, CARS["hero"])


static func health_mult(variant: String) -> float:
	return 1.0 + 0.10 * float(int(info(variant).armor) - 3)


static func speed_mult(variant: String) -> float:
	return 1.0 + 0.025 * float(int(info(variant).speed) - 3)


## Apply the chosen look + small stat modifiers to the player's car. Safe to call repeatedly:
## the base values are stored as metadata the first time.
static func apply(car: RigidBody3D, combatant, variant: String) -> void:
	if car == null:
		return
	car.set_meta("visual_variant", variant)
	var vis = car.get_node_or_null("Visual")
	if vis != null and vis.has_method("apply_variant"):
		vis.apply_variant(variant)
	if not car.has_meta("base_max_speed"):
		car.set_meta("base_max_speed", car.max_speed)
	car.max_speed = float(car.get_meta("base_max_speed")) * speed_mult(variant)
	if combatant != null:
		if not combatant.has_meta("base_max_health"):
			combatant.set_meta("base_max_health", combatant.max_health)
		combatant.max_health = float(combatant.get_meta("base_max_health")) * health_mult(variant)
		combatant.health = combatant.max_health

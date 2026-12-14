extends RefCounted

## The same enamel marks at the pad, in the approach callout and in the field guide.
const SHEET := preload("res://assets/ui/supplies.png")
const KINDS := [
	"homing", "power", "freeze", "napalm", "mines", "heat",
	"repair", "shield", "salvage", "special", "mg", "rocket"
]
const TIPS := {
	"homing": "TRACK A RIVAL",
	"power": "HEAVY BLAST",
	"freeze": "1.3 S STUN • MAX 2",
	"napalm": "BURN THEIR ROUTE",
	"mines": "TRAP A CHASER",
	"heat": "BOOST + ROCKETS",
	"repair": "RESTORE ARMOR",
	"shield": "BLOCK DAMAGE",
	"salvage": "BUY UPGRADES",
}


static func draw(ci: CanvasItem, kind: String, at: Vector2, radius: float, alpha := 1.0) -> void:
	var i := KINDS.find(kind)
	if i < 0:
		return
	var cell := Rect2((i % 4) * 256, floori(i / 4.0) * 256, 256, 256)
	var half := Vector2.ONE * radius
	ci.draw_texture_rect_region(SHEET, Rect2(at - half, half * 2), cell, Color(Color.WHITE, alpha))


static func title(kind: String, amount := 0) -> String:
	match kind:
		"salvage":
			return "SALVAGE" + ("  +%d" % amount if amount > 0 else "")
		"special":
			return "SIGNATURE"
		"rocket":
			return "ROCKET"
		"mg":
			return "MACHINE GUN"
		"heat":
			return "HEAT  +%d" % PickupField.KINDS.heat.heat
		"repair":
			return "REPAIR  +%d" % PickupField.KINDS.repair.health
		"shield":
			return "SHIELD  %d S" % PickupField.KINDS.shield.shield
	if SpecialWeapons.is_weapon(kind):
		var weapon: Dictionary = SpecialWeapons.WEAPONS[kind]
		return "%s  ×%d" % [weapon.name, weapon.ammo]
	return kind.to_upper()


## A top-up can grant less than the amount printed on the pad.
static func confirmation(kind: String, driver: Combatant) -> String:
	if kind == "repair" and driver.health >= driver.max_health:
		return "ARMOR FULL"
	if kind == "heat" and driver.car.heat >= driver.car.heat_max:
		return "HEAT FULL"
	return title(kind)

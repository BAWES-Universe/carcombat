extends RefCounted
class_name CarInput

## One input path for every car (multiplayer plan step 2). A CarController asks its source for a
## drive frame each physics tick; a Combatant / SpecialWeapons with `read_player_input` asks it
## for a weapons frame. Sources:
##   LocalCarInput    — keyboard / gamepad (the human at this machine)
##   OverrideCarInput — a dictionary written by the AI brain, tests and capture tools
##   RemoteCarInput   — the last frame received from the network for someone else's car
## The physics and weapon code never read Input directly, so all three drive identical code.

## Neutral drive frame. Keys: throttle/steer/pitch/roll floats, handbrake/nitro/jump bools.
static func neutral_drive() -> Dictionary:
	return {"throttle": 0.0, "steer": 0.0, "handbrake": false, "nitro": false, "jump": false,
		"pitch": 0.0, "roll": 0.0}


## Neutral weapons frame. mg/rocket/special are held states; next/prev are held cycle buttons.
static func neutral_weapons() -> Dictionary:
	return {"mg": false, "rocket": false, "special": false, "special_next": false, "special_prev": false}


## Drive frame for `car` this tick. Missing keys read as neutral. Keyboard sources
## can additionally flag carried_forward to preserve a forward flip without air pitch.
func drive(_car) -> Dictionary:
	return neutral_drive()


## Fired only for an accepted jump off a surface. A local keyboard can distinguish
## carried throttle from fresh pitch. Remote and scripted frames are already resolved.
func on_takeoff() -> void:
	pass


## Weapons frame for the car's Combatant / SpecialWeapons this tick.
func weapons(_car) -> Dictionary:
	return neutral_weapons()


## True when this source belongs to the human at this machine (camera, HUD and hitstop follow it).
func is_local_human() -> bool:
	return false

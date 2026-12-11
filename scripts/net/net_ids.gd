extends RefCounted
class_name NetIds

## Stable network ids (multiplayer plan step 2). Every networked thing gets an id that is the same
## on every machine for the same match, so a message can name it:
##   cars        Combatant.net_id: 1 = local player slot, bots 2.. in GameMode spawn order. Online
##               the server's match_player id ("mp id") replaces it.
##   pads        the map's pad_id string (MapDef pads, e.g. "power_1"); same ids the server uses.
##   projectiles Projectile/SpecialOrdnance.net_id = shooter net_id * SHOT_SPAN + shot_id, where
##               shot_id is the shooter's own counter (the server's per-shooter u32 `shot_id`).
## The registry maps ids back to nodes; entries for freed nodes are dropped on lookup.

const SHOT_SPAN := 1_000_000

static var _nodes := {}


static func projectile_id(shooter_net_id: int, shot_id: int) -> int:
	return shooter_net_id * SHOT_SPAN + shot_id


static func shooter_of(projectile_net_id: int) -> int:
	return projectile_net_id / SHOT_SPAN


static func register(id, node: Object) -> void:
	_nodes[id] = weakref(node)


static func unregister(id) -> void:
	_nodes.erase(id)


static func lookup(id) -> Object:
	var w = _nodes.get(id)
	if w == null:
		return null
	var o = w.get_ref()
	if o == null:
		_nodes.erase(id)
	return o


static func clear() -> void:
	_nodes.clear()

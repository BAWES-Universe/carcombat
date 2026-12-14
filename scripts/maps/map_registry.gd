extends RefCounted
class_name MapRegistry

## The list of maps and how to load one (#33).
##
## Menu / front-end API (map select screen):
##   MapRegistry.list() -> Array[MapDef]        every map, in menu order (id, display_name,
##                                              description, thumbnail, modes, ...)
##   MapRegistry.ids() -> PackedStringArray
##   MapRegistry.get_def(id) -> MapDef           null for an unknown id
##   MapRegistry.select(id) -> bool               remember the choice; the next main.tscn load uses it
##   MapRegistry.maps_for_mode(mode_id) -> Array[MapDef]
## Choosing the map for a run, first match wins:
##   main.game_options["map"]  >  CLI user arg `-- --map=<id>`  >  select(id)  >  DEFAULT_ID
## Runtime:
##   MapRegistry.load_map(id, parent) -> Node3D  builds geometry, bounds wall and id'd markers
##   MapRegistry.current / MapRegistry.active()  the loaded MapDef (game mode, bots, pickups read it)

const DEFAULT_ID := "junkyard"
## Each entry maps to res://scripts/maps/<id>_map.gd in menu order.
## Only allow these IDs when loading scripts, including network requests.
const MAPS := [
	"junkyard", "canyon", "flare_field", "corniche", "desal", "furnace",
	"shuwaikh", "souq", "mutla", "safat", "wafra", "jal",
]

static var current: MapDef = null
static var selected_id := ""
static var _defs: Array = []
static var _by_id: Dictionary = {}


static func list() -> Array:
	if _defs.is_empty():
		for id in MAPS:
			_defs.append(get_def(id))
	return _defs


static func ids() -> PackedStringArray:
	return PackedStringArray(MAPS)


## Loading terrain for a joined room or replay used to pull in the art,
## geometry scripts and dependencies of all eleven other arenas. Share
## the instance with list() so mode additions and resource identity persist.
static func get_def(map_id: String) -> MapDef:
	if _by_id.has(map_id):
		return _by_id[map_id]
	if not has(map_id):
		return null
	var d: MapDef = load("res://scripts/maps/%s_map.gd" % map_id).new()
	if d.supports("deathmatch"):
		d.modes.append_array(PackedStringArray(["bounty", "clash", "royale"]))
	if d.id in preload("res://scripts/game/rush_records.gd").COURSES:
		d.modes.append("rush")
	_by_id[map_id] = d
	return d


static func has(map_id: String) -> bool:
	return map_id in MAPS


static func select(map_id: String) -> bool:
	if not has(map_id):
		return false
	selected_id = map_id
	return true


static func maps_for_mode(mode_id: String) -> Array:
	return list().filter(func(d): return d.supports(mode_id))


## The map in play, or the default one for code that runs without a loaded map (unit tools).
static func active() -> MapDef:
	return current if current != null else get_def(DEFAULT_ID)


## Which map this run should load (see the header for the order).
static func requested_id(options = null) -> String:
	if options is Dictionary and options.has("map") and has(String(options.map)):
		return String(options.map)
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--map="):
			var v := a.substr(6)
			if has(v):
				return v
			push_warning("unknown map '%s', using %s (maps: %s)" % [v, DEFAULT_ID, ", ".join(ids())])
	if not selected_id.is_empty():
		return selected_id
	return DEFAULT_ID


## Build map `map_id` under `parent`: geometry, containment wall, and a "Markers" node with one
## Marker3D per spawn / pad / waypoint / zone, named by its stable id and grouped
## (map_spawn + its spawn group, map_pad, map_waypoint, map_zone). Sets `current`.
static func load_map(map_id: String, parent: Node3D) -> Node3D:
	var def := get_def(map_id)
	if def == null:
		push_error("unknown map '%s'" % map_id)
		def = get_def(DEFAULT_ID)
	current = def
	ArenaBounds.configure(def.bounds_radius, def.kill_floor_y)
	var world := Node3D.new()
	world.name = def.world_node_name
	world.set_meta("map_id", def.id)
	parent.add_child(world)
	def.build(world)
	if parent.has_node("Sun"):
		var air := preload("res://scripts/world/airborne.gd").new()
		var opts = parent.get("game_options")
		var weather: String = opts.get("weather", "auto") if opts is Dictionary else "auto"
		air.setup(def.id, parent.get_node("Sun"), weather, def.bounds_radius, world)
		world.add_child(air)
	if not def.env.get("enclosed", false):
		ArenaBounds.build(world)
	_markers(def, world)
	print("MAP_LOADED id=", def.id, " spawns=", def.spawns.size(), " pads=", def.pads.size(),
		" waypoints=", def.waypoints.size(), " zones=", def.zones.size())
	return world


static func _markers(def: MapDef, world: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Markers"
	world.add_child(root)
	for s in def.spawns:
		var m := _marker(root, s.id, s.pos, ["map_spawn", "map_spawn_" + String(s.get("group", MapDef.GROUP_FFA))])
		m.set_meta("group", s.get("group", MapDef.GROUP_FFA))
	for p in def.pads:
		_marker(root, p.id, p.pos, ["map_pad"]).set_meta("kind", p.kind)
	for w in def.waypoints:
		_marker(root, w.id, w.pos, ["map_waypoint"])
	for k in def.zones:
		var m := _marker(root, k, def.zones[k].pos, ["map_zone"])
		for key in def.zones[k]:
			if key != "pos":
				m.set_meta(key, def.zones[k][key])


static func _marker(root: Node3D, mid: String, pos: Vector3, groups: Array) -> Marker3D:
	var m := Marker3D.new()
	m.name = mid
	m.position = pos
	for g in groups:
		m.add_to_group(g)
	root.add_child(m)
	return m


## Environment + lights for a map (defaults = the original desert-dusk look of main.gd).
static func build_environment(def: MapDef, parent: Node3D) -> WorldEnvironment:
	var e: Dictionary = def.env
	var sky := Sky.new()
	var hdri_path: String = e.get("hdri", "res://assets/hdri/sunset_puresky_2k.hdr")
	var lighting := preload("res://scripts/world/gulf_light.gd")
	if def.id in lighting.PROFILES:
		sky.sky_material = lighting.sky_material(def.id)
		sky.radiance_size = Sky.RADIANCE_SIZE_128
	elif e.has("sky_shader"):
		var mat := ShaderMaterial.new()
		mat.shader = e.sky_shader
		sky.sky_material = mat
	elif not hdri_path.is_empty() and ResourceLoader.exists(hdri_path):
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = load(hdri_path)
		pano.energy_multiplier = e.get("sky_energy", 1.0)
		sky.sky_material = pano
		sky.radiance_size = Sky.RADIANCE_SIZE_256
	else:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = e.get("sky_top", Color(0.16, 0.29, 0.52))
		sky_mat.sky_horizon_color = e.get("sky_horizon", Color(0.62, 0.55, 0.44))
		sky_mat.ground_horizon_color = e.get("sky_horizon", Color(0.62, 0.55, 0.44))
		sky_mat.ground_bottom_color = e.get("ground_bottom", Color(0.2, 0.17, 0.13))
		sky_mat.sun_angle_max = 30.0
		sky_mat.energy_multiplier = e.get("sky_energy", 1.0)
		sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = e.get("ambient", 0.45)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 4.0
	env.fog_enabled = true
	env.fog_light_color = e.get("fog_color", Color(0.78, 0.62, 0.44))
	env.fog_light_energy = e.get("fog_energy", 0.9)
	env.fog_density = e.get("fog_density", 0.0018)
	env.fog_sky_affect = e.get("fog_sky_affect", 0.25)
	env.fog_sun_scatter = 0.35
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.05
	env.ssao_enabled = true

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = e.get("sun_rot", Vector3(-7.0, 258.0, 0.0))
	sun.light_color = e.get("sun_color", Color(1.0, 0.88, 0.70))
	sun.light_energy = e.get("sun_energy", 2.4)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	parent.add_child(sun)

	# Bounce/fill: cheap second light, no shadows, lifts the faces the sun misses.
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.rotation_degrees = e.get("fill_rot", Vector3(-25.0, 70.0, 0.0))
	fill.light_color = e.get("fill_color", Color(0.62, 0.68, 0.85))
	fill.light_energy = e.get("fill_energy", 0.45)
	fill.shadow_enabled = false
	parent.add_child(fill)
	lighting.light(def.id, env, sun, fill)
	return we

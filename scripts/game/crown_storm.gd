extends Node3D
## Single presentation of Dust Crown for both authorities. No gameplay effects
## happen here. Online time and all eliminations come from SpacetimeDB.
const RULES := preload("res://scripts/game/storm_rules.gd")
const FRONT := preload("res://scripts/shaders/shamal.gdshader")
const OVERLAY := preload("res://scripts/ui/storm_instruments.gd")

var game
var frontier := false
var supply := {}
var run_left := 0
var _runs: Array[String] = []
var _window := -1
var times := RULES.TIMES
var radii := RULES.RADII
var duration := RULES.DURATION
var center := Vector2.ZERO
var radius := 0.0
var exposed := false
var closing := false
var watching
var watching_guest
var _guest_dead_time := 0.0
var age := 0.0
var stage := 0
var next_center := Vector2.ZERO
var next_radius := 0.0
var remaining := 0.0
var _dead_time := 0.0
var _wall: MeshInstance3D
var _material: ShaderMaterial
var _layer: CanvasLayer


func _init(owner_game) -> void:
	game = owner_game
	name = "Shamal"
	frontier = RULES.is_frontier(game.map.id)
	if frontier:
		times = RULES.FRONTIER_TIMES
		radii = RULES.FRONTIER_RADII
		duration = RULES.FRONTIER_DURATION
	reset()


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var column := CylinderMesh.new()
	column.cap_top = false
	column.cap_bottom = false
	column.height = 76
	column.top_radius = 1
	column.bottom_radius = 1
	column.radial_segments = 1024 if frontier else 144
	column.rings = 1
	_wall = MeshInstance3D.new()
	_wall.mesh = column
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wall.ignore_occlusion_culling = true
	_material = ShaderMaterial.new()
	_material.shader = FRONT
	var noise := FastNoiseLite.new()
	noise.seed = 965
	noise.frequency = 0.023
	noise.fractal_octaves = 4
	var image := noise.get_seamless_image(256, 256)
	image.generate_mipmaps()
	_material.set_shader_parameter("noise_map", ImageTexture.create_from_image(image))
	_wall.material_override = _material
	if frontier:
		_follow_terrain()
	_wall.visible = false
	add_child(_wall)
	_layer = CanvasLayer.new()
	_layer.layer = 8
	_layer.visible = false
	add_child(_layer)
	if game is OnlineMode and game.couch_session:
		# The online split HUD owns the storm clock and both danger strips.
		for i in 2:
			_layer.add_child(preload("res://scripts/ui/frontier_chart.gd").new(self, game, i, true))
	else:
		_layer.add_child(OVERLAY.new(self))


## A world-height cylinder vanished inside the old bluffs. Displace the
## ribbon at its vertices from the actual collision grid, even when both
## seats view opposite sides of a ridge. One static texture, no CPU rescan.
func _follow_terrain() -> void:
	var body := game.main.get_node_or_null(game.map.world_node_name + "/Ground") as StaticBody3D
	if not body or not body.get_child_count():
		return
	var ground := body.get_child(0) as CollisionShape3D
	var map := ground.shape as HeightMapShape3D
	var data := Image.create_from_data(map.map_width, map.map_depth, false,
		Image.FORMAT_RF, map.map_data.to_byte_array())
	_material.set_shader_parameter("relief", ImageTexture.create_from_image(data))
	_material.set_shader_parameter("grid", Vector2(map.map_width * ground.scale.x, ground.scale.y))
	# The shader can lift the wall well past the original mesh bounds.
	_wall.custom_aabb = AABB(Vector3(-1, -60, -1), Vector3(2, 230, 2))


func reset() -> void:
	_runs.clear()
	_window = -1
	supply = {}
	if game.pickups:
		game.pickups.supply_run("", 0, null)
	center = Vector2.ZERO
	radius = game.map.bounds_radius
	next_radius = radius * radii[2]
	next_center = RULES.eye(_seed(), radius, next_radius, game.map.id)
	age = 0.0
	stage = 0
	exposed = false
	closing = false
	watching = null
	watching_guest = null
	_guest_dead_time = 0.0
	_dead_time = 0.0
	if game.cam != null:
		game.cam.target = game.player_car


func _seed() -> int:
	return game.match_seed + maxi(0, game.round_index - 1)


func _process(delta: float) -> void:
	var live: bool = game.state == GameMode.PLAYING
	if _layer:
		_layer.visible = live or game.state == GameMode.COUNTDOWN
		_wall.visible = live
	if not live:
		if game.state != GameMode.ENDED and (_dead_time > 0.0 or age > 0.0):
			reset()
		return
	var outer: float = game.map.bounds_radius
	var seconds_per_unit: float = maxf(1.0, game.round_time) / duration
	age = clampf(duration - game.time_left / seconds_per_unit, 0.0, duration)
	stage = RULES.stage(age, frontier)
	if frontier and game.pickups:
		_supply_window(seconds_per_unit)
	radius = outer * RULES.fraction(age, frontier)
	center = RULES.eye(_seed(), outer, radius, game.map.id)
	closing = radii[stage + 1] < radii[stage]
	remaining = (times[stage + 1] - age) * seconds_per_unit
	next_radius = radii[stage + (1 if closing else 2)] * outer
	next_center = RULES.eye(_seed(), outer, next_radius, game.map.id)
	exposed = game.player.alive and distance_outside(game.player_car.global_position) > 0.0
	if _wall:
		_wall.position = Vector3(center.x, 21, center.y)
		_wall.scale = Vector3(maxf(radius, 0.01), 1, maxf(radius, 0.01))
		_material.set_shader_parameter("elapsed", game.flow.time_in_state)
		_material.set_shader_parameter("pressure", 0.25 if not closing else 1.0)
		_material.set_shader_parameter("edge_size", radius)
	if game is OnlineMode and game.couch_session and not game.seats[1].alive:
		_guest_dead_time += delta
		if _guest_dead_time > 1.35 and (not is_instance_valid(watching_guest) or not watching_guest.alive):
			switch_view(1, 1)
	elif watching_guest != null:
		watching_guest = null
		game.cameras[1].target = game.seats[1].car
		game.cameras[1].snap_to_target()
		_guest_dead_time = 0.0
	if not game.player.alive:
		_dead_time += delta
		if _dead_time > 1.35 and (not is_instance_valid(watching) or not watching.alive):
			switch_view(1)
	elif watching != null:
		# Covers a reconnect where the server restored a living seat.
		watching = null
		game.cam.target = game.player_car
		game.cam.snap_to_target()
		_dead_time = 0.0


func _supply_window(seconds_per_unit: float) -> void:
	var phase := RULES.run_index(age)
	if phase != _window:
		_window = phase
		if _runs.is_empty():
			_runs = RULES.supplies(game.map, _seed())
		supply = {}
		if phase < 0:
			game.pickups.supply_run("", 0, null)
		else:
			var left: float = (RULES.WINDOWS[phase].y - age) * seconds_per_unit
			game.pickups.supply_run(_runs[phase], left, game.salvage)
	if phase >= 0:
		run_left = ceili((RULES.WINDOWS[phase].y - age) * seconds_per_unit)
		var pad: Dictionary = game.pickups.slot_by_id(_runs[phase])
		supply = pad if pad.get("ready", false) else {}


func _unhandled_input(event: InputEvent) -> void:
	if (
		game.state != GameMode.PLAYING
		or (game.player.alive and not (game is OnlineMode and game.couch_session))
		or not event.is_pressed()
		or event.is_echo()
	):
		return
	if event is InputEventJoypadMotion:
		return
	var pause = game.main.get_node_or_null("MatchMenu")
	if pause and pause.visible:
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		var index := 0
		if game is OnlineMode and game.couch_session:
			if game.seats[1].car.input_source.accepts(event):
				index = 1
			elif not game.seats[0].car.input_source.accepts(event):
				return
			if game.seats[index].alive:
				return
		switch_view(-1 if event.is_action_pressed("ui_left") else 1, index)
		get_viewport().set_input_as_handled()


func switch_view(direction: int, seat := 0) -> void:
	var seats := survivors()
	if game.mode_id() == "duos":
		# Do not let an eliminated player scout opponents for a living ally.
		var owner_car = game.player if seat == 0 else game.seats[1]
		var ally = preload("res://scripts/game/duos.gd").partner(game, owner_car)
		if ally and ally.alive:
			seats = [ally]
	if seats.is_empty() or not game.cam:
		return
	var current = watching if seat == 0 else watching_guest
	var camera = game.cam if seat == 0 else game.cameras[1]
	var i := seats.find(current) if is_instance_valid(current) else -1
	var next = seats[posmod(i + direction, seats.size())] if i >= 0 else seats[0 if direction > 0 else -1]
	if seat == 0:
		watching = next
	else:
		watching_guest = next
	camera.target = next.car
	camera.end_kill_cam(false)
	camera.snap_to_target()


func survivors() -> Array:
	return game.combatants.filter(func(c): return is_instance_valid(c) and c.alive)


func distance_outside(point: Vector3) -> float:
	return RULES.flat(point).distance_to(center) - radius


## Offline tactics. Estimate exposure using the same information as the player.
## Good drivers turn early, aggressive drivers take more risks around the edge.
func safe_goal(pos: Vector3, goal: Vector3, velocity: Vector3, aggression: float) -> Vector3:
	var foresight := clampf(1.8 - aggression, 0.4, 1.1)
	var margin := minf(0.28 * radius, 4.0 + 5.0 * foresight)
	var inside := radius - margin
	var here := RULES.flat(pos)
	if (
		here.distance_to(center) > inside
		or (here + RULES.flat(velocity) * foresight).distance_to(center) > radius
	):
		return Vector3(center.x, 0.0, center.y)
	var offset := RULES.flat(goal) - center
	if offset.length() <= inside:
		return goal
	# Don't follow a fleeing enemy out into the dust or camp an exposed roof.
	var intercept := center + offset.limit_length(inside * 0.8)
	return Vector3(intercept.x, 0.0, intercept.y)


func loot_for(c, target: Dictionary, dist: float, aggression: float) -> Dictionary:
	var pos: Vector3 = c.car.global_position
	var pick := target
	if not pick.is_empty() and distance_outside(pick.position) > -4:
		pick = {}
	# Repairs beat salvage. Otherwise risk a short diversion for a free upgrade.
	if not pick.is_empty() and (pick.kind == "repair" or pick.kind == "power"):
		return pick
	if not supply.is_empty() and dist > 90 and c.health > c.max_health * 0.5 and aggression > 0.9:
		if pos.distance_to(supply.position) < minf(500.0, run_left * 14.0):
			return supply
	var detour := minf(31.0, dist * 0.72 / aggression)
	for drop in game.salvage.drops.values():
		var d := pos.distance_to(drop.pos)
		if d < detour and distance_outside(drop.pos) < -6:
			detour = d
			pick = {"position": drop.pos}
	return pick

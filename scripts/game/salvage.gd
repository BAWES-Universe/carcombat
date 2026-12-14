extends Node3D
class_name SalvageField

## One spinning brass nut per wreck. Offline the authority creates/retires drops here.
## OnlineMode already manages its own drops from the server rows.
const STATS := OnlineUpgrades.STATS
const ICONS := ["armor", "speed", "mg"]
const GOLD := Color("ffcf42")
const MAX_LEVEL := OnlineUpgrades.MAX_LEVEL

var game
var drops := {}
var _next_id := 0
var _time := 0.0
var bay: OnlineUpgrades
var guest_bay: OnlineUpgrades
static var _mesh: ArrayMesh


static func cost(level: int) -> int:
	return OnlineUpgrades.cost(level)


func _ready() -> void:
	if game.get("seats") is Array and game.seats.size() == 2:
		bay = _seat_bay(0)
		guest_bay = _seat_bay(1)
		return
	bay = OnlineUpgrades.new(null)
	bay.field = self
	bay.hide()
	add_child(bay)


func _seat_bay(i: int) -> OnlineUpgrades:
	var panel := preload("res://scripts/ui/online_seat_upgrades.gd").new(null)
	panel.field = self
	panel.driver = game.seats[i]
	panel.seat_index = i
	panel.hide()
	game.add_child(panel)
	return panel


func reset() -> void:
	for id in drops.keys():
		remove_drop(id)
	for c in game.combatants:
		c.salvage = 0
		c.set_upgrades(0, 0, 0)


func add_drop(pos: Vector3, amount := 2, id := 0) -> void:
	if id == 0:
		_next_id += 1
		id = _next_id
	if drops.has(id):
		return
	var nut := make_drop(amount)
	nut.position = pos + Vector3.UP
	add_child(nut)
	drops[id] = {"node": nut, "pos": pos, "amount": amount, "retry": 0.0}


## Identical wreck loot on both authorities. The prompt reads the actual
## drop value from the server row or the local field, never a predicted award.
static func make_drop(amount: int) -> MeshInstance3D:
	if not _mesh:
		_mesh = _make_nut()
	var nut := MeshInstance3D.new()
	nut.mesh = _mesh
	nut.visibility_range_end = 150.0
	nut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nut.add_to_group("salvage_pickup")
	nut.set_meta("amount", amount)
	return nut


## Roll about the bore instead of turning edge-on into a narrow gold dash.
## The small tilt catches the bevel without hiding the opening.
static func pose_drop(nut: Node3D, height: float, t: float, camera: Camera3D = null) -> void:
	if not camera:
		camera = nut.get_viewport().get_camera_3d()
	if not camera:
		return
	var to_eye := camera.global_position - nut.global_position
	if to_eye.length_squared() > 150.0 * 150.0:
		return
	nut.position.y = height + 1.12 + sin(t * 3.0) * 0.16
	var face := camera.global_basis
	if Vector2(to_eye.x, to_eye.z).length_squared() > 0.01:
		face = Basis.looking_at(to_eye)
	nut.global_basis = face * Basis(Vector3.UP, sin(t * 2.6) * 0.38) * Basis(Vector3.BACK, t * 0.86)


func remove_drop(id: int) -> void:
	if drops.has(id):
		drops[id].node.queue_free()
		drops.erase(id)


func _show_bay(c: Combatant) -> bool:
	return game.state == GameMode.PLAYING and (game.storm == null or c.alive) and (
		c.salvage > 0 or c.upgrades.values().max() > 0
	)


func _physics_process(delta: float) -> void:
	bay.visible = _show_bay(game.player)
	if guest_bay:
		guest_bay.visible = _show_bay(guest_bay.driver)
	if game.state != GameMode.PLAYING:
		return
	_time += delta
	var authority := MatchAuthority.current()
	for id in drops.keys():
		var drop: Dictionary = drops[id]
		var camera: Camera3D
		if guest_bay:
			# No root camera in split-screen. Face the closest seat.
			camera = game.cameras[0]
			var other: Camera3D = game.cameras[1]
			if other.global_position.distance_squared_to(drop.pos) < camera.global_position.distance_squared_to(drop.pos):
				camera = other
		pose_drop(drop.node, drop.pos.y, _time + float(id) * 0.31, camera)
		if _time < drop.retry:
			continue
		for c in game.combatants:
			if c.alive and not c.ceasefire and c.car.global_position.distance_to(drop.pos) < 4.0:
				drop.retry = _time + 0.45
				authority.collect_salvage(self, id, c)
				break


func apply_collection(id: int, c) -> void:
	if not drops.has(id) or not c.alive or c.ceasefire:
		return
	set_balance(c, c.salvage + drops[id].amount)
	remove_drop(id)
	if not c.is_player:
		# Rotate spending priorities across the roster. Never consume the match RNG.
		for i in 3:
			var stat: String = STATS[(i + c.net_id) % 3]
			if can_buy(c, stat):
				MatchAuthority.current().buy_upgrade(self, c, stat)
				break


func set_balance(c, value: int) -> void:
	if c.is_player and value > c.salvage:
		AudioDirector.play_sfx("pickup_power", c.car.global_position)
	c.salvage = value


func can_buy(c, stat: String) -> bool:
	return (
		game.state == GameMode.PLAYING
		and c.alive
		and stat in STATS
		and (c.upgrades[stat] < MAX_LEVEL and c.salvage >= cost(c.upgrades[stat]))
	)


func apply_purchase(c, stat: String) -> void:
	if not can_buy(c, stat):
		return
	set_balance(c, c.salvage - cost(c.upgrades[stat]))
	var levels: Dictionary = c.upgrades.duplicate()
	levels[stat] += 1
	apply_levels(c, levels.armor, levels.speed, levels.firepower)


func apply_levels(c, armor: int, speed: int, firepower: int) -> void:
	if c.is_player and game.state == GameMode.PLAYING:
		var levels := [armor, speed, firepower]
		for i in 3:
			if levels[i] > c.upgrades[STATS[i]]:
				AudioDirector.play_sfx("pickup", c.car.global_position, 2.0, 1.35)
				var value: int = OnlineUpgrades.GAINS[i] * levels[i]
				var label := "%s  +%d%%" % [OnlineUpgrades.NAMES[i], value]
				if guest_bay:
					game.hud.note("%s   /   %s" % [c.display_name, label])
				else:
					game.hud.flash_message(label, GOLD, 0.85, "", ICONS[i])
	c.set_upgrades(armor, speed, firepower)


## Chunky hexagonal nut with a bevel and dark bore, luminous enough to read in shadow.
static func _make_nut() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [
		Vector2(0.38, -0.24),
		Vector2(0.79, -0.24),
		Vector2(0.91, -0.13),
		Vector2(0.91, 0.13),
		Vector2(0.79, 0.24),
		Vector2(0.38, 0.24)
	]
	for i in 6:
		var a := Vector3.RIGHT.rotated(Vector3.BACK, i * TAU / 6)
		var b := Vector3.RIGHT.rotated(Vector3.BACK, (i + 1) * TAU / 6)
		for j in profile.size():
			st.set_color(Color("594035") if j == 0 else Color.WHITE)
			var p: Vector2 = profile[j - 1]
			var q: Vector2 = profile[j]
			var n := (a + b).normalized() * (q.y - p.y) + Vector3.FORWARD * (q.x - p.x)
			ArenaMesh._quad(
				st,
				a * p.x + Vector3.BACK * p.y,
				b * p.x + Vector3.BACK * p.y,
				b * q.x + Vector3.BACK * q.y,
				a * q.x + Vector3.BACK * q.y,
				n
			)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GOLD
	mat.vertex_color_use_as_albedo = true
	mat.emission_enabled = true
	mat.emission = Color("ff9f0a")
	mat.emission_energy_multiplier = 0.34
	mat.metallic = 0.54
	mat.roughness = 0.24
	st.set_material(mat)
	return st.commit()

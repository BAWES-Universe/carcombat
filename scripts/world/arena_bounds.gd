extends RefCounted
class_name ArenaBounds

## Arena containment: a closed ring of low concrete wall segments with tall invisible colliders, so
## no car (player, bot, or a rocket-launched wreck) can leave the fight. The ring sits outside the
## container ring (r≈56) to leave a run-off loop and room for the z=-52 kicker's landing.

const RADIUS := 98.0
const SEGMENTS := 52
const WALL_HEIGHT := 1.1
const COLLIDER_HEIGHT := 14.0
const THICKNESS := 1.2
## Cars are pulled back in if they ever end up past this (tunnelling, explosions): last resort.
const HARD_LIMIT := RADIUS + 6.0
## Spawns stay inside the container ring, clear of the walls.
const SPAWN_MIN_R := 14.0
const SPAWN_MAX_R := 46.0

## Live values for the loaded map (#33). RADIUS stays the Junkyard default for old callers;
## gameplay code reads `radius` / `kill_y`, which MapRegistry.load_map sets via configure().
static var radius := RADIUS
static var kill_y := -5.0


static func configure(p_radius: float, p_kill_y: float = -5.0) -> void:
	radius = p_radius
	kill_y = p_kill_y


static func build(parent: Node3D) -> Node3D:
	var root := StaticBody3D.new()
	root.name = "ArenaBounds"
	root.collision_layer = 1
	parent.add_child(root)

	var concrete := StandardMaterial3D.new()
	var tex := "res://assets/textures/concrete/diffuse.jpg"
	if ResourceLoader.exists(tex):
		concrete.albedo_texture = load(tex)
		concrete.uv1_triplanar = true
		concrete.uv1_scale = Vector3(0.5, 0.5, 0.5)
	concrete.albedo_color = Color(0.82, 0.78, 0.70)
	concrete.roughness = 0.95

	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(0.95, 0.55, 0.08)
	stripe.emission_enabled = true
	stripe.emission = Color(0.9, 0.42, 0.05)
	stripe.emission_energy_multiplier = 0.35
	stripe.roughness = 0.6

	# Chord length of each segment plus a little overlap so there are no gaps at the joints.
	var seg_len := 2.0 * radius * sin(PI / SEGMENTS) + 0.6
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(THICKNESS, WALL_HEIGHT, seg_len)
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(THICKNESS + 0.04, 0.16, seg_len)
	var col := BoxShape3D.new()
	col.size = Vector3(THICKNESS, COLLIDER_HEIGHT, seg_len)

	# The physical barrier is still 52 independent shapes. All faces and
	# reflectors share two batches, even in the forward renderer.
	var walls := _batch(root, wall_mesh, concrete)
	var strips := _batch(root, stripe_mesh, stripe)
	strips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in SEGMENTS:
		var a := TAU * (float(i) + 0.5) / float(SEGMENTS)
		var pos := Vector3(cos(a) * radius, 0.0, sin(a) * radius)
		var xf := Transform3D(Basis(Vector3.UP, -a), pos)

		var cs := CollisionShape3D.new()
		cs.shape = col
		cs.transform = xf.translated_local(Vector3(0.0, COLLIDER_HEIGHT * 0.5 - 0.5, 0.0))
		root.add_child(cs)

		walls.multimesh.set_instance_transform(i, xf.translated_local(Vector3.UP * WALL_HEIGHT * 0.5))
		strips.multimesh.set_instance_transform(i, xf.translated_local(Vector3.UP * (WALL_HEIGHT - 0.08)))
	return root


static func _batch(root: Node3D, mesh: Mesh, mat: Material) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = SEGMENTS
	node.material_override = mat
	root.add_child(node)
	return node


## True when a point is inside the playable arena (XZ distance from the centre).
static func contains(p: Vector3) -> bool:
	return Vector2(p.x, p.z).length() < radius - THICKNESS * 0.5


## Safety net for anything that tunnels through: put it back inside, facing the centre.
static func clamp_body(body: RigidBody3D) -> bool:
	var p := body.global_position
	var flat := Vector2(p.x, p.z)
	if flat.length() < radius + 6.0 and p.y > kill_y:
		return false
	var dir := flat.normalized() if flat.length() > 0.1 else Vector2(0, 1)
	var back := dir * (radius - 8.0)
	var yaw := atan2(dir.x, dir.y)  # -Z forward faces the centre
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(back.x, 1.5, back.y))
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	return true

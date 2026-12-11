extends Node3D
class_name TireFX

## Tire smoke / dust emitters parented to the car. Purely visual feedback for drifting and speed
## so the driver can feel the slide without audio.

const SMOKE_TEX_SIZE := 64

var _rear: Array[GPUParticles3D] = []
var _dust: GPUParticles3D
var _peak_scale := 0.0
var _last_sand := true


func _surface_is_sand() -> bool:
	var car = get_parent()
	if car == null or not ("_wheels" in car):
		return true
	var rays: Array = car._wheels
	if rays.size() > 2 and rays[2].is_colliding():
		var c = rays[2].get_collider()
		return c != null and String(c.name) == "Ground"
	return true


static func _soft_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = SMOKE_TEX_SIZE
	tex.height = SMOKE_TEX_SIZE
	return tex


func build(rear_offsets: Array) -> void:
	var tex := _soft_texture()

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)

	for offset in rear_offsets:
		var p := GPUParticles3D.new()
		p.position = offset
		p.amount = 40
		p.lifetime = 0.95
		p.explosiveness = 0.0
		p.randomness = 0.35
		p.emitting = false

		var mat := ParticleProcessMaterial.new()
		mat.direction = Vector3(0, 1, 0)
		mat.spread = 42.0
		mat.initial_velocity_min = 0.6
		mat.initial_velocity_max = 2.4
		mat.gravity = Vector3(0, 1.1, 0)
		mat.damping_min = 1.2
		mat.damping_max = 2.4
		mat.scale_min = 0.12
		mat.scale_max = 0.26
		mat.scale_curve = _grow_curve()
		mat.color = Color(0.80, 0.72, 0.58, 0.26)
		p.process_material = mat

		var draw := StandardMaterial3D.new()
		draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		draw.vertex_color_use_as_albedo = true
		draw.albedo_texture = tex
		draw.no_depth_test = false
		var mesh := QuadMesh.new()
		mesh.size = Vector2(1.0, 1.0)
		mesh.material = draw
		p.draw_pass_1 = mesh

		add_child(p)
		_rear.append(p)

	# Faint dust trail kicked up at speed, even when not drifting.
	_dust = GPUParticles3D.new()
	_dust.position = Vector3(0.0, 0.35, 1.9)
	_dust.amount = 40
	_dust.lifetime = 1.8
	_dust.emitting = false
	var dmat := ParticleProcessMaterial.new()
	dmat.direction = Vector3(0, 1, 1)
	dmat.spread = 30.0
	dmat.initial_velocity_min = 1.0
	dmat.initial_velocity_max = 3.5
	dmat.gravity = Vector3(0, 0.35, 0)
	dmat.damping_min = 1.6
	dmat.damping_max = 3.0
	dmat.scale_min = 0.3
	dmat.scale_max = 0.6
	dmat.scale_curve = _grow_curve()
	dmat.color = Color(0.74, 0.64, 0.48, 0.14)
	_dust.process_material = dmat
	var ddraw := StandardMaterial3D.new()
	ddraw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ddraw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ddraw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	ddraw.vertex_color_use_as_albedo = true
	ddraw.albedo_texture = tex
	var dmesh := QuadMesh.new()
	dmesh.size = Vector2(1.4, 1.4)
	dmesh.material = ddraw
	_dust.draw_pass_1 = dmesh
	add_child(_dust)


func _grow_curve() -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.4))
	c.add_point(Vector2(1.0, 1.8))
	var t := CurveTexture.new()
	t.curve = c
	return t


func update(state: Dictionary) -> void:
	var drift: bool = state.get("drifting", false)
	var slip: float = state.get("slip", 0.0)
	var speed: float = state.get("speed_kmh", 0.0)
	# Surface-aware tint (issue #6): warm dust on sand, grey tyre smoke on concrete/props.
	var sand := _surface_is_sand()
	if sand != _last_sand:
		_last_sand = sand
		var col := Color(0.80, 0.68, 0.50, 0.30) if sand else Color(0.62, 0.62, 0.64, 0.34)
		for p in _rear:
			(p.process_material as ParticleProcessMaterial).color = col
	for p in _rear:
		p.emitting = drift
	if _dust:
		_dust.emitting = speed > 95.0

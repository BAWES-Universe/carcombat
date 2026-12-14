extends Node3D
class_name TireFX

## Tire smoke / dust emitters parented to the car. Purely visual feedback for drifting and speed
## so the driver can feel the slide without audio.

const FX := preload("res://scripts/fx/combat_fx.gd")

var _rear: Array[GPUParticles3D] = []
var _dust: GPUParticles3D
var _peak_scale := 0.0
var _last_sand := true
var _paved := false


func _ready() -> void:
	if DisplayServer.get_name() != "headless" and get_parent() is CarController:
		var afterburn := preload("res://scripts/fx/afterburn.gd").new()
		afterburn.setup(get_parent())
		add_child(afterburn)


func _surface_is_sand() -> bool:
	if _paved:
		return false
	var car = get_parent()
	if car == null or not ("_wheels" in car):
		return true
	var rays: Array = car._wheels
	if rays.size() > 2 and rays[2].is_colliding():
		var c = rays[2].get_collider()
		return c != null and String(c.name) == "Ground"
	return true


func build(rear_offsets: Array) -> void:
	_paved = MapRegistry.active().id in ["furnace", "desal", "corniche"]
	var cloud := FX.cloud_mat()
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

		var mesh := QuadMesh.new()
		mesh.size = Vector2(1.47, 1.47)
		mesh.material = cloud
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var dmesh := QuadMesh.new()
	dmesh.size = Vector2(1.95, 1.95)
	dmesh.material = cloud
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.draw_pass_1 = dmesh
	add_child(_dust)


func _grow_curve() -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.4))
	c.add_point(Vector2(1.0, 1.8))
	var t := CurveTexture.new()
	t.curve = c
	return t


# Distance is measured against both views, including a seat watching a bot.
func set_distant(far_away: bool) -> void:
	if visible != far_away:
		return
	visible = not far_away
	set_process_mode(PROCESS_MODE_DISABLED if far_away else PROCESS_MODE_INHERIT)
	if far_away:
		for p in _rear:
			p.emitting = false
		_dust.emitting = false


func update(state: Dictionary) -> void:
	if not visible:
		return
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
		_dust.emitting = sand and speed > 95.0 and get_parent().grounded_wheels > 0

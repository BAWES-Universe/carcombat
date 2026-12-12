extends MultiMeshInstance3D

## Visual weather only. One draw per view with no particle simulation.
var _key: DirectionalLight3D
var _energy := 0.0
var _clock := 0.0


func setup(id: String, key: DirectionalLight3D) -> void:
	var rain := id == "desal"
	var embers := id in ["flare_field", "furnace"]
	var density := 2400 if rain else 410
	var volume := 23.0 if rain else 30.0
	var wind := Vector3(6.5, -0.34, -1.4)
	var tint := Color("ffe197")
	if rain:
		tint = Color("d0f3ff")
		wind = Vector3(5.2, -25.0, -4.2)
	elif embers:
		tint = Color("ff9031")
		wind = Vector3(2.6, 1.9, 1.3)
		density = 300
	var rng := RandomNumberGenerator.new()
	rng.seed = 4751
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = density / 2 if PostFX.quality() == "performance" else density
	for i in mm.instance_count:
		var p := Vector3(rng.randf_range(-volume, volume), rng.randf_range(-13, 13), rng.randf_range(-volume, volume))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		mm.set_instance_custom_data(i, Color(rng.randf(), 0, 0, 0))
	mm.custom_aabb = AABB(Vector3.ONE * -300, Vector3.ONE * 600)
	multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/shaders/airborne.gdshader")
	m.set_shader_parameter("wind", wind)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("radius", volume)
	m.set_shader_parameter("kind", 1 if rain else (2 if embers else 0))
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rain:
		_key = key
		_energy = key.light_energy


func _ready() -> void:
	set_process(_key != null)


func _process(delta: float) -> void:
	# A single distant cloud flash every ~17 seconds, no strobing.
	_clock = fmod(_clock + delta, 17.0)
	var light := maxf(0.0, 1.0 - absf(_clock - 5.0) * 2.2)
	_key.light_energy = _energy + light * light * 1.55

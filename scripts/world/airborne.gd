extends MultiMeshInstance3D

## World-space effects only. Normal game physics, targeting and replication
## are identical across every preset. Each split viewport gets its own rain.
const CHOICES := ["auto", "clear", "rain", "fog", "dust"]
const LABELS := ["LOCAL FORECAST", "CLEAR", "AL-SARAYAT  /  RAIN", "COASTAL FOG", "DUST STORM"]
const CLIMATE := {
	"souq": "rain", "shuwaikh": "fog", "desal": "rain", "safat": "dust", "mutla": "dust", "corniche": "fog"
}
var _key: DirectionalLight3D
var _energy := 0.0
var _clock := 0.0
var _env: Environment
var _density := 0.0
static var _vapour: ImageTexture
var _mist: ShaderMaterial
var _wet: ShaderMaterial
var _lean := false
var _current := "clear"
var _last_flash := -1
var _last_thunder := -1
var _mix_step := -1


func setup(id: String, key: DirectionalLight3D, choice := "auto", radius := 100.0, world: Node3D = null) -> void:
	name = "Atmosphere"
	_key = key
	_energy = key.light_energy
	_lean = PostFX.quality() == "performance"
	_current = CLIMATE.get(id, "clear") if choice == "auto" else choice
	var rain := _current == "rain"
	var dust := _current == "dust"
	var embers := id in ["flare_field", "furnace"] and not dust
	var volume := 23.0 if rain else 30.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4751
	var count := 2400 if rain else (855 if dust else (300 if embers else 410))
	var mm := _field(count / 2 if _lean else count, volume, rng)
	multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/shaders/airborne.gdshader")
	m.set_shader_parameter("radius", volume)
	m.set_shader_parameter("diameter", 2.0 * radius)
	if rain:
		m.set_shader_parameter("wind", Vector3(8, -25, -4))
		m.set_shader_parameter("kind", 1)
		m.set_shader_parameter("tint", Color("d0f3ff"))
	elif embers:
		m.set_shader_parameter("wind", Vector3(2.6, 1.9, 1.3))
		m.set_shader_parameter("kind", 2)
		m.set_shader_parameter("tint", Color("ff9031"))
	else:
		m.set_shader_parameter("wind", Vector3(17, -0.6, 6.8) if dust else Vector3(4.5, -0.34, -1.4))
		m.set_shader_parameter("kind", 0)
		m.set_shader_parameter("tint", Color("fff1c9") if _current != "fog" else Color("acd9df"))
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rain:
		var roofs := _shelter(world, radius)
		m.set_shader_parameter("shelter", roofs)
		if not _lean:
			_puddles(radius, roofs)
	if _current == "clear":
		return
	var scene := key.get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment if key.get_parent() else null
	if scene:
		_env = scene.environment
		_env.fog_enabled = true
		_density = _env.fog_density
		_env.fog_light_color = _env.fog_light_color.lerp(Color("ffc278") if dust else Color("86aec9"), 0.55)
		_env.fog_sky_affect = 0.16 if rain else 0.30
		if _current == "fog":
			_env.fog_sky_affect = 0.64
			_key.light_energy *= 0.78
			_key.light_color = _key.light_color.lerp(Color("d7ecff"), 0.44)
	if not _lean:
		_banks(rng)


func _field(count: int, volume: float, rng: RandomNumberGenerator) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = count
	for i in count:
		var p := Vector3(rng.randf_range(-volume, volume), rng.randf_range(-13, 13), rng.randf_range(-volume, volume))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		mm.set_instance_custom_data(i, Color(rng.randf(), 0, 0, 0))
	mm.custom_aabb = AABB(Vector3.ONE * -320, Vector3.ONE * 640)
	return mm


## Bake a cheap shelter height map once from fixed building slabs. No ray
## queries per droplet. Thin overhangs and destructible cover are approximate.
func _shelter(world: Node3D, radius: float) -> ImageTexture:
	var image := Image.create(256, 256, false, Image.FORMAT_R8)
	if world:
		var rects: Array = []
		for hit in world.find_children("*", "CollisionShape3D", true, false):
			if not hit.shape is BoxShape3D or not hit.get_parent() is StaticBody3D:
				continue
			var size: Vector3 = hit.shape.size
			if minf(size.x, size.z) < 2.0:
				continue
			var t: Transform3D = (
				world.global_transform.affine_inverse() * hit.global_transform
				if world.is_inside_tree()
				else hit.get_parent().transform * hit.transform
			)
			if absf(t.basis.y.y) < 0.94:
				continue
			var aabb: AABB = t * AABB(-size * 0.5, size)
			if aabb.end.y <= 2.5:
				continue
			var p := Vector2(aabb.position.x, aabb.position.z)
			var r := Rect2i((p + Vector2.ONE * radius) * 128 / radius, Vector2(aabb.size.x, aabb.size.z) * 128 / radius)
			rects.append([r, aabb.end.y])
		rects.sort_custom(func(a, b): return a[1] < b[1])
		for item in rects:
			image.fill_rect(item[0], Color(minf(item[1] / 40.0, 1), 0, 0))
	return ImageTexture.create_from_image(image)


func _puddles(radius: float, roofs: ImageTexture) -> void:
	var sheet := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * radius * 2
	sheet.mesh = mesh
	sheet.position.y = 0.032
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wet = ShaderMaterial.new()
	_wet.shader = preload("res://scripts/shaders/puddles.gdshader")
	_wet.set_shader_parameter("surface", preload("res://assets/textures/concrete/diffuse.jpg"))
	_wet.set_shader_parameter("shelter", roofs)
	_wet.set_shader_parameter("diameter", radius * 2.0)
	sheet.material_override = _wet
	add_child(sheet)


func _banks(rng: RandomNumberGenerator) -> void:
	var banks := MultiMeshInstance3D.new()
	banks.multimesh = _field(18, 125, rng)
	banks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mist = ShaderMaterial.new()
	_mist.shader = preload("res://scripts/shaders/drifting_fog.gdshader")
	# Cache the same seamless tile across rounds instead of launching a new
	# background texture generator on every scene change.
	if not _vapour:
		var weather := FastNoiseLite.new()
		weather.frequency = 0.039
		weather.fractal_octaves = 3
		var image := weather.get_seamless_image(256, 256)
		image.generate_mipmaps()
		_vapour = ImageTexture.create_from_image(image)
	_mist.set_shader_parameter("vapour", _vapour)
	_mist.set_shader_parameter("color", Color("efaf62") if _current == "dust" else Color("b1cdde"))
	_mist.set_shader_parameter("drift", Vector2(11, 5) if _current == "dust" else Vector2(1.7, 0.45))
	banks.material_override = _mist
	add_child(banks)


func _ready() -> void:
	set_process(_current != "clear")


func _process(delta: float) -> void:
	_clock += delta
	var rain := _current == "rain"
	var dust := _current == "dust"
	var force := 0.63 + 0.25 * sin(_clock * .19) + .12 * sin(_clock * .57)
	var cycle := floori(_clock / 23.0)
	var phase := fmod(_clock, 23.0)
	if rain:
		# Isolated distant flash with delayed thunder. No rapid flicker.
		var flash := maxf(0.0, 1.0 - absf(phase - 5.0) * 2.2)
		_key.light_energy = _energy + flash * flash * 1.55
		if _wet:
			_wet.set_shader_parameter("rain", .55 + .45 * force)
		if phase >= 5.0 and _last_flash != cycle:
			_last_flash = cycle
		if phase >= 6.9 and _last_thunder != _last_flash:
			_last_thunder = _last_flash
			AudioDirector.thunder()
	if _mix_step == int(_clock * 8):
		return
	_mix_step = int(_clock * 8)
	var strength := force if rain else (0.27 if _current == "fog" else 1.0)
	material_override.set_shader_parameter("force", strength)
	if _env:
		_env.fog_density = _density + force * (0.0026 if rain else (0.005 if dust else 0.0125))
	if _mist:
		_mist.set_shader_parameter("force", force * (0.55 if _current == "fog" else (0.42 if dust else 0.30)))
	AudioDirector.set_weather(force if rain else 0.0, force if dust else 0.0)

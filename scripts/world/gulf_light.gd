extends RefCounted
## Palette, solar direction and reflections are authored as a unit. Key angles in
## degrees clockwise from -Z. Sky colours below are scene-linear radiances.
const PROFILES := {
	# Sun angles are also used for the long-range shadow survey in
	# tools/branding/frontier_light.py. Re-bake both when changing them.
	"jal": {
		"source": "kloofendal_48d_partly_cloudy_puresky", "key": Vector2(-69, 18), "elev": 48,
		"tint": Vector3(.86, .98, 1.1), "horizon": Vector3(1.06, .93, .82),
		"power": .81, "warmth": .53, "haze": .55,
		"sun": Color("ffe2ba"), "energy": 1.48, "fill": Color("c8d2d7"),
		"bounce": .72, "fog": Color("dfc9ab"), "density": .00146,
	},
	"wafra": {
		"source": "kloofendal_48d_partly_cloudy_puresky", "key": Vector2(115, 31), "elev": 48,
		"tint": Vector3(.72, 1.02, 1.31), "horizon": Vector3(1.31, 1.08, .83),
		"power": 1.09, "warmth": .54, "haze": .49,
		"sun": Color("ffdfb5"), "energy": 1.56, "fill": Color("c1d7ee"),
		"bounce": .72, "fog": Color("e8c599"), "density": .00139,
	},
	"safat": {
		"source": "wasteland_clouds_puresky", "key": Vector2(-38, 15), "elev": 7.7,
		"tint": Vector3(0.86, 0.92, 1.12), "horizon": Vector3(1.57, 0.72, 0.25),
		"power": 0.74, "warmth": 1.04, "haze": 0.52,
		"sun": Color("ffcf96"), "energy": 2.32, "fill": Color("99c1ee"),
		"bounce": 0.73, "fog": Color("efa675"), "density": 0.00185,
	},
	"souq": {
		"source": "industrial_sunset_02_puresky", "key": Vector2(-40, 32), "elev": 2.5,
		"tint": Vector3(0.144, 0.38, 1.17), "horizon": Vector3(0.47, 0.21, 0.59),
		"power": 0.21, "warmth": 0.0, "haze": 0.82,
		"sun": Color("abd9ff"), "energy": 1.1, "fill": Color("9a9bed"),
		"bounce": 0.38, "fog": Color("706aa1"), "density": 0.002,
	},
	"shuwaikh": {
		"source": "kloofendal_48d_partly_cloudy_puresky", "key": Vector2(46, 28), "elev": 48,
		"tint": Vector3(0.56, 1.18, 1.26), "horizon": Vector3(0.58, 0.94, 0.99),
		"power": 1.3, "warmth": 0.58, "haze": 0.49,
		"sun": Color("ffe4b7"), "energy": 2.25, "fill": Color("a3d5fd"),
		"bounce": 0.79, "fog": Color("89b8cf"), "density": 0.0018,
	},
	"mutla": {
		"source": "kloofendal_48d_partly_cloudy_puresky", "key": Vector2(137, 26), "elev": 48,
		"tint": Vector3(0.7, 1.03, 1.22), "horizon": Vector3(1.45, 1.1, 0.65),
		"power": 1.1, "warmth": 0.69, "haze": 0.54,
		"sun": Color("ffdfb5"), "energy": 1.8, "fill": Color("bae6ff"),
		"bounce": 0.71, "fog": Color("dfb789"), "density": 0.0023,
	},
	"junkyard":
	{
		"source": "wasteland_clouds_puresky",
		"key": Vector2(-32, 13),
		"elev": 7.7,
		"tint": Vector3(1.02, 0.65, 0.44),
		"horizon": Vector3(1.55, 0.65, 0.24),
		"power": 0.52,
		"warmth": 1.1,
		"haze": 0.56,
		"sun": Color("ffd6a5"),
		"energy": 2.45,
		"fill": Color("bfd9ff"),
		"bounce": 0.69,
		"fog": Color("d79771"),
		"density": 0.003,
	},
	"canyon":
	{
		"source": "kloofendal_48d_partly_cloudy_puresky",
		"key": Vector2(48, 34),
		"elev": 48,
		"tint": Vector3(0.61, 1.0, 1.18),
		"horizon": Vector3(1.15, 0.75, 0.5),
		"power": 1.15,
		"warmth": 0.52,
		"haze": 0.69,
		"sun": Color("ffebce"),
		"energy": 2.24,
		"fill": Color("a3ceff"),
		"bounce": 0.75,
		"fog": Color("d3936f"),
		"density": 0.0021,
	},
	"flare_field":
	{
		"source": "industrial_sunset_02_puresky",
		"key": Vector2(-21, 8),
		"elev": 2.5,
		"tint": Vector3(0.68, 0.59, 1.08),
		"horizon": Vector3(0.82, 0.23, 0.17),
		"power": 0.225,
		"warmth": 0.73,
		"haze": 0.68,
		"sun": Color("ff9045"),
		"energy": 2.15,
		"fill": Color("859efa"),
		"bounce": 0.62,
		"fog": Color("ba7065"),
		"density": 0.0032,
	},
	"corniche":
	{
		"source": "industrial_sunset_02_puresky",
		"key": Vector2(25, 10),
		"elev": 2.5,
		"tint": Vector3(1.01, 0.83, 0.87),
		"horizon": Vector3(1.35, 0.53, 0.43),
		"power": 0.54,
		"warmth": 0.8,
		"haze": 0.53,
		"sun": Color("ffc59d"),
		"energy": 2.2,
		"fill": Color("94e0ff"),
		"bounce": 0.73,
		"fog": Color("dc9396"),
		"density": 0.00215,
	},
	"desal":
	{
		"source": "kloofendal_overcast_puresky",
		"key": Vector2(-32, 23),
		"elev": 23,
		"tint": Vector3(0.59, 0.94, 1.15),
		"horizon": Vector3(0.37, 0.55, 0.58),
		"power": 0.34,
		"warmth": 0.0,
		"haze": 0.36,
		"sun": Color("c6eeff"),
		"energy": 1.55,
		"fill": Color("acd8e2"),
		"bounce": 0.55,
		"fog": Color("5984a2"),
		"density": 0.00265,
	}
}


# The directional atlas is global to the renderer. Re-evaluate its budget
# at every arena transition so a frontier tier cannot leak into another map.
static func _shadow_budget(frontier: bool, quality: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	const KEY := "rendering/lights_and_shadows/directional_shadow/"
	var size := int(ProjectSettings.get_setting_with_override(KEY + "size"))
	if frontier and quality != "cinematic":
		size = mini(size, 1024 if quality == "performance" else 2048)
	RenderingServer.directional_shadow_atlas_set_size(size,
		bool(ProjectSettings.get_setting_with_override(KEY + "16_bits")))


static func light(id: String, env: Environment, sun: DirectionalLight3D, fill: DirectionalLight3D) -> void:
	var quality := PostFX.quality()
	_shadow_budget(id in ["jal", "wafra"], quality)
	sun.directional_shadow_max_distance = 95 if quality == "performance" else 145
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.29
	sun.directional_shadow_blend_splits = quality != "performance"
	sun.shadow_bias = 0.036
	sun.shadow_normal_bias = 0.85
	if id not in PROFILES:
		return
	var p: Dictionary = PROFILES[id]
	env.ambient_light_energy = 0.52
	if id in ["jal", "wafra"]:
		env.set_meta(&"frontier", true)
		if quality == "performance":
			sun.directional_shadow_max_distance = 60.0
		elif quality == "balanced":
			sun.directional_shadow_max_distance = 122.0
		# Sun-baked soil bounces light onto the back of the windbreaks.
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("efe4d7")
		env.ambient_light_sky_contribution = 0.34
		env.ambient_light_energy = 0.52
	env.fog_light_color = p.fog
	env.fog_light_energy = 0.56
	env.fog_density = p.density
	env.fog_sky_affect = 0.025
	env.fog_sun_scatter = 0.045
	sun.rotation_degrees = Vector3(-p.key.y, 180 - p.key.x, 0)
	sun.light_color = p.sun
	sun.light_energy = p.energy
	fill.rotation_degrees = Vector3(-40, 28 - p.key.x, 0)
	fill.light_color = p.fill
	fill.light_energy = p.bounce


static func panorama(id: String) -> String:
	return "res://assets/hdri/" + PROFILES[id].source + ".hdr"


static func sky_material(id: String) -> ShaderMaterial:
	var p: Dictionary = PROFILES[id]
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/gulf_sky.gdshader")
	mat.set_shader_parameter("frontier", id in ["jal", "wafra"])
	mat.set_shader_parameter("panorama", load(panorama(id)))
	for k in ["tint", "horizon", "power", "warmth", "haze"]:
		mat.set_shader_parameter(k, p[k])
	mat.set_shader_parameter("azimuth", deg_to_rad(p.key.x))
	mat.set_shader_parameter("altitude", deg_to_rad(p.key.y))
	mat.set_shader_parameter("source_height", deg_to_rad(p.elev))
	return mat

extends RefCounted
class_name PostFX

## Post-processing stack (issue #7). One environment for both renderers:
##  * Compatibility (CI, software GL): tonemap + glow + colour grade only — the effects that
##    renderer actually implements, so CI captures stay cheap and comparable.
##  * Forward+ adds SSAO on Balanced. Cinematic adds SSIL, SSR, volumetric fog and DOF.
## Disable everything with the user arg `-- --no-post`; force the Forward+ extras off with
## `-- --no-forward-extras`. See docs/GPU-CHECKLIST.md for what each one should look like.

static func is_forward_plus() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


static func quality() -> String:
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	var mode := str(cfg.get_value("video", "quality", "balanced"))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quality="):
			mode = arg.get_slice("=", 1)
	return mode if mode in ["performance", "cinematic"] else "balanced"


## Map-build switches. CLI overrides are useful for benchmarking the same view.
static func _detail(key: String, choices: Array, fallback: String) -> String:
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	var setting := str(cfg.get_value("video", key, "auto"))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + key + "="):
			setting = arg.get_slice("=", 1)
	return setting if setting in choices else fallback


static func foliage() -> String:
	return _detail("foliage", ["low", "medium", "high"], {"performance": "low", "balanced": "medium", "cinematic": "high"}[quality()])


static func light_terrain() -> bool:
	return _detail("terrain", ["light", "full"], "light" if quality() == "performance" else "full") == "light"


static func apply(env: Environment, camera: Camera3D = null) -> void:
	var args := OS.get_cmdline_user_args()
	var mode := quality()
	var lean := mode == "performance"
	if camera:
		var view := camera.get_viewport()
		view.msaa_3d = Viewport.MSAA_DISABLED if lean else Viewport.MSAA_2X
		view.scaling_3d_scale = 0.80 if lean and is_forward_plus() else 1.0
	env.ssao_enabled = false
	env.glow_enabled = false
	if "--no-post" in args:
		return
	# Filmic contrast without crushing the dusk sky.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 5.0

	env.glow_enabled = not lean
	env.glow_normalized = false
	env.glow_intensity = 0.3
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.6
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for lvl in 7:
		env.set_glow_level(lvl, 1.0 if lvl in [1, 2, 3, 4] else 0.0)

	# Colour grade: warm highlights, slightly teal shadows (desert dusk blockbuster look).
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	env.adjustment_color_correction = _grade_lut()

	if not lean and is_forward_plus() and not ("--no-forward-extras" in args):
		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 2.2
		env.ssao_power = 1.6
		if mode != "cinematic":
			return
		env.ssil_enabled = true
		env.ssil_radius = 4.0
		env.ssil_intensity = 0.8
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.ssr_fade_in = 0.15
		env.ssr_fade_out = 2.0
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0018
		env.volumetric_fog_albedo = env.fog_light_color
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = 120.0
		env.volumetric_fog_sky_affect = 0.0
		if camera:
			var attrs := CameraAttributesPractical.new()
			attrs.dof_blur_far_enabled = true
			attrs.dof_blur_far_distance = 90.0
			attrs.dof_blur_far_transition = 60.0
			attrs.dof_blur_amount = 0.05
			camera.attributes = attrs


static func _grade_lut() -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	g.colors = PackedColorArray([
		Color(0.02, 0.04, 0.06),
		Color(0.22, 0.25, 0.27),
		Color(0.66, 0.60, 0.52),
		Color(1.0, 0.95, 0.86),
	])
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	return t

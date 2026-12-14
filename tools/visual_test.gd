extends SceneTree
## Fast budget and lifecycle checks for art changes. Runs headlessly or on a GPU.
## godot --headless --fixed-fps 60 -s tools/visual_test.gd -- --quality=performance

const AIR := preload("res://scripts/world/airborne.gd")
const LIGHT := preload("res://scripts/world/gulf_light.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)


func _run() -> void:
	var preset := PostFX.quality()
	var lean := preset == "performance"
	var forward := PostFX.is_forward_plus()
	for id in LIGHT.PROFILES:
		var world := Node3D.new()
		root.add_child(world)
		var env := MapRegistry.build_environment(MapRegistry.get_def(id), world).environment
		var mat := env.sky.sky_material as ShaderMaterial
		_check(mat != null and mat.get_shader_parameter("panorama") is Texture2D, id + " sky loaded")
		var az: float = mat.get_shader_parameter("azimuth")
		var alt: float = mat.get_shader_parameter("altitude")
		var disc := Vector3(sin(az) * cos(alt), sin(alt), -cos(az) * cos(alt))
		var sun := world.get_node("Sun") as DirectionalLight3D
		_check(sun.global_basis.z.dot(disc) > 0.999, id + " shadows agree with sun")
		if id == "desal":
			var rain := AIR.new()
			rain.setup(id, sun)
			world.add_child(rain)
			var energy := sun.light_energy
			rain._process(5.0)
			_check(sun.light_energy > energy, "storm flash")
			rain._process(1.0)
			_check(is_equal_approx(sun.light_energy, energy), "storm restores key light")
			_check(rain.multimesh.instance_count == (1200 if lean else 2400), "storm budget")
			_check((rain._wet == null) == lean and (rain._mist == null) == lean, "weather quality budget")
			rain._process(1.0)
			_check(rain._last_thunder == 0 and rain._last_flash == 0, "first thunder follows the flash")
		if id == "shuwaikh":
			var fog := AIR.new()
			var baseline := env.fog_density
			fog.setup(id, sun)
			world.add_child(fog)
			fog._process(3.0)
			_check(fog._current == "fog" and env.fog_density > baseline, "port fog rolls in")
			var clear := AIR.new()
			clear.setup(id, sun, "clear")
			world.add_child(clear)
			_check(not clear.is_processing() and not clear._mist and not clear._wet, "disabled weather")

		var camera := Camera3D.new()
		world.add_child(camera)
		PostFX.apply(env, camera)
		var edges: bool = id in ["wafra", "jal"] and preset == "balanced"
		var msaa := Viewport.MSAA_DISABLED if lean or edges else Viewport.MSAA_2X
		_check(camera.get_viewport().msaa_3d == msaa, id + " per-world anti-aliasing")
		if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "gl_compatibility":
			_check(camera.has_node("FrontierEdges") == edges, id + " edge pass")
		_check(env.glow_enabled == (not lean) and env.ssao_enabled == (forward and not lean), id + " preset")
		_check(env.volumetric_fog_enabled == (forward and preset == "cinematic"), id + " fog budget")
		world.free()

	var stage := Node3D.new()
	root.add_child(stage)
	var bounds := ArenaBounds.build(stage)
	_check(bounds.find_children("*", "CollisionShape3D", true, false).size() == ArenaBounds.SEGMENTS, "barrier shapes")
	_check(bounds.find_children("*", "MultiMeshInstance3D", true, false).size() == 2, "two barrier batches")
	bounds.free()
	for i in 15:
		CombatFX.explosion(stage, Vector3.RIGHT * i * 3, 1.5)
	_check(stage.find_children("*", "OmniLight3D", true, false).size() == 5, "five simultaneous blast lights")
	await create_timer(8.5).timeout
	_check(stage.get_child_count() == 0, "blasts, sparks and debris released")
	stage.free()
	print("VISUAL_DONE preset=", preset, " fails=", failures)
	quit(failures)

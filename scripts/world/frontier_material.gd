extends RefCounted
## Shared mineral palette. Photographs, bumps and offline survey use the
## same metre scales in both worlds, without another pass over the ground.
const DIR := "res://assets/frontier/"


# The Garage and the actual shader share one manifest. Never pull the full
# normal and albedo set onto a laptop using the light terrain renderer.
static func textures(jal: bool, lean: bool) -> Dictionary:
	var paths := {
		"survey": DIR + ("jal_light.png" if jal else "wafra_light.png"),
		"grit": DIR + "dry_ground_rocks_diff_1k.jpg"
	}
	if not jal:
		paths.pivot = DIR + "wafra_pivot.png"
	if jal or not lean:
		paths.shale = DIR + "shale.png"
	if not lean:
		paths.cliff = DIR + "cliff_side_diff_1k.jpg"
		paths.rock_normal = DIR + "cliff_side_nor_gl_1k.jpg"
		paths.sand = DIR + "aerial_sand_diff_1k.jpg"
		paths.bumps = DIR + "dry_ground_rocks_nor_gl_1k.jpg"
		paths.hardpan = DIR + "dry_ground_01_diff_1k.jpg"
		paths.road_surface = DIR + "asphalt_04_diff_1k.jpg"
	return paths


static func create(jal: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	var lean := PostFX.light_terrain()
	if lean:
		mat.shader = preload("res://scripts/shaders/frontier_lightweight.gdshader")
		mat.set_shader_parameter("jal", jal)
	else:
		mat.shader = preload("res://scripts/shaders/jal_land.gdshader") if jal else preload("res://scripts/shaders/wafra_land.gdshader")
	var paths := textures(jal, lean)
	for key in paths:
		mat.set_shader_parameter(key, load(paths[key]))
	return mat

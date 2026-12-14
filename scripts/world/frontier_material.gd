extends RefCounted
## Shared mineral palette. Photographs, bumps and offline survey use the
## same metre scales in both worlds, without another pass over the ground.
static func create(jal: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	var lean := PostFX.light_terrain()
	if lean:
		mat.shader = preload("res://scripts/shaders/frontier_lightweight.gdshader")
		mat.set_shader_parameter("jal", jal)
	else:
		mat.shader = preload("res://scripts/shaders/jal_land.gdshader") if jal else preload("res://scripts/shaders/wafra_land.gdshader")
	var region := "jal" if jal else "wafra"
	mat.set_shader_parameter("survey", load("res://assets/frontier/" + region + "_light.png"))
	mat.set_shader_parameter("grit", load("res://assets/frontier/dry_ground_rocks_diff_1k.jpg"))
	if not jal:
		mat.set_shader_parameter("pivot", load("res://assets/frontier/wafra_pivot.png"))
	if jal or not lean:
		mat.set_shader_parameter("shale", load("res://assets/frontier/shale.png"))
	if lean:
		return mat
	mat.set_shader_parameter("cliff", load("res://assets/frontier/cliff_side_diff_1k.jpg"))
	mat.set_shader_parameter("rock_normal", load("res://assets/frontier/cliff_side_nor_gl_1k.jpg"))
	mat.set_shader_parameter("sand", load("res://assets/frontier/aerial_sand_diff_1k.jpg"))
	mat.set_shader_parameter("bumps", load("res://assets/frontier/dry_ground_rocks_nor_gl_1k.jpg"))
	mat.set_shader_parameter("hardpan", load("res://assets/frontier/dry_ground_01_diff_1k.jpg"))
	mat.set_shader_parameter("road_surface", load("res://assets/frontier/asphalt_04_diff_1k.jpg"))
	return mat

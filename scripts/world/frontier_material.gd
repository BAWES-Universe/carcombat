extends RefCounted
## Shared mineral palette. Photographs, bumps and offline survey use the
## same metre scales in both worlds, without another pass over the ground.
static func create(jal: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/jal_land.gdshader") if jal else preload("res://scripts/shaders/wafra_land.gdshader")
	mat.set_shader_parameter("survey", preload("res://assets/frontier/jal_light.png") if jal else preload("res://assets/frontier/wafra_light.png"))
	mat.set_shader_parameter("shale", preload("res://assets/frontier/shale.png"))
	mat.set_shader_parameter("cliff", preload("res://assets/frontier/cliff_side_diff_1k.jpg"))
	mat.set_shader_parameter("rock_normal", preload("res://assets/frontier/cliff_side_nor_gl_1k.jpg"))
	mat.set_shader_parameter("stone", preload("res://assets/frontier/rock_face_03_diff_1k.jpg"))
	mat.set_shader_parameter("grit", preload("res://assets/frontier/dry_ground_rocks_diff_1k.jpg"))
	mat.set_shader_parameter("sand", preload("res://assets/frontier/aerial_sand_diff_1k.jpg"))
	mat.set_shader_parameter("bumps", preload("res://assets/frontier/dry_ground_rocks_nor_gl_1k.jpg"))
	mat.set_shader_parameter("hardpan", preload("res://assets/frontier/dry_ground_01_diff_1k.jpg"))
	mat.set_shader_parameter("road_surface", preload("res://assets/frontier/asphalt_04_diff_1k.jpg"))
	return mat

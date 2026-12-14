extends RefCounted
## All instances share two static meshes per design. Small layers disappear
## first. Nothing to tick, including in split-screen.
const WORK := {
	"farm": preload("res://scripts/world/trail_farm.gd"),
	"pump": preload("res://scripts/world/trail_pump.gd"),
	"camp": preload("res://scripts/world/trail_camp.gd"),
	"dhow": preload("res://scripts/world/trail_dhow.gd"),
}
# Static shell and trim geometry is authored in the trail scripts. Rebuild
# after editing those designs with tools/frontier_stops_test.gd -- --bake.
const CACHE := "res://assets/frontier/roadside_%s.res"
const TINT := [Color("fffae4"), Color("d6ffff"), Color("ffd9a5"), Color("ffc3a2")]

const ENAMEL := [Color("ab311b"), Color("116c75"), Color("803836"), Color("bc741a")]

var _meshes := {}
var _coats := {}
var _lean := PostFX.light_terrain()


func _load_layers(kind: String) -> Array:
	var path := CACHE % kind
	if ResourceLoader.exists(path):
		var cached := load(path)
		if cached and cached.has_meta(&"shell") and cached.has_meta(&"trim"):
			return [cached.get_meta(&"shell"), cached.get_meta(&"trim")]
	# Editing a new landmark before its cache exists must still work.
	var work = WORK[kind].new()
	work.build()
	return [work.shell.bake(), work.fine.bake()]


func dress(body: StaticBody3D, entry: Array) -> void:
	var kind: String = entry[2]
	if not _meshes.has(kind):
		_meshes[kind] = _load_layers(kind)
	var accent := absi(int(entry[0] * 0.125 + entry[1] * 0.25)) % TINT.size()
	if not _coats.has(accent):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://scripts/shaders/frontier_craft.gdshader")
		mat.set_shader_parameter("grain", preload("res://assets/textures/concrete/diffuse.jpg"))
		mat.set_shader_parameter("accent", TINT[accent])
		mat.set_shader_parameter("enamel", ENAMEL[accent])
		_coats[accent] = mat
	# Matching falcons on two otherwise distant routes. No extra trigger or save state.
	if entry[4] == "FALCON HILL" or Vector2(entry[0], entry[1]) == Vector2(-312, 672):
		var trophy := preload("res://scripts/world/trail_falcon.gd").new()
		trophy.build()
		var bird := MeshInstance3D.new()
		bird.name = "GildedFalcon"
		bird.mesh = trophy.shell.bake()
		bird.position = Vector3(7.67, 0.84, 6.27)
		bird.material_override = _coats[accent]
		bird.visibility_range_end = 92
		body.add_child(bird)
	if kind == "pump":
		# Face the ribbon toward each camera independent of the site quarter turn.
		var flame := preload("res://scripts/world/oilworks.gd")
		var base := body.transform * Vector3(-15.8, 18.5, -10)
		flame.flame(body.get_parent(), base, 3.45, 6.8, 0.76)
	for i in 2:
		var layer := MeshInstance3D.new()
		layer.name = "Trim" if i else "Shell"
		layer.mesh = _meshes[kind][i]
		layer.material_override = _coats[accent]
		layer.visibility_range_end = (94 if _lean else 172) if i else 710
		layer.visibility_range_end_margin = 14
		layer.extra_cull_margin = 1.65
		if i:
			layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		body.add_child(layer)

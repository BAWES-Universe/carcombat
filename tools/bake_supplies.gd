extends SceneTree
## Original enamel badges using the weapon rack's own vector paths.
## Regenerate with godot --rendering-method gl_compatibility -s tools/bake_supplies.gd
const ART := preload("res://scripts/ui/rack_art.gd")
const KINDS := preload("res://scripts/ui/supply_labels.gd").KINDS
const BASE := Color("0b121f")
const LIP := Color("fff9dd")


func _initialize() -> void:
	_bake.call_deferred()


func _plate(ci: CanvasItem, p: Vector2, r: float, bevel: float, c: Color) -> void:
	var path := PackedVector2Array()
	for i in 4:
		var edge := Vector2.UP.rotated(i * PI * 0.5) * r
		var inset := -edge.orthogonal() * bevel
		path.append(p + edge - inset)
		path.append(p + edge + inset)
	ci.draw_colored_polygon(path, c)


func _nut(ci: CanvasItem, p: Vector2, tint: Color) -> void:
	for i in 6:
		var a := Vector2.RIGHT.rotated(i * PI / 3)
		var b := Vector2.RIGHT.rotated((i + 1) * PI / 3)
		var low: float = [0.23, 0.38, 0.12, -0.25, -0.05, -0.14][i]
		ci.draw_colored_polygon([p + a * 82, p + b * 82, p + b * 64, p + a * 64],
			tint.darkened(low))
	ci.draw_circle(p, 63, tint)
	ci.draw_circle(p, 38, LIP)
	ci.draw_circle(p + Vector2.UP * 3, 34, BASE)


func _badge(ci: CanvasItem, p: Vector2, k: String) -> void:
	var tint := HudIcons.color_for(k)
	if k == "salvage":
		tint = Color("ffcf42")
	var support := k in ["heat", "repair", "shield"]
	var edge := 0.22 if support else 0.71
	var radius := 117.0 if support else 104.0
	_plate(ci, p + Vector2.DOWN * 4, radius + 6, edge, BASE)
	_plate(ci, p, radius + 2, edge, LIP)
	_plate(ci, p + Vector2.DOWN * 3, radius, edge, tint)
	_plate(ci, p + Vector2.DOWN * 3, radius - 11, edge, BASE)
	_plate(ci, p + Vector2.DOWN * 3, radius - 16, edge, BASE.lerp(tint, 0.18))
	_plate(ci, p + Vector2.DOWN * 3, radius - 19, edge, BASE)
	if k in ART.STAMPS:
		ART.draw(ci, k, p, 73, tint, "")
	elif k == "salvage":
		_nut(ci, p, tint)
	else:
		ci.draw_set_transform(p, 0, Vector2.ONE * 5)
		HudIcons.draw(ci, k, Vector2.UP * 0.4, 14.0, LIP)
		HudIcons.draw(ci, k, Vector2.DOWN * 0.3, 14.0, tint)
		ci.draw_set_transform(Vector2.ZERO)


func _bake() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 768)
	vp.transparent_bg = true
	vp.disable_3d = true
	root.add_child(vp)
	var ci := Node2D.new()
	vp.add_child(ci)
	ci.draw.connect(func():
		for i in KINDS.size():
			_badge(ci, Vector2(128 + i % 4 * 256, 128 + floori(i / 4.0) * 256), KINDS[i])
	)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	image.fix_alpha_edges()
	quit(image.save_png("res://assets/ui/supplies.png"))

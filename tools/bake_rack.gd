extends SceneTree
## Regenerate the static weapon sprites. Requires a renderer:
## godot --rendering-method gl_compatibility -s tools/bake_rack.gd
## Keep the master shapes in GDScript and batch their many strokes into
## one texture per icon at runtime. 3x art covers a 2160p HUD.
const ART := preload("res://scripts/ui/rack_art.gd")


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 384)
	vp.transparent_bg = true
	vp.disable_3d = true
	root.add_child(vp)
	var ci := Node2D.new()
	vp.add_child(ci)
	ci.draw.connect(func():
		for i in ART.STAMPS.size():
			var k: String = ART.STAMPS[i]
			var c := HudIcons.color_for(k)
			ART.draw(ci, k, Vector2(100 + 200 * i, 100), 84.0, c, "")
		for i in ART.GLYPHS.size():
			var k: String = ART.GLYPHS[i]
			var color := Color.WHITE if k in ["mg", "rocket"] else HudIcons.color_for(k)
			ci.draw_set_transform(Vector2(64 + i * 128, 288), 0, Vector2.ONE * 4)
			HudIcons.draw(ci, k, Vector2.ZERO, 12.0, color)
	)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	image.fix_alpha_edges()
	quit(image.save_png("res://assets/ui/rack.png"))

extends SceneTree
## Steam artwork. These three full-bleed plates live outside of every game depot.
## Godot 4.6.3 --path . -s tools/first_light_art.gd -- <absolute directory>
const Legacy := preload("res://tools/steam_capsules.gd")
const EXTRA := {"page_background": Vector2i(1438,810), "small_184": Vector2i(184,69),
	"small_120": Vector2i(120,45), "trailer_end": Vector2i(1920,1080)}
var destination: String


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() != 1 or not args[0].is_absolute_path():
		printerr("Supply an absolute directory on a graphics-capable host.")
		quit(1)
		return
	destination = args[0]
	_run.call_deferred()


func _run() -> void:
	var sizes := Legacy.SIZES.duplicate()
	sizes.merge(EXTRA)
	for key in sizes:
		var size: Vector2i = sizes[key]
		var vp := SubViewport.new()
		vp.size = size * (1 if size.x > 1600 else 3)
		vp.disable_3d = true
		vp.transparent_bg = key == "library_logo"
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		root.add_child(vp)
		var canvas := Art.new()
		canvas.kind = key
		canvas.width = float(size.x) * 1000.0 / size.y
		canvas.scale = Vector2.ONE * vp.size.y / 1000.0
		if key != "library_logo":
			var source := "corniche"
			if key == "library_hero" or canvas.width > 2000:
				source = "horizon"
			elif size.x < size.y:
				source = "pursuit"
			var img := Image.load_from_file("res://steam/art/" + source + ".png")
			if img == null or img.is_empty():
				quit(1)
				return
			img.generate_mipmaps()
			canvas.plate = ImageTexture.create_from_image(img)
		vp.add_child(canvas)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await process_frame
		RenderingServer.force_draw(false)
		var image := vp.get_texture().get_image()
		vp.queue_free()
		if image.get_size() != size:
			image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
		if key != "library_logo":
			image.convert(Image.FORMAT_RGB8)
		var folder := destination.path_join("proofs") if key.begins_with("small_") or key == "trailer_end" else destination
		DirAccess.make_dir_recursive_absolute(folder)
		if image.save_png(folder.path_join(key + ".png")) != OK:
			quit(1)
			return
		print("ART ", key, " ", size)
	quit()


class Art:
	extends Legacy.Poster
	var plate: Texture2D

	func _draw() -> void:
		if kind == "library_logo":
			_logo(Vector2(width * .5, 493), width * .913, -.055)
			return
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var canvas := Vector2(width, 1000)
		var source := plate.get_size()
		var fill := source * maxf(width / source.x, 1000.0 / source.y)
		var offset := (canvas - fill) * .5
		if width > 2000.0 and kind != "library_hero":
			# Crop the empty road on the right and preserve the dark title area.
			var small := width > 2400.0
			fill *= 1.226 if small else 1.012
			offset = Vector2(-width * (.009 if small else .018), (1000.0 - fill.y) * .51)
		elif width < 1000.0:
			offset.y = (1000.0 - fill.y) * .33
		elif kind != "library_hero":
			offset.y = (1000.0 - fill.y) * .54
		draw_texture_rect(plate, Rect2(offset, fill), false)
		if kind == "page_background":
			draw_rect(Rect2(Vector2.ZERO, canvas), Color("05152588"))
		elif kind == "library_hero":
			return
		elif width < 1000.0:
			_logo(Vector2(width * .5, 184), width * .865, -.095)
		elif width > 2400.0:
			_logo(Vector2(width * .242, 493), width * .445, -.08)
		elif width > 2000.0:
			_logo(Vector2(width * .252, 484), width * .439, -.084)
		else:
			_logo(Vector2(width * .237, 243), width * .411, -.09)

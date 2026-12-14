extends SceneTree
## Reproduce the contact sheet for the staged Steam cast. In an editor
## checkout this reads the six replacement prints from their source path.
## godot --path . --disable-render-loop -s tools/field_cast_sheet.gd -- /tmp/grid.png
const INVITED := preload("res://scripts/game/challengers.gd")
const D := preload("res://scripts/ui/race_instruments.gd")
const SIZE := Vector2i(2456, 1664)
var _prints := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() != 1 or not args[0].is_absolute_path():
		printerr("Supply an absolute path to the destination PNG on a graphics-capable host.")
		quit(1)
		return
	# Hold the texture references through the draw submission.
	for n in range(32):
		var who: String = CarRoster.ORDER[n] if n < 6 else INVITED.id(n + 1)
		var folder := "field_cast" if n < 6 else "challengers"
		var art: Texture2D = load("res://assets/%s/%s.png" % [folder, who])
		if not art or art.get_size() != Vector2(400, 400):
			quit(1)
			return
		_prints[who] = art
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.disable_3d = true
	root.add_child(vp)
	var canvas := Control.new()
	canvas.size = SIZE
	canvas.draw.connect(_draw.bind(canvas))
	vp.add_child(canvas)
	await process_frame
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.force_draw(false)
	var image := vp.get_texture().get_image()
	vp.queue_free()
	image.convert(Image.FORMAT_RGB8)
	quit(0 if image.save_png(args[0]) == OK else 1)


func _type(canvas: Control, corner: Vector2, text: String, px: int, ink: Color, width := -1, right := false) -> void:
	var align := HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	canvas.draw_string(D.SMALL, corner, text, align, width, px, ink)


func _draw(canvas: Control) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, SIZE), D.INK)
	for i in 3:
		D.plate(canvas, Rect2(38 + i * 29, 32, 43, 55), D.HOT, D.HOT, 24.0)
	_type(canvas, Vector2(166, 89), "JUNKYARD HEAT", 84, D.IVORY)
	_type(canvas, Vector2(731, 89), "KUWAIT   /   DUST CROWN", 46, D.GOLD)
	_type(canvas, Vector2(1410, 89), "6 GARAGE DRIVERS     +     26 INVITED RIVALS", 39, D.STEEL, 1007, true)
	for n in range(32):
		var who: String = CarRoster.ORDER[n] if n < 6 else INVITED.id(n + 1)
		var pilot := INVITED.info(who)
		var art: Texture2D = _prints[who]
		var origin := Vector2(34 + 300 * (n % 8), 121 + 380 * (n / 8))
		var box := Rect2(origin, Vector2(287, 287))
		var ink: Color = pilot.accent
		canvas.draw_rect(Rect2(origin, Vector2(287, 365)), Color("162435"))
		canvas.draw_rect(box, ink.darkened(0.65))
		canvas.draw_texture_rect(art, box, false)
		canvas.draw_rect(Rect2(origin + Vector2(0, 285), Vector2(287, 4)), ink)
		_type(canvas, origin + Vector2(11, 325), pilot.driver, 39, D.IVORY)
		_type(canvas, origin + Vector2(202, 325), "%02d" % pilot.number, 36, ink, 74, true)
		var description: String = pilot.district + "  /  " + pilot.role.to_upper()
		var size := 21
		while size > 14 and D.SMALL.get_string_size(description, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 265:
			size -= 1
		_type(canvas, origin + Vector2(11, 351), description, size, D.STEEL)

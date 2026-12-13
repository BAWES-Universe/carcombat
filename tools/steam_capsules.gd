extends SceneTree
## Original Steam store and library key art. See docs/STEAM_ART.md.
const SIZES := {
	"store_header": Vector2i(920, 430), "store_small": Vector2i(462, 174),
	"store_main": Vector2i(1232, 706), "store_vertical": Vector2i(748, 896),
	"library_capsule": Vector2i(600, 900), "library_header": Vector2i(920, 430),
	"library_hero": Vector2i(3840, 1240), "library_logo": Vector2i(1280, 720)
}
var output := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() != 1 or not args[0].is_absolute_path():
		printerr("Run with a graphics renderer and provide an absolute output folder after --")
		quit(1)
		return
	output = args[0]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	_run.call_deferred()


func _light(vp: SubViewport, at: Vector3, tint: Color, power: float) -> void:
	var light := DirectionalLight3D.new()
	vp.add_child(light)
	light.light_color = tint
	light.light_energy = power
	light.look_at_from_position(at, Vector3.ZERO)


func _render(vp: SubViewport) -> Image:
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await process_frame
	RenderingServer.force_draw(false)
	return vp.get_texture().get_image()


func _car() -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(2304, 1536)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	var camera := Camera3D.new()
	vp.add_child(camera)
	camera.look_at_from_position(Vector3(-4.0, 1.5, -5.25), Vector3(0, 0.25, 0))
	camera.fov = 34
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("bed0ec")
	env.ambient_light_energy = 0.8
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color("53748b")
	mat.sky_horizon_color = Color("ffe6c4")
	mat.ground_horizon_color = Color("ffb45f")
	mat.ground_bottom_color = Color("171725")
	sky.sky_material = mat
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	camera.environment = env
	_light(vp, Vector3(-3, 5, -4), Color("fff0d8"), 1.55)
	_light(vp, Vector3(5, 1, 3), Color("ff823c"), 3.7)
	_light(vp, Vector3(-3, 2, 3), Color("ffaf66"), 1.2)
	var car := CarVisual.new()
	vp.add_child(car)
	car.set_paint(Color("e83412"))
	car.wheels[0].rotation.y = -0.3
	car.wheels[1].rotation.y = -0.3
	if not CarVisual._flake_noise.get_image():
		await CarVisual._flake_noise.changed
	var image := await _render(vp)
	vp.queue_free()
	var crop := image.get_used_rect()
	print("CAR ", crop)
	return ImageTexture.create_from_image(image.get_region(crop))


func _run() -> void:
	var car := await _car()
	for id in SIZES:
		var vp := SubViewport.new()
		var target: Vector2i = SIZES[id]
		vp.size = target * (1 if id == "library_hero" else 2)
		vp.disable_3d = true
		vp.transparent_bg = id == "library_logo"
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		root.add_child(vp)
		var poster := Poster.new()
		poster.kind = id
		poster.car = car
		poster.scale = Vector2.ONE * vp.size.y / 1000.0
		poster.width = vp.size.x * 1000.0 / vp.size.y
		vp.add_child(poster)
		var img := await _render(vp)
		vp.queue_free()
		if img.get_size() != target:
			img.resize(target.x, target.y, Image.INTERPOLATE_LANCZOS)
		if id != "library_logo":
			img.convert(Image.FORMAT_RGB8)
		if img.save_png(output.path_join(id + ".png")) != OK:
			quit(1)
			return
		print(id, " ", img.get_size())
	quit()


class Poster:
	extends Node2D
	const FONT := preload("res://assets/fonts/black_ops_one.ttf")
	const INK := Color("0b1020")
	var car: Texture2D
	var kind: String
	var width: float
	var rng := RandomNumberGenerator.new()
	var halo := GradientTexture2D.new()


	func _fade(rect: Rect2, a: Color, b: Color, horizontal := false) -> void:
		var p := rect.position
		var e := rect.end
		draw_polygon(PackedVector2Array([p, Vector2(e.x,p.y),e,Vector2(p.x,e.y)]),
			PackedColorArray([a,b,b,a] if horizontal else [a,a,b,b]))


	func _logo(at: Vector2, w: float, tilt: float) -> void:
		draw_set_transform(at, tilt, Vector2.ONE * w / 1000.0)
		for i in 2:
			var msg := "JUNKYARD" if i == 0 else "HEAT"
			var px := 174 if i == 0 else 349
			var extent := FONT.get_string_size(msg,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
			var p := Vector2(-extent * 0.5, -60 if i == 0 else 193)
			var shadow := p + Vector2(-7,16)
			draw_string_outline(FONT,shadow,msg,HORIZONTAL_ALIGNMENT_LEFT,-1,px,15,INK)
			draw_string(FONT,shadow,msg,HORIZONTAL_ALIGNMENT_LEFT,-1,px,INK)
			draw_string_outline(FONT,p,msg,HORIZONTAL_ALIGNMENT_LEFT,-1,px,11,INK)
			draw_string(FONT,p,msg,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color("fff3da") if i == 0 else Color("ff5917"))
		draw_set_transform(Vector2.ZERO)


	func _glow(pos: Vector2, radius: Vector2, color: Color) -> void:
		draw_texture_rect(halo,Rect2(pos-radius,radius*2),false,color)


	func _tower(base: Vector2, h: float, count: int) -> void:
		var peak := base - Vector2(0,h)
		draw_colored_polygon(PackedVector2Array([base+Vector2(-h*.054,0), peak,base+Vector2(h*.054,0)]),INK)
		draw_line(peak,base+Vector2(h*.054,0),Color("ffae60"),h*.006)
		draw_circle(peak,h*.009,Color("ff5020"))
		for i in count:
			var center := peak + Vector2(0,h * (.46 if i == 0 else .19))
			var r := h * (.126 if i == 0 else .049)
			draw_circle(center,r,Color("ffe590"))
			draw_circle(center+Vector2(-r*.045,r*.04),r,Color("20283c"))
			draw_circle(center+Vector2(-r*.18,r*.1),r*.84,INK)
			for j in range(-3,4):
				var x := j*r*.21
				var dy := sqrt(r*r - x*x)
				draw_line(center+Vector2(x,-dy), center+Vector2(x,dy),Color("444868"),r*.015)
			draw_line(center-Vector2(r,0),center+Vector2(r,0),Color("fa6934"),r*.08)
			draw_line(center-Vector2(0,r*.38),center+Vector2(r*.92,-r*.38),Color("ffbc60"),r*.035)


	func _city(horizon: float, tx: float, h: float) -> void:
		for layer in 3:
			var x := -10.0
			while x < width:
				var w := rng.randf_range(.036,.145)*h
				var height := rng.randf_range(.09,.48)*h*(1.0-layer*.22)
				if absf(x-tx) < h*.4:
					height *= .44
				var top := horizon-height
				var shade: Color = [Color("bd4f3a"),Color("713447"),Color("271f37")][layer]
				draw_rect(Rect2(x,top,w,height+6),shade)
				draw_rect(Rect2(x,top,w*.09,height),Color("ef78464a"))
				draw_rect(Rect2(x+w*.24,top-h*.023,w*.4,h*.03),shade)
				for j in int(height/11):
					if rng.randf() > .45:
						draw_rect(Rect2(x+w*.19,top+5+j*11,w*.69,2.6),Color("ffba6188"))
				x += w + rng.randf_range(0,10)
		_tower(Vector2(tx,horizon),h,2)
		_tower(Vector2(tx-h*.247,horizon),h*.77,1)
		_tower(Vector2(tx+h*.183,horizon),h*.63,0)


	func _draw() -> void:
		rng.seed = 965
		halo.width = 512
		halo.height = 512
		halo.fill = GradientTexture2D.FILL_RADIAL
		halo.fill_from = Vector2(.5,.5)
		halo.fill_to = Vector2(1,.5)
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
		grad.add_point(.35,Color(1,1,1,.44))
		grad.add_point(.7,Color(1,1,1,.11))
		halo.gradient = grad
		if kind == "library_logo":
			_logo(Vector2(width*.5,500),width*.9,0)
			return
		var portrait := width < 1000
		var hero := kind == "library_hero"
		var horizon := 690.0 if portrait else 625.0
		var tx := width * (.27 if portrait else (.28 if hero else .574))
		var skyline_h := 297.0 if portrait else 555.0
		var sun := Vector2(width*(.415 if portrait else (.46 if hero else .727)),horizon-.41*skyline_h)
		_fade(Rect2(0,0,width,horizon*.66),Color("131936"),Color("db4330"))
		_fade(Rect2(0,horizon*.66,width,horizon*.34),Color("db4330"),Color("ffbd59"))
		_glow(sun,Vector2.ONE*skyline_h*1.53,Color("ff802c"))
		draw_circle(sun,skyline_h*.45,Color("ffedaa"))
		for j in 105:
			var y := rng.randf_range(0,horizon)
			var x := rng.randf_range(-120,width)
			var len := rng.randf_range(25,400)
			draw_line(Vector2(x,y),Vector2(x+len,y-len*.04),
				Color("ffd28d27") if j%3 else Color("631c3523"),rng.randf_range(.7,7))
		_city(horizon,tx,skyline_h)
		_fade(Rect2(0,horizon,width,1000-horizon),Color("6d2a38"),INK)
		for j in 185:
			var t: float = pow(rng.randf(),2.0)
			var x := rng.randf_range(-150,width)
			var y := horizon+t*(1000-horizon)
			var d := rng.randf_range(60,710)
			draw_line(Vector2(x,y),Vector2(x+d,y-d*t*.2),
				Color("fd782a66") if j%4 else Color("0c122478"),rng.randf_range(.5,7)*(.35+t))
		for j in 4:
			var y := 950.0 + j*32
			draw_line(Vector2(0,y),Vector2(width,y-minf(292, .165*width)),Color("ff5e17" if j % 2 else "ffc262"),9+j*5)
		var car_w := minf(width*(.967 if portrait else (.433 if hero else .534)),1340)
		var car_h := car_w * car.get_height()/car.get_width()
		var center := Vector2(width*(.5 if portrait or hero else (.728 if width > 2450 else .71)),
			712.0 if portrait else (530.0 if hero else 920.0-car_h*.5))
		_glow(center+Vector2(car_w*.32,0),Vector2(car_w*.62,car_h*.52),Color("ff6014"))
		for j in 140:
			var pos := center + Vector2(rng.randf_range(.12,.51)*car_w,rng.randf_range(-.33,.36)*car_h)
			var dir := Vector2(rng.randf_range(.02,.27),rng.randf_range(-.16,.06))*car_w
			draw_line(pos,pos+dir,Color("ffef95" if j%3 else "ff7612"),rng.randf_range(.6,5))
		var dims := Vector2(car_w,car_h)
		draw_set_transform(Vector2(0,car_h*.4).rotated(-.075)+center,-.075,Vector2(car_w,car_h*.22))
		for j in 14:
			draw_circle(Vector2.ZERO,.51-j*.012,Color("07081336"))
		draw_set_transform(center,-.075)
		draw_texture_rect(car,Rect2(-dims*.5,dims),false)
		var lamp := Vector2(-.089,.227)*dims
		_glow(lamp,Vector2.ONE*car_w*.104,Color("ff763897"))
		_glow(lamp,Vector2(.21,.008)*car_w,Color("ffca6e"))
		_glow(lamp,Vector2.ONE*car_w*.03,Color("fff0b5"))
		_glow(Vector2(.101,-.282)*dims,Vector2(.16,.035)*car_w,Color("ffcd83ba"))
		draw_circle(lamp,car_w*.008,Color("fffef0"))
		draw_set_transform(Vector2.ZERO)
		if not portrait and not hero:
			_fade(Rect2(0,0,width*.53,1000),INK,Color(INK,0),true)
		_fade(Rect2(0,860,width,140),Color(INK,0),Color(INK,.85))
		for j in 92:
			var pos := Vector2(rng.randf_range(-40,width),rng.randf_range(869,1060))
			draw_line(pos,pos+Vector2(1,-.3)*rng.randf_range(3,40),
				Color("ffde76" if j%3 else "ff5812"),rng.randf_range(.7,4))
		if portrait:
			_logo(Vector2(width*.5,214),width*.89,-.082)
		elif not hero:
			_logo(Vector2(width*.253,476),width*.45,-.082)

extends Node3D

const CAR_SCENE := preload("res://scenes/car/car.tscn")
const HUD_SCRIPT := preload("res://scripts/ui/hud.gd")
const CAM_SCRIPT := preload("res://scripts/camera/chase_camera.gd")
const JUNKYARD := preload("res://scripts/world/junkyard.gd")
const DEV_OVERLAY := preload("res://scripts/dev/dev_overlay.gd")
const ARENA_BOUNDS := preload("res://scripts/world/arena_bounds.gd")
const GAME_MODE := preload("res://scripts/game/game_mode.gd")
const TITLE_SCREEN := preload("res://scripts/ui/front_end.gd")   # FrontEnd extends Muse's TitleScreen (#32)

var car: RigidBody3D
var cam
var hud
var game
## Game options. Running main.tscn as the game gives the full deathmatch (menu first).
## Tools that instance main.tscn get the bare driving sandbox (tests stay deterministic) unless
## they set `game_options` before add_child, e.g. {"bots": 4, "autostart": true}.
var game_options = null


func _ready() -> void:
	UITheme.apply(get_tree().root)
	var audio := AudioDirector.new()
	audio.name = "AudioDirector"
	add_child(audio)
	_build_environment()

	var world := Node3D.new()
	world.name = "Junkyard"
	add_child(world)
	JUNKYARD.build(world, 20261210)
	ARENA_BOUNDS.build(world)

	car = CAR_SCENE.instantiate()
	car.name = "Car"
	car.position = Vector3(0.0, 1.2, -12.0)   # north of the Crown, facing the kicker lane (#23)
	add_child(car)

	cam = CAM_SCRIPT.new()
	cam.name = "ChaseCam"
	add_child(cam)
	cam.target = car
	cam.current = true
	PostFX.apply($WorldEnvironment.environment, cam)
	AudioDirector.start_music()

	hud = HUD_SCRIPT.new()
	hud.name = "HUD"
	add_child(hud)
	hud.car = car

	var dev := DEV_OVERLAY.new()
	dev.name = "DevOverlay"
	add_child(dev)

	var opts = game_options
	if opts == null and get_tree().current_scene == self:
		opts = {}
	if opts != null:
		game = GAME_MODE.new()
		game.name = "Game"
		game.main = self
		game.player_car = car
		game.cam = cam
		game.options = opts
		add_child(game)
		# Front door (Muse lane): the title screen owns the menu state. Shown when
		# running as the real game, or when a tool asks for it explicitly.
		if get_tree().current_scene == self or opts.get("title_screen", false):
			var title = TITLE_SCREEN.new()
			title.name = "TitleScreen"
			title.game = game
			title.arena_name = world.name
			add_child(title)

	print("WORLD_READY car=", car.name, " props=", world.get_child_count())


func _build_environment() -> void:
	# Real HDRI (CC0, Poly Haven "Rogland Sunset" — Namaqualand desert at dusk). This is what
	# replaces flat sky colours: it drives both the background and image-based lighting.
	var sky := Sky.new()
	var hdri_path := "res://assets/hdri/sunset_puresky_2k.hdr"
	if ResourceLoader.exists(hdri_path):
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = load(hdri_path)
		pano.energy_multiplier = 1.0
		sky.sky_material = pano
		sky.radiance_size = Sky.RADIANCE_SIZE_256
	else:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.16, 0.29, 0.52)
		sky_mat.sky_horizon_color = Color(0.62, 0.55, 0.44)
		sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 4.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.62, 0.44)
	env.fog_light_energy = 0.9
	env.fog_density = 0.0018
	env.fog_sky_affect = 0.25
	env.fog_sun_scatter = 0.35
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.05
	env.ssao_enabled = true

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-7.0, 258.0, 0.0)
	sun.light_color = Color(1.0, 0.88, 0.70)
	sun.light_energy = 2.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)

	# Bounce/fill: cheap second light, no shadows, lifts the faces the sun misses. Without it
	# every shadowed container face rendered near-black.
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.rotation_degrees = Vector3(-25.0, 70.0, 0.0)
	fill.light_color = Color(0.62, 0.68, 0.85)
	fill.light_energy = 0.45
	fill.shadow_enabled = false
	add_child(fill)

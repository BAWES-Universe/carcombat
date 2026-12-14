extends Node3D

const CAR_SCENE := preload("res://scenes/car/car.tscn")
const HUD_SCRIPT := preload("res://scripts/ui/hud.gd")
const CAM_SCRIPT := preload("res://scripts/camera/chase_camera.gd")
const DEV_OVERLAY := preload("res://scripts/dev/dev_overlay.gd")
const DEMO := preload("res://scripts/ui/demo_sampler.gd")
const TITLE_SCREEN := preload("res://scripts/ui/front_end.gd")   # FrontEnd extends Muse's TitleScreen (#32)
const FPS_OVERLAY := preload("res://scripts/ui/fps_overlay.gd") # #28: F3 / settings, default off

var car: RigidBody3D
var cam
var hud
var game
## Game options. Running main.tscn as the game gives the full deathmatch (menu first).
## Tools that instance main.tscn get the bare driving sandbox (tests stay deterministic) unless
## they set `game_options` before add_child, e.g. {"bots": 4, "autostart": true}.
var game_options = null
## The loaded map (MapDef). Also MapRegistry.current.
var map_def: MapDef


func _ready() -> void:
	UITheme.apply(get_tree().root)
	var audio := AudioDirector.new()
	audio.name = "AudioDirector"
	add_child(audio)
	# Map (#33): game_options.map > `-- --map=<id>` > MapRegistry.select() > default (junkyard).
	if game_options is Dictionary and game_options.get("mode") == "heatball":
		game_options["map"] = "furnace"
	if DEMO.enabled and get_tree().current_scene == self:
		if game_options == null or not DEMO.allowed(game_options):
			game_options = {"map": "junkyard", "title_screen": true}
		game_options.demo = true
	map_def = MapRegistry.get_def(MapRegistry.requested_id(game_options))
	MapRegistry.build_environment(map_def, self)
	var world := MapRegistry.load_map(map_def.id, self)

	car = CAR_SCENE.instantiate()
	car.name = "Car"
	car.position = map_def.player_start.pos
	car.rotation.y = map_def.player_start.get("yaw", 0.0)
	# Install the right mesh first, including the two sports modes. Online
	# spawns receive their driver from the authoritative seat row instead.
	if game_options is Dictionary and not game_options.has("online"):
		var driver_id := GameMode.local_driver(game_options, 0)
		if driver_id:
			game_options.variant = driver_id
			car.set_meta("visual_variant", driver_id)
	add_child(car)

	cam = CAM_SCRIPT.new()
	cam.name = "ChaseCam"
	add_child(cam)
	cam.target = car
	cam.current = true
	PostFX.apply($WorldEnvironment.environment, cam)
	UserSettings.apply_all(self)   # #25: saved quality / volume / bindings (defaults = shipped)
	AudioDirector.start_music()

	hud = HUD_SCRIPT.new()
	hud.name = "HUD"
	add_child(hud)
	hud.car = car

	if OS.is_debug_build():
		var dev := DEV_OVERLAY.new()
		dev.name = "DevOverlay"
		add_child(dev)

	var fps := FPS_OVERLAY.new()
	fps.name = "FpsOverlay"
	add_child(fps)

	var opts = game_options
	if opts == null and get_tree().current_scene == self:
		opts = {}
	if opts != null:
		var local_pair: bool = not opts.has("online") and opts.get("seats") in ["duel", "coop"]
		game = GameMode.create("online" if opts.has("online") else str(opts.get("mode", "deathmatch")), local_pair)
		game.name = "Game"
		game.main = self
		game.player_car = car
		game.cam = cam
		game.options = opts
		game.map = map_def
		# Only player-launched games update the local profile. Simulation probes
		# and replays never touch a driver's save.
		if get_tree().current_scene == self and not opts.has("career"):
			opts.career = not opts.has("online") or not opts.online.get("one_time_token", true)
		add_child(game)
		preload("res://scripts/ui/frontier_chart.gd").install(game)
		add_child(preload("res://scripts/game/intermission.gd").new(game))
		add_child(preload("res://scripts/input/drive_feedback.gd").new(game))
		add_child(preload("res://scripts/audio/driver_radio.gd").new(game))
		add_child(preload("res://scripts/ui/signature_show.gd").new(game))
		var menu := MatchMenu.new()
		menu.name = "MatchMenu"
		menu.game = game
		add_child(menu)
		add_child(preload("res://scripts/input/match_mouse.gd").new(game, menu))
		if opts.get("drills", false) and game.mode_id() == "deathmatch" and not opts.has("online"):
			if opts.get("first_drive", false):
				add_child(preload("res://scripts/game/first_drive.gd").new(game))
			else:
				add_child(preload("res://scripts/game/runway_drills.gd").new(game))
		# Front door (Muse lane): the title screen owns the menu state. Shown when
		# running as the real game, or when a tool asks for it explicitly.
		if game_options == null or opts.get("title_screen", false):
			var title = TITLE_SCREEN.new()
			title.name = "TitleScreen"
			title.game = game
			title.arena_name = world.name
			add_child(title)

	print("WORLD_READY car=", car.name, " props=", world.get_child_count())

extends Node3D
class_name CarVisual

## Visual-only skin for CarController: the procedural hero-car model (tools/blender/build_hero_car.py),
## four spinning/steering wheels that follow the suspension rays, worn paint variants, brake/head
## lights and muzzle markers. It never touches physics: mass, collider and handling stay in car.gd.
##
## Pick a look for any car (player or AI):
##     car.set_meta("visual_variant", "raider")      # before add_child(car), or
##     car.get_node("Visual").apply_variant("raider") # any time later
##     car.get_node("Visual").set_paint(Color.RED)    # custom colour on top of a variant
## The Garage roster supplies driver IDs. Optional paint recipes are below.
## Muzzles for gameplay:  get_muzzle("MG_L"), get_muzzle("MG_R"), get_muzzle("Rocket_L"), ...

const BODY_PATH := "res://assets/models/car_hero/car_hero_body.glb"
const WHEEL_PATH := "res://assets/models/car_hero/car_hero_wheel.glb"
const PAINT_SHADER := preload("res://scripts/shaders/car_paint.gdshader")
const COACHWORK := preload("res://scripts/vehicle/coachwork.gd")

const NIGHT_SHADER := preload("res://scripts/shaders/night_paint.gdshader")
# Foil trim and anodized wheel accents. The original mesh never changes.
const NIGHT := {
	"hero": [Color("ff9742"), Color("cc8350")],
	"raider": [Color("2dfbff"), Color("fe5791")],
	"scrap": [Color("ff6a17"), Color("eab653")],
	"desert": [Color("ffa723"), Color("f0e1bf")],
	"police": [Color("22c1ea"), Color("68d6f9")],
	"toxic": [Color("baff2d"), Color("8de940")],
}
const FACTORY_RIM := Color(0.42, 0.42, 0.44)

const VARIANTS := {
	"hero":   {"paint": Color(0.62, 0.12, 0.04), "stripe": 0.32, "stripe_color": Color(0.95, 0.90, 0.80), "wear": 0.35, "trim": Color(0.06, 0.06, 0.065)},
	"raider": {"paint": Color("251c33"), "stripe": 0.32, "stripe_color": Color(0.85, 0.55, 0.05), "wear": 0.45, "trim": Color(0.04, 0.04, 0.04)},
	"scrap":  {"paint": Color("506948"), "stripe": 0.0,  "stripe_color": Color.WHITE,              "wear": 0.80, "trim": Color(0.10, 0.09, 0.08)},
	"desert": {"paint": Color("d9b583"), "stripe": 0.24, "stripe_color": Color("b03613"),              "wear": 0.40, "trim": Color(0.16, 0.13, 0.10)},
	"police": {"paint": Color(0.06, 0.12, 0.30), "stripe": 0.32, "stripe_color": Color(0.92, 0.92, 0.95), "wear": 0.25, "trim": Color(0.05, 0.05, 0.06)},
	"toxic":  {"paint": Color(0.45, 0.62, 0.05), "stripe": 0.32, "stripe_color": Color(0.05, 0.05, 0.05), "wear": 0.55, "trim": Color(0.05, 0.05, 0.05)},
}

## Wheel hub positions in car space (x, z) — match the suspension mounts in car.gd.
const WHEEL_XZ := [Vector2(-0.95, -1.38), Vector2(0.95, -1.38), Vector2(-0.98, 1.42), Vector2(0.98, 1.42)]
const MOUNT_Y := -0.08

var car                      ## the CarController this skins (set by car.gd)
var variant := "hero"
var body: Node3D
var _loaded_style := ""
# PackedScene instances keep the meshes, but not their source scene.
# Keep one reference per live skin so a cold 32-car grid parses seven
# files once, including when a player skips the Garage prefetch.
var _body_source: PackedScene
var _wheel_source: PackedScene
var pearl := false
var night := false
var wheels: Array[Node3D] = []    ## steer pivots
var _spinners: Array[Node3D] = []
var _spin := 0.0
var _paint_mat: ShaderMaterial
var _wrap_mat: ShaderMaterial
var _tail_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D
var _markers := {}
static var _flake_noise: NoiseTexture2D


static func is_available() -> bool:
	return ResourceLoader.exists(BODY_PATH) and ResourceLoader.exists(WHEEL_PATH)


func _ready() -> void:
	if car and car.has_meta("visual_variant"):
		variant = str(car.get_meta("visual_variant"))
	_build()
	apply_variant(variant)


func _build() -> void:
	_paint_mat = ShaderMaterial.new()
	_paint_mat.shader = PAINT_SHADER
	if ResourceLoader.exists("res://assets/textures/rust_iron/diffuse.jpg"):
		_paint_mat.set_shader_parameter("rust_tex", load("res://assets/textures/rust_iron/diffuse.jpg"))
		_paint_mat.set_shader_parameter("rust_normal", load("res://assets/textures/rust_iron/normal.jpg"))
	# Reuse the same noise field for every car, including lobby portraits.
	if not _flake_noise:
		_flake_noise = NoiseTexture2D.new()
		_flake_noise.width = 256
		_flake_noise.height = 256
		_flake_noise.seamless = true
		var fn := FastNoiseLite.new()
		fn.frequency = 0.02
		fn.fractal_octaves = 4
		_flake_noise.noise = fn
	_paint_mat.set_shader_parameter("noise_tex", _flake_noise)

	_wheel_source = load(WHEEL_PATH)
	for i in WHEEL_XZ.size():
		var pivot := Node3D.new()
		pivot.name = "Wheel_%d" % i
		pivot.position = Vector3(WHEEL_XZ[i].x, MOUNT_Y - 0.08, WHEEL_XZ[i].y)
		add_child(pivot)
		var spinner := Node3D.new()
		spinner.name = "Spin"
		pivot.add_child(spinner)
		var w: Node3D = _wheel_source.instantiate()
		if WHEEL_XZ[i].x < 0.0:
			w.rotation_degrees.y = 180.0   # dish faces outward on the left side
		spinner.add_child(w)
		_reskin(w)
		wheels.append(pivot)
		_spinners.append(spinner)


## Swap only the body. Wheel pivots and suspension keep their current pose.
func _load_skin() -> void:
	if _loaded_style == variant:
		return
	var path := "res://assets/models/car_hero/car_%s_body.glb" % variant
	if not ResourceLoader.exists(path):
		path = BODY_PATH
	_loaded_style = variant
	if body:
		body.hide()
		body.queue_free()
		_markers.clear()
	_body_source = load(path)
	body = _body_source.instantiate()
	body.name = "Body"
	add_child(body)
	_reskin(body)
	for n in _all(body):
		if n is Marker3D or (n is Node3D and not (n is MeshInstance3D) and n.name.begins_with("Muzzle_")):
			_markers[String(n.name).trim_prefix("Muzzle_")] = n
		elif n is Node3D and n.name.begins_with("Exhaust_"):
			_markers[String(n.name)] = n
	COACHWORK.install(body, variant)


func _all(n: Node) -> Array:
	var out := [n]
	for c in n.get_children():
		out.append_array(_all(c))
	return out


func _reskin(root: Node) -> void:
	for n in _all(root):
		if not (n is MeshInstance3D) or n.mesh == null:
			continue
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for s in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(s)
			var mname := src.resource_name if src else ""
			var m := _material_for(mname)
			if m:
				mi.set_surface_override_material(s, m)


var _mat_cache := {}
func _material_for(mname: String) -> Material:
	if mname == "Paint":
		return _paint_mat
	if _mat_cache.has(mname):
		return _mat_cache[mname]
	var m := StandardMaterial3D.new()
	match mname:
		"Livery":
			m.roughness = 0.33
			m.metallic = 0.45
		"Beacon":
			m.emission_enabled = true
			m.emission_energy_multiplier = 3.2
		"Trim":
			m.albedo_color = Color(0.06, 0.06, 0.065); m.roughness = 0.75; m.metallic = 0.2
		"Chrome":
			m.albedo_color = Color(0.85, 0.85, 0.86); m.roughness = 0.12; m.metallic = 1.0
		"Rubber":
			m.albedo_color = Color(0.035, 0.035, 0.035); m.roughness = 0.92
		"Rim":
			m.albedo_color = FACTORY_RIM; m.roughness = 0.35; m.metallic = 0.9
		"Glass":
			m.albedo_color = Color(0.045, 0.085, 0.11); m.roughness = 0.16; m.metallic = 0.72
		"LightHead":
			m.albedo_color = Color(1.0, 0.95, 0.82); m.emission_enabled = true
			m.emission = Color(1.0, 0.9, 0.7); m.emission_energy_multiplier = 3.0
			_head_mat = m
		"LightTail":
			m.albedo_color = Color(0.5, 0.02, 0.01); m.emission_enabled = true
			m.emission = Color(1.0, 0.06, 0.02); m.emission_energy_multiplier = 1.2
			_tail_mat = m
		"Gunmetal":
			m.albedo_color = Color(0.13, 0.13, 0.14); m.roughness = 0.38; m.metallic = 0.85
		"Armor":
			m.albedo_color = Color(0.34, 0.31, 0.27); m.roughness = 0.62; m.metallic = 0.8
			if ResourceLoader.exists("res://assets/textures/rust_iron/diffuse.jpg"):
				m.albedo_texture = load("res://assets/textures/rust_iron/diffuse.jpg")
				m.uv1_triplanar = true
				m.uv1_scale = Vector3(1.2, 1.2, 1.2)
				m.albedo_color = Color(0.8, 0.75, 0.7)
		_:
			return null
	_mat_cache[mname] = m
	return m


## Switch the whole look. Unknown names fall back to "hero".
func apply_variant(name: String) -> void:
	if night:
		_night_off()
	variant = name if CarRoster.CARS.has(name) else "hero"
	_load_skin()
	var v: Dictionary = VARIANTS.get(variant, VARIANTS.hero)
	_material_for("Rim").albedo_color = FACTORY_RIM
	pearl = false
	_paint_mat.set_shader_parameter("pearl", false)
	_material_for("Livery").albedo_color = {
		"raider": Color("f7ae19"), "desert": Color("ff511c"), "police": Color("efefeb"),
		"scrap": Color("ff971d"), "toxic": Color("a1da22")
	}.get(variant, Color.WHITE)
	var beacon: StandardMaterial3D = _material_for("Beacon")
	beacon.emission = {"police": Color("148dff"), "toxic": Color("a1ff00")}.get(variant, Color("ff7b02"))
	beacon.albedo_color = beacon.emission
	_paint_mat.set_shader_parameter("paint_color", v.paint if VARIANTS.has(variant) else CarRoster.info(variant).accent)
	_paint_mat.set_shader_parameter("stripe_width", v["stripe"])
	_paint_mat.set_shader_parameter("stripe_color", v["stripe_color"])
	_paint_mat.set_shader_parameter("wear", v["wear"])
	var number: int = CarRoster.info(variant).number
	_paint_mat.set_shader_parameter("race_number", number)
	var trim: StandardMaterial3D = _material_for("Trim")
	if trim:
		trim.albedo_color = v["trim"]


## Chosen per seat. All clients may render a remote driver's earned finish.
func set_pearl(enabled: bool) -> void:
	if not enabled:
		apply_variant(variant)
		return
	if night:
		_night_off()
	pearl = true
	set_paint(Color("e8e6d6"))
	_paint_mat.set_shader_parameter("pearl", true)
	_paint_mat.set_shader_parameter("stripe_width", 0.26)
	_paint_mat.set_shader_parameter("stripe_color", Color("16757d"))
	_paint_mat.set_shader_parameter("wear", 0.04)
	_material_for("Livery").albedo_color = Color("e9bb64")


## The garage, in-match miniature, remote replicas and podium share this code.
func set_night(enabled: bool) -> void:
	if not enabled:
		apply_variant(variant)
		return
	if night:
		return
	var path := "res://assets/livery/%s.png" % variant
	if not ResourceLoader.exists(path):
		return
	var sheet := load(path) as Texture2D
	if not sheet:
		return
	if pearl:
		apply_variant(variant)
	_wrap_mat = ShaderMaterial.new()
	_wrap_mat.shader = NIGHT_SHADER
	_wrap_mat.set_shader_parameter("wrap_tex", sheet)
	var dyes: Array = NIGHT.get(variant, [CarRoster.info(variant).accent, FACTORY_RIM])
	_wrap_mat.set_shader_parameter("foil", dyes[0])
	_body_paint(_wrap_mat)
	_material_for("Rim").albedo_color = dyes[1]
	_material_for("Livery").albedo_color = dyes[0]
	night = true


func _night_off() -> void:
	_body_paint(_paint_mat)
	_wrap_mat = null
	_material_for("Rim").albedo_color = FACTORY_RIM
	night = false


func _body_paint(material: ShaderMaterial) -> void:
	for node in _all(body):
		if node is MeshInstance3D and node.mesh:
			for i in node.mesh.get_surface_count():
				var surface: Material = node.mesh.surface_get_material(i)
				if surface and surface.resource_name == "Paint":
					node.set_surface_override_material(i, material)


## Team colors live on the existing per-car materials. A wrap, Pearl's
## iridescence and the underlying body color survive even in mirror matches.
func set_team_accent(color: Color) -> void:
	_material_for("Livery").albedo_color = color
	_material_for("Rim").albedo_color = color
	_material_for("Trim").albedo_color = color.darkened(0.18)
	_material_for("Beacon").albedo_color = color
	_material_for("Beacon").emission = color


## Guests borrow the six mechanics' cars. The stripe, enamel and number
## identify the entrant while the trim and beacon still show their team.
func set_racing_colors(enamel: Color, stripe: Color, number: int) -> void:
	set_paint(enamel)
	_paint_mat.set_shader_parameter("stripe_width", 0.235 if number % 2 else 0.39)
	_paint_mat.set_shader_parameter("stripe_color", stripe)
	_paint_mat.set_shader_parameter("race_number", number)


func set_paint(c: Color) -> void:
	if night:
		apply_variant(variant)
	_paint_mat.set_shader_parameter("paint_color", c)


func get_muzzle(id: String) -> Node3D:
	return _markers.get(id, null)


func _process(delta: float) -> void:
	if COACHWORK.reduced_motion != UserSettings.reduced_motion:
		COACHWORK.sync_motion()
	if car == null:
		return
	var dist: Array = car._wheel_dist
	var radius: float = car.wheel_radius
	for i in wheels.size():
		var pivot := wheels[i]
		if i < dist.size():
			# wheel hub sits where the suspension ray touches minus the tyre radius
			pivot.position.y = MOUNT_Y - (float(dist[i]) - radius)
		if i < 2:
			pivot.rotation.y = lerp_angle(pivot.rotation.y, deg_to_rad(car.steer * 24.0), 1.0 - exp(-14.0 * delta))
	var v: float = car.forward_speed
	_spin = fmod(_spin + v / radius * delta, TAU)
	for s in _spinners:
		s.rotation.x = -_spin
	if _tail_mat:
		var braking: bool = car.throttle < -0.01 or car.handbrake
		_tail_mat.emission_energy_multiplier = lerpf(_tail_mat.emission_energy_multiplier,
			4.5 if braking else 1.2, 1.0 - exp(-18.0 * delta))

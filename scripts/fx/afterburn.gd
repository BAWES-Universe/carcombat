extends MeshInstance3D

## The paired exhaust, emissive wheel trails and hot flecks share one draw.
## A trail uses 12 fixed physics samples, independent of the rendering frame rate.
const COUNT := 12
const JET := preload("res://scripts/shaders/afterburn.gdshader")

static var _surfaces := {}
var _mat := ShaderMaterial.new()
var _centres := PackedVector3Array()
var _spans := PackedVector3Array()
var _port := Vector3(0.45, -0.20, 2.50)
var _car: CarController
var _last_pos := Vector3.ZERO
var _last_heat := 0.0
var _boost := 0.0
var _drift := 0.0
var _charge := 0.0
var _surge := 0.0
var _tail := 0.0
var _firing := false
var _remote_speed := 0.0
var _lamp: OmniLight3D
var _lean := false


func setup(car: CarController) -> void:
	name = "Afterburn"
	_car = car
	_last_pos = car.global_position
	_last_heat = car.heat
	_lean = PostFX.quality() == "performance"
	var visual := car.get_node_or_null("Visual") as CarVisual
	var marker := visual.get_muzzle("Exhaust_R") if visual else null
	if marker:
		_port = car.to_local(marker.global_position)
	_centres.resize(COUNT)
	_spans.resize(COUNT)
	if not _surfaces.has(_lean):
		_surfaces[_lean] = _mesh(6 if _lean else 15)
	mesh = _surfaces[_lean]
	_mat.shader = JET
	_mat.set_shader_parameter("outlet", Vector2(_port.y, _port.z))
	_mat.set_shader_parameter("spacing", _port.x)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -20, Vector3.ONE * 40)
	visibility_range_end = 95.0 if _lean else 145.0
	hide()


static func _mesh(embers: int) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first := 0
	for side in [-1.0, 1.0]:
		for strip in 3 + embers:
			var steps := 18 if strip == 0 else (COUNT - 1 if strip == 1 else 1)
			for i in steps + 1:
				for edge in 2:
					var uv := Vector2(float(edge), float(i) / steps)
					surface.set_uv(uv)
					surface.set_uv2(Vector2(side, strip))
					surface.add_vertex(Vector3(uv.x, 0, uv.y))
				if i < steps:
					for index in [0, 1, 2, 1, 3, 2]:
						surface.add_index(first + index)
				first += 2
	return surface.commit()


func _physics_process(delta: float) -> void:
	var xf := _car.global_transform
	var shift := xf.origin - _last_pos
	_last_pos = xf.origin
	var jump := _car.heat - _last_heat
	_last_heat = _car.heat
	var remote := _car.input_source is RemoteCarInput
	# A remote may move a whole render frame between two local physics ticks.
	var discontinuity := 9.0 if remote else 4.0
	var reset := shift.length_squared() > discontinuity * discontinuity or not _car.is_visible_in_tree() or not _car.input_enabled
	var active := _car.nitro_active and _car.input_enabled
	if active and not _firing:
		_surge = 1.0
	_firing = active
	# Pickup-sized gains only. An idle car at the kickoff should not look boosted.
	if jump > 8.0 and _car.speed_kmh > 4.0 and not reset:
		_charge = 1.0
	_charge = maxf(0.0, _charge - delta * 2.5)
	_surge = maxf(0.0, _surge - delta * 3.5)
	_boost = move_toward(_boost, float(active), delta * (15.0 if active else 7.0))
	var sliding := _car.drifting and (_car.handbrake or absf(_car.steer) > 0.15)
	_drift = move_toward(_drift, float(sliding), delta * (10.0 if sliding else 4.5))
	# Network snapshots carry velocity, not nitro. Only show the wake at high speed.
	var speed := _car.speed_kmh / 3.6
	if remote:
		_remote_speed = lerpf(_remote_speed, shift.length() / delta, 1.0 - exp(-6.0 * delta))
		speed = _remote_speed
	var wake := smoothstep(44.0, 59.0, speed) * 0.66
	_tail = move_toward(_tail, maxf(wake, maxf(_boost, _drift)), delta * 7.0)
	if reset:
		_remote_speed = 0.0
		_surge = 0.0
		_tail = 0.0
		_charge = 0.0
		_boost = 0.0
		_drift = 0.0
	if _tail + _charge + _boost + _drift <= 0.001:
		visible = false
		return
	# Record each pair at its source, so a drift into boost moves the start
	# of the trail from the tyre contact patches to the ports, not its history.
	var slide := _drift * (1.0 - _boost)
	var middle := xf * Vector3(0.0, _port.y, _port.z).lerp(Vector3(0, -0.43, 1.58), slide)
	var half := xf.basis.x * lerpf(_port.x, 0.94, slide)
	if not visible:
		_centres.fill(middle)
		_spans.fill(half)
		visible = true
	for i in range(COUNT - 1, 0, -1):
		_centres[i] = _centres[i - 1]
		_spans[i] = _spans[i - 1]
	_centres[0] = middle
	_spans[0] = half
	_mat.set_shader_parameter("center", _centres)
	_mat.set_shader_parameter("across", _spans)
	_mat.set_shader_parameter("fast", minf(speed / 60.0, 1.0))
	_mat.set_shader_parameter("boost", _boost)
	_mat.set_shader_parameter("surge", _surge)
	_mat.set_shader_parameter("drift", _drift)
	_mat.set_shader_parameter("charge", _charge)
	_mat.set_shader_parameter("tail", _tail)
	# One local shadowless light casts the jets' colour on nearby asphalt and walls.
	if not _lean and not _lamp and (_car.name == "Car" or _car.active_input().is_local_human()):
		_lamp = OmniLight3D.new()
		_lamp.position = Vector3(0, 0.0, _port.z + 0.56)
		_lamp.omni_range = 3.1
		add_child(_lamp)
	if _lamp:
		_lamp.light_color = Color("ff770c").lerp(Color("00deff"), _boost)
		_lamp.light_energy = _boost * 2.0 + _surge * 1.5 + _charge * 2.0 + _drift * 0.7
		_lamp.visible = _lamp.light_energy > 0.0

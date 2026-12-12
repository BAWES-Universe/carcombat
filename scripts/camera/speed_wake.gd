extends CanvasLayer

## Per-camera and clipped by that seat's viewport. Short perspective streaks
## occupy the edges only, underneath the HUD. No screen texture or blur pass.
var _ink := ShaderMaterial.new()
var _clock := 0.0
var _flash := 0.0
var _boost := 0.0
var _last := false
var _offset := Vector2.ZERO


func _ready() -> void:
	name = "SpeedWake"
	layer = 1
	var lines := MultiMesh.new()
	lines.transform_format = MultiMesh.TRANSFORM_2D
	lines.use_custom_data = true
	lines.mesh = QuadMesh.new()
	lines.instance_count = 16 if PostFX.quality() == "performance" else 30
	for i in lines.instance_count:
		lines.set_instance_transform_2d(i, Transform2D.IDENTITY)
		# Destination, speed, phase. No gameplay RNG consumed.
		lines.set_instance_custom_data(i, Color(i % 2, fposmod(0.2123 * i + 0.27, 1.0),
			fposmod(0.381966 * i, 1.0), fposmod(0.327 * i, 1.0)))
	var canvas := MultiMeshInstance2D.new()
	canvas.multimesh = lines
	_ink.shader = preload("res://scripts/shaders/speed_wake.gdshader")
	canvas.material = _ink
	add_child(canvas)
	get_viewport().size_changed.connect(_layout)
	_layout()
	hide()


func _layout() -> void:
	_ink.set_shader_parameter("extent", get_viewport().get_visible_rect().size.max(Vector2.ONE))


func clear() -> void:
	hide()
	_flash = 0.0
	_boost = 0.0
	_last = false
	_offset = Vector2.ZERO


## A quick push on ignition settles to a sustained, smaller FOV increase.
## Pulse and sustain are bounded even if the player feathers the button.
func advance(camera: Camera3D, car: CarController, dt: float) -> float:
	if not camera.current or not car or not car.is_visible_in_tree() or UserSettings.reduced_motion:
		clear()
		return 0.0
	var burning := car.nitro_active and car.input_enabled
	if burning and not _last:
		_flash = 1.0
	_last = burning
	_boost = lerpf(_boost, float(burning), 1.0 - exp(-(22.0 if burning else 7.5) * dt))
	_flash = maxf(0.0, _flash - dt * 3.6)
	var velocity := camera.global_basis.transposed() * car.linear_velocity
	var speed := velocity.length()
	var toward := clampf(-velocity.z / maxf(1.0, speed), 0.0, 1.0)
	var slip := Vector2(velocity.x, -velocity.y).limit_length(15.0) * 0.01
	_offset = _offset.lerp(slip, 1.0 - exp(-7.0 * dt))
	var thrust := _boost * (0.42 + minf(0.58, speed / 100.0))
	var level := maxf(thrust, smoothstep(43.0, 60.0, speed) * 0.57) * toward
	visible = level > 0.04
	if visible:
		_clock = fmod(_clock + dt * (1.0 + level * 1.5), 1000.0)
		_ink.set_shader_parameter("elapsed", _clock)
		_ink.set_shader_parameter("vanishing", Vector2(0.5, 0.46) + _offset)
		_ink.set_shader_parameter("flash", _flash)
		_ink.set_shader_parameter("strength", level)
	return _boost * (3.8 + 4.5 * _flash)

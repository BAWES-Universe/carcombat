extends SceneTree
# Dev-tools proof: the overlay's tuning round-trips through a text resource on disk.
# Usage: godot --headless --path . -s tools/devtools_test.gd
# Exit code = number of failed assertions.

const TUNING_PATH := "res://config/car_tuning.tres"

var _scene = null
var _dev = null
var _car = null
var _frames := 0
var _fails := 0
var _original_turn_rate := 0.0


func _initialize() -> void:
	var packed: PackedScene = load("res://main.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	print("DEVTOOLS_START")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > 600:
		print("DEVTOOLS_FAIL timeout")
		quit(9)
		return true

	if _dev == null:
		_dev = _scene.get_node_or_null("DevOverlay")
		_car = get_first_node_in_group("car")
		if _dev == null or _car == null:
			return false
		return _run_once()
	return true


func _run_once() -> bool:
	_original_turn_rate = _car.turn_rate

	_check("car picks up tuning on start", absf(_car.turn_rate - _dev.tuning.turn_rate) < 0.001)

	_dev.tuning.set("turn_rate", 6.5)
	_car.apply_tuning(_dev.tuning)
	_check("live apply reaches the car", absf(_car.turn_rate - 6.5) < 0.001)

	var saved: bool = _dev.save_tuning()
	_check("save returns OK", saved)
	_check("file exists on disk", FileAccess.file_exists(TUNING_PATH))

	var f := FileAccess.open(TUNING_PATH, FileAccess.READ)
	var text := f.get_as_text() if f else ""
	_check("saved file is text and carries the value", text.contains("turn_rate") and text.contains("6.5"))

	# Round-trip: reload from disk into a fresh resource.
	_dev.tuning = load(TUNING_PATH)
	_check("reload reads the saved value", absf(float(_dev.tuning.get("turn_rate")) - 6.5) < 0.001)

	# Restore the project to its authored value so the test leaves no residue.
	_dev.tuning.set("turn_rate", _original_turn_rate)
	_dev.save_tuning()
	_car.apply_tuning(_dev.tuning)
	_check("restored to authored value", absf(_car.turn_rate - _original_turn_rate) < 0.001)

	print("DEVTOOLS_DONE fails=", _fails)
	quit(_fails)
	return true


func _check(label: String, ok: bool) -> void:
	if ok:
		print("  PASS ", label)
	else:
		print("  FAIL ", label)
		_fails += 1

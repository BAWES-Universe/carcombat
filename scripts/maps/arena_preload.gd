extends Node
## The Garage has time to read the next arena's heavy, dynamically loaded
## resources. Hold only these references across scene replacement. The usual
## load() calls then hit Godot's cache. Don't create a second world, change
## MapRegistry.current, start audio, or delay a player who confirms at once.
const SURFACE := preload("res://scripts/world/frontier_surface.gd")
const MATERIAL := preload("res://scripts/world/frontier_material.gd")
const LIGHT := preload("res://scripts/world/gulf_light.gd")
const LIMIT := 2
var _panel: Node
var _arena := ""
var _wait := 0.0
var _wanted: Array[String] = []
var _handoff := false
var _waiting: Array[String] = []
var _pending: Array[ReadJob] = []
var _keep: Array[Resource] = []


# Godot 4.6.3 can leave zero-reference ObjectDB entries behind after
# repeated load_threaded_get_status / load_threaded_get cycles. Give each
# read its own result slot. Only the main thread touches the scene or
# queues, and it reads the result only after joining the completed job.
class ReadJob extends RefCounted:
	var path: String
	var task: int
	var result: Resource

	func _init(file: String) -> void:
		path = file

	func read() -> void:
		result = ResourceLoader.load(path)


# Instances retain their meshes but not their PackedScenes. Keep the
# seven small GLBs through the entire grid spawn, including duplicates.
static func grid() -> Array[String]:
	var models: Array[String] = [CarVisual.WHEEL_PATH]
	for variant in CarRoster.ORDER:
		models.append("res://assets/models/car_hero/car_%s_body.glb" % variant)
	return models


# Only include resources loaded at run time. Most small arenas already keep
# their static dependencies alive through the menu's MapDef.
static func paths(id: String, lean: bool) -> Array[String]:
	var list: Array[String] = []
	if not MapRegistry.has(id):
		return list
	if id in LIGHT.PROFILES:
		list.append(LIGHT.panorama(id))
	elif id == "junkyard":
		list.append("res://assets/hdri/sunset_puresky_2k.hdr")
		for name in ["old_tyre", "barrel_03", "portable_generator", "wooden_crate_01"]:
			list.append("res://assets/models/%s/%s.gltf" % [name, name])
	list.append_array(grid())
	if id not in ["wafra", "jal"]:
		return list
	list.append(SURFACE.TILES % [id, SURFACE.tile_size(id, lean)])
	list.append(SURFACE.CACHE % id)
	list.append("res://assets/textures/frontier_flora.png")
	list.append_array(MATERIAL.textures(id == "jal", lean).values())
	if lean:
		list.append(MATERIAL.DIR + "cliff_side_diff_1k.jpg")
	if id == "wafra":
		list.append(MATERIAL.DIR + "rock_face_03_diff_1k.jpg")
	for name in preload("res://scripts/world/rock_survey.gd").NAMES:
		list.append(MATERIAL.DIR + name + ".obj")
	for kind in ["camp", "farm", "pump", "dhow"]:
		if kind != "dhow" or id == "jal":
			list.append(MATERIAL.DIR + "roadside_" + kind + ".res")
	return list


func begin(panel: Node, id: String, delay := 0.0) -> void:
	_attach(panel)
	select(id, delay)


func handoff(panel: CanvasLayer, id: String) -> void:
	# Transfer the active queue, including any in-flight jobs. An immediate
	# Confirm during the Play hover delay should kick off the reads now.
	_panel = panel
	select(id)
	_wait = 0.0


func begin_grid(panel: CanvasLayer) -> void:
	# The arena is already live when the network lobby attaches. Only
	# preload vehicles that may be requested by incoming seat rows.
	_attach(panel)
	_wanted = grid()
	_waiting = _wanted.duplicate()


func _attach(panel: Node) -> void:
	_panel = panel
	process_mode = PROCESS_MODE_ALWAYS
	# A child of the Garage would be freed before the new scene's _ready.
	panel.get_tree().root.add_child.call_deferred(self)


func select(id: String, delay := 0.0) -> void:
	if _arena == id:
		return
	_arena = id
	_wait = delay
	_wanted = paths(id, PostFX.light_terrain())
	_waiting = _wanted.duplicate()
	for job in _pending:
		_waiting.erase(job.path)
	_keep.clear()


func _visible() -> bool:
	if _wanted.is_empty() or not is_instance_valid(_panel) or not _panel.is_inside_tree():
		return false
	if _panel is CanvasItem:
		return _panel.is_visible_in_tree()
	return _panel is CanvasLayer and _panel.visible


func _process(delta: float) -> void:
	var active := _visible()
	for i in range(_pending.size() - 1, -1, -1):
		var job := _pending[i]
		if not WorkerThreadPool.is_task_completed(job.task):
			continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		_pending.remove_at(i)
		if active and job.result and job.path in _wanted:
			_keep.append(job.result)
	# Drain in-flight requests even on Back. Never wait on a loading resource.
	if not active:
		# There can be one idle frame with no current_scene between exit
		# and enter. Keep the cache through the replacement's _ready.
		if _handoff and _pending.is_empty():
			queue_free()
		_handoff = true
		return
	_handoff = false
	if _waiting.is_empty():
		return
	_wait -= delta
	if _wait > 0:
		return
	while _pending.size() < LIMIT and not _waiting.is_empty():
		var path: String = _waiting.pop_front()
		if ResourceLoader.exists(path):
			var job := ReadJob.new(path)
			job.task = WorkerThreadPool.add_task(job.read)
			_pending.append(job)


func _exit_tree() -> void:
	# Back and scene changes drain asynchronously above. Only shutting
	# down the whole tree mid-read can reach here with work outstanding.
	for job in _pending:
		WorkerThreadPool.wait_for_task_completion(job.task)
	_pending.clear()

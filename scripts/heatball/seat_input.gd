extends LocalCarInput
class_name SeatInput

## Split driving, camera, weapons, prompts and haptics share this assignment.
## One pad starts on P2, leaving keyboard and mouse available to P1.
var split: bool
var _pair: Array[int] = []


func _init(index: int, shared: bool, previous: Array = []) -> void:
	super()
	seat = index
	split = shared
	if split:
		_pair = assign(Input.get_connected_joypads(), previous)


## Preserve every connected driver's seat across hotplug and rematches.
static func allocate(pads: Array, previous: Array) -> Array[int]:
	var pair: Array[int] = [-1, -1]
	for i in mini(2, previous.size()):
		if previous[i] in pads and not pair.has(previous[i]):
			pair[i] = previous[i]
	if pads.size() == 1 and pair == [-1, -1]:
		pair[1] = pads[0]
		return pair
	for id in pads:
		var vacancy := pair.find(-1)
		if vacancy < 0:
			break
		if not pair.has(id):
			pair[vacancy] = id
	return pair


static func assign(pads: Array, previous: Array) -> Array[int]:
	var next := allocate(pads, previous)
	UITheme.PADS.paired(next)
	return next


## Camera targets can become bots (or the other player) while spectating.
## Always bind controls, remap previews and haptics to the original car.
static func local_car(game: GameMode, index: int) -> CarController:
	if index == 0:
		return game.player_car
	var views = game.get("cameras")
	if not views is Array or index >= views.size():
		return null
	if not game.options.has("online"):
		if game.mode_id() == "heatball":
			return game.cars[game.seats[index]]
		if game.mode_id() == "rush":
			return game.cars[index]
	return game.seats[index].car


static func missing_pad(game: GameMode) -> bool:
	if game.options.has("online") or game.options.get("player_autopilot", false):
		return false
	var second := local_car(game, 1)
	if not second:
		return false
	var driver := second.input_source as LocalCarInput
	return driver != null and driver.device() < 0


func _on_devices(id: int, connected: bool) -> void:
	if not split:
		super(id, connected)
		return
	var old := device()
	_pair = assign(Input.get_connected_joypads(), _pair)
	if old != device():
		clear_edges()


func device() -> int:
	return _pair[seat] if split else super()


func accepts(event: InputEvent) -> bool:
	if split and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return event.device >= 0 and event.device == device()
	return super(event)

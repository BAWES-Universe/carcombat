extends CanvasLayer
## Non-blocking live deployment. Both seats share the same go signal.
const D := preload("res://scripts/ui/race_instruments.gd")
var game
var panel := Control.new()
var _tick := -1
var _go := 0.0
var _voice := AudioStreamPlayer.new()


func _init(owner_game) -> void:
	game = owner_game
	layer = 7
	name = "RollingStart"


func _ready() -> void:
	hide()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.draw.connect(_draw)
	add_child(panel)
	_voice.bus = "SFX"
	_voice.volume_db = -7
	add_child(_voice)


func _process(delta: float) -> void:
	if game.state != MatchState.LIVE:
		hide()
		_go = 0
		_tick = -1
		return
	var count := ceili(game.ceasefire_left())
	if count != _tick and count <= 3 and _tick > 0:
		if AudioDirector.playback_enabled():
			_voice.stream = AudioDirector.load_stream("heatball_kickoff" if count == 0 else "heatball_tick")
			_voice.play()
		if count == 0:
			_go = 1.1
	_tick = count
	_go = maxf(0.0, _go - delta)
	visible = count > 0 or _go > 0
	if visible:
		panel.queue_redraw()


func _draw() -> void:
	var scale := minf(panel.size.x / 1280, panel.size.y / 720)
	if scale <= 0:
		return
	var split: bool = (game.mode_id() == "clash" or (game is OnlineMode and game.couch_session))
	var pos := Vector2(panel.size.x * 0.5, panel.size.y * 0.5 if split else scale * 101)
	panel.draw_set_transform(pos, 0, Vector2.ONE * scale)
	if _tick == 0:
		D.field(panel, Rect2(-128, -21, 256, 42), D.CYAN)
		D.label(panel, Vector2.ZERO, "WEAPONS LIVE", 26, D.INK)
		return
	var col := D.GOLD if _tick > 3 else D.HOT
	D.field(panel, Rect2(-186, -23, 372, 46), D.PANEL)
	D.plate(panel, Rect2(-185, -23, 66, 46), col, col.darkened(0.09))
	D.label(panel, Vector2(-152, -1), "%02d" % _tick, 32, D.INK)
	D.label(panel, Vector2(27, -9), "TAKE POSITION", 21, D.IVORY)
	D.label(panel, Vector2(27, 9), "WEAPONS AND PICKUPS LOCKED", 15, col, D.SMALL)
	var fraction := clampf(game.ceasefire_left() / game.deployment_time(), 0, 1)
	panel.draw_rect(Rect2(-122, 20, 298 * fraction, 3), col)

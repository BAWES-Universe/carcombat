extends OnlineUpgrades

## Reuse the same costs, input actions and reducer checks as solo. Keep each
## driver's upgrades between their health and weapon clusters.
var seat_index := 0


func _ready() -> void:
	super._ready()
	# The mouse belongs to the first driver, including while the cursor is free.
	if seat_index == 1:
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _seat() -> LocalCarInput:
	return get_parent().seats[seat_index].car.input_source as LocalCarInput


func _draw() -> void:
	var scale := minf(_overlay.size.x / 1280, _overlay.size.y / 720)
	var cash := salvage()
	_tiles.clear()
	if scale <= 0 or (cash == 0 and level("armor") + level("speed") + level("firepower") == 0):
		return
	var seat := _seat()
	var origin := Vector2(_overlay.size.x * 0.5 - 25 * scale, _overlay.size.y * 0.5 * (seat_index + 1) - 54 * scale)
	_overlay.draw_set_transform(origin, 0, Vector2.ONE * scale)
	D.field(_overlay, Rect2(-239, -22, 74, 44), D.INK)
	LABELS.draw(_overlay, "salvage", Vector2(-223, 0), 13)
	D.label(_overlay, Vector2(-193, 0), str(cash), 21, D.GOLD)
	for i in STATS.size():
		var key: String = STATS[i]
		var point := Vector2(-106 + 115 * i, 0)
		var rect := Rect2(point - Vector2(56, 22), Vector2(112, 44))
		_tiles.append(Rect2(origin + rect.position * scale, rect.size * scale))
		var rank := level(key)
		var col: Color = COLORS[key]
		var enabled := can_buy(key)
		D.field(_overlay, rect, D.INK.lightened(0.15 if enabled else 0.0))
		UITheme.PADS.draw_key(_overlay, point - Vector2(35, 0), seat.label(ACTIONS[i]), col if enabled else D.STEEL, 20)
		D.label(_overlay, point + Vector2(14, -9), NAMES[i], 16, col)
		var price := str(cost(rank)) if rank < MAX_LEVEL else "MAX"
		D.label(_overlay, point + Vector2(14, 9), "L%d  /  %s" % [rank, price], 16, D.GOLD if enabled else D.IVORY)

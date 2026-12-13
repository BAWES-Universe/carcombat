extends "res://scripts/ui/clash_hud.gd"

## Share the established two-seat weapons, controls and targeting. Only two
## personal scores belong on the seam, even in a 32-car royale.
const DUOS := preload("res://scripts/game/duos.gd")
var _notice := ""
var _until := 0


func note(value: String) -> void:
	_notice = value
	_until = Time.get_ticks_msec() + 2400


func _draw() -> void:
	if game.state not in [GameMode.COUNTDOWN, GameMode.PLAYING]:
		return
	var factor := minf(_ui.size.x / 1280, _ui.size.y / 720)
	if factor <= 0:
		return
	var screen := _ui.size / factor
	var mid := screen * 0.5
	for i in 2:
		_ui.draw_set_transform(Vector2(0, i * _ui.size.y * 0.5), 0, Vector2.ONE * factor)
		_view(i, Vector2(screen.x, mid.y))
		if game.storm and game.state == GameMode.PLAYING:
			_exposure(i, mid.x)
			if game.mode_id() == "duos":
				DUOS.draw(_ui, game, game.seats[i], Vector2(mid.x, 28))
	_ui.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * factor)
	_ui.draw_rect(Rect2(0, mid.y - 2, screen.x, 4), D.INK)
	if game.session.resyncing or game.couch_session.resyncing or Time.get_ticks_msec() < _until:
		D.field(_ui, Rect2(mid - Vector2(215, 19), Vector2(430, 38)))
		var text := _notice
		if game.session.resyncing or game.couch_session.resyncing:
			text = "RECONNECTING" if game.session.resyncing else "P2  /  RECONNECTING"
		D.label(_ui, mid, text, 23, D.GOLD)
		return
	if game._deployment_hud and game._deployment_hud.visible:
		return
	var seconds := ceili(maxf(0, game.time_left))
	var middle := "%d:%02d" % [seconds / 60, seconds % 60]
	if game.storm:
		var living: Array = game.storm.survivors()
		var count := "%02d DUOS" % DUOS.teams_alive(living) if game.mode_id() == "duos" else "%02d ALIVE" % living.size()
		middle = "%s   /   %s %02ds" % [count,
			"CLOSING" if game.storm.closing else "EYE IN", ceili(maxf(0, game.storm.remaining))]
	elif game.bounty:
		middle += "   /   BOUNTY"
	elif game.mode_id() == "team_deathmatch":
		var gm = game.session.game_match()
		var goal := "FIRST TO %d" % gm.kill_target if gm else "TEAM BATTLE"
		_team_strip(mid, middle, goal, OnlineMode.team_scores(game.combatants),
			["ORANGE", "BLUE"], [OnlineMode.TEAM_COLORS[1], OnlineMode.TEAM_COLORS[2]])
		return
	D.field(_ui, Rect2(mid - Vector2(152, 18), Vector2(304, 36)))
	D.label(_ui, mid, middle, 23, D.IVORY)
	for i in 2:
		var person: Combatant = game.seats[i]
		var mark := mid + Vector2(-225 if i == 0 else 225, 0)
		var score: int = game.score_for(person) if game.bounty else person.kills
		D.field(_ui, Rect2(mark - Vector2(70, 18), Vector2(140, 36)))
		D.label(_ui, mark, "P%d   /   %02d %s" % [i + 1, score, "PTS" if game.bounty else "KO"], 20, person.color.lightened(0.28))


func _exposure(i: int, center_x: float) -> void:
	var driver: Combatant = game.seats[i]
	if not driver.alive:
		var subject = game.storm.watching if i == 0 else game.storm.watching_guest
		if is_instance_valid(subject):
			D.label(_ui, Vector2(center_x, 96), "WATCHING  /  " + subject.display_name, 21, D.GOLD, null, 3)
		return
	var outside: float = game.storm.distance_outside(driver.car.global_position)
	if outside > 0:
		D.field(_ui, Rect2(24, 42, 248, 37), D.ALERT)
		D.label(_ui, Vector2(148, 60), "REACH SAFETY   /   %d M" % ceili(outside), 21, D.IVORY)

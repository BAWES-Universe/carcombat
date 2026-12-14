extends RefCounted
## Dust Crown Duos. MatchPlayer owns life and DuosRescue owns the interaction.
## Never predict a revive or award a kill when the chassis first cuts out.
const D := preload("res://scripts/ui/race_instruments.gd")
const TEAL := Color("73fada")
const RESCUE := Color("ffd852")
const DOWN := &"duos_stranded"


static func color(team: int) -> Color:
	# Golden-angle spacing keeps consecutive squads visually distinct.
	return Color.from_hsv(fposmod(0.45 + 0.618034 * (team - 1), 1.0), 0.69, 1.0)


static func partner(game, person):
	for other in game.combatants:
		if Combatant.allied(person, other):
			return other
	return null


static func teams_alive(living: Array) -> int:
	var teams := {}
	for person in living:
		teams[person.team] = true
	return teams.size()


static func pair(primary: NetSession, guest: NetSession) -> bool:
	var a := primary.client.reducers.duos_partner(primary.match_id, guest.mp_id)
	var b := guest.client.reducers.duos_partner(guest.match_id, primary.mp_id)
	await a.wait_for_response(8.0)
	await b.wait_for_response(8.0)
	return a.is_ok() and b.is_ok()


static func strand(c: Combatant) -> void:
	var smoke := CombatFX.trail("smoke")
	smoke.position = Vector3(0, 1.1, -0.9)
	c.car.add_child(smoke)
	c.set_meta(DOWN, {"layer": c.car.collision_layer, "mask": c.car.collision_mask,
		"frozen": c.car.freeze, "smoke": smoke})
	c.alive = false
	c.read_player_input = false
	c.want_mg = false
	c.want_rocket = false
	c.car.input_enabled = false
	c.car.freeze = true
	c.car.linear_velocity = Vector3.ZERO
	c.car.angular_velocity = Vector3.ZERO
	c.car.collision_layer = 0
	c.car.collision_mask = 0
	c._tag_visible(false)


static func update(game, c: Combatant, row) -> void:
	if not row.alive and row.deaths == 0 and row.respawn_at.is_some():
		if c.has_meta(DOWN):
			return
		strand(c)
		var pose = game.session.car_state(row.id)
		if pose:
			c.car.global_position = Vector3(pose.x, pose.y, pose.z)
		if c.team == game.player.team:
			AudioDirector.play_sfx("impact_metal", Vector3.ZERO, -3.0, 0.7)
	elif row.alive and c.has_meta(DOWN):
		release(c)
		c.alive = true
		c._tag_visible(true)
		var driver = game._driver_for(c)
		if driver:
			driver.forget_pose()
			var pose = game.session.car_state(row.id)
			if pose:
				driver.sync_pose(pose, true)
			var menu = game.main.get_node_or_null("MatchMenu")
			var controls: bool = not (driver.link.resyncing or game.session.resyncing or (menu and menu.visible))
			c.read_player_input = controls and not game.options.get("player_autopilot", false)
			c.car.input_enabled = controls
		if c.team == game.player.team:
			AudioDirector.play_sfx("pickup_power", Vector3.ZERO, -2.0, 1.12)


static func release(c: Combatant) -> void:
	if not c.has_meta(DOWN):
		return
	var old: Dictionary = c.get_meta(DOWN)
	old.smoke.queue_free()
	c.car.collision_layer = old.layer
	c.car.collision_mask = old.mask
	c.car.freeze = old.frozen
	c.remove_meta(DOWN)


## One seat-local HUD strip. Display the real rescue clock, including resets
## on leaving the radius. The chart points to the disabled partner as well.
static func draw(ui: Control, game, person: Combatant, center: Vector2) -> void:
	var ally = partner(game, person)
	if not ally:
		return
	var distance := ceili(person.car.global_position.distance_to(ally.car.global_position))
	var target: Combatant = person if person.has_meta(DOWN) else ally
	var mine := target == person
	var left := 0
	var progress := 0.0
	var active := false
	var holding := false
	if game.get("session"):
		var rescue = game.session.client.db.duos_rescue.first_by_mp_id(target.net_id)
		if rescue:
			active = true
			var now: int = game._now_us()
			left = maxi(0, ceili((int(rescue.deadline) - now) / 1_000_000.0))
			holding = rescue.started.is_some()
			if holding:
				progress = clampf((now - int(rescue.started.unwrap())) / 3_000_000.0, 0.0, 1.0)
	elif game.rescues.pending.has(target.net_id):
		var row: Dictionary = game.rescues.pending[target.net_id]
		active = true
		left = ceili(row.remaining)
		progress = row.held / game.rescues.HOLD
		holding = progress > 0.0
	var tint := TEAL
	var line := ""
	var value := 0.0
	if active:
		tint = RESCUE
		if holding:
			tint = TEAL
			value = progress
			line = "REVIVING   /   HOLD POSITION" if not mine else "RESTARTING   /   PARTNER IN RANGE"
		else:
			value = clampf(left / 20.0, 0.0, 1.0)
			if mine:
				line = "DOWN   /   PARTNER %d M   /   %02d S" % [distance, left]
			else:
				line = "PARK WITHIN 10 M   /   %d M   /   %02d S" % [distance, left]
	elif person.alive:
		line = "DUO %02d   /   %s" % [person.team, str(ally.display_name).left(13)]
		if ally.alive:
			line += "   /   %d M" % distance
			value = clampf(ally.health / ally.max_health, 0.0, 1.0)
		else:
			line += "   /   OUT"
			tint = D.STEEL
	else:
		return
	var rect := Rect2(center - Vector2(162, 18), Vector2(324, 36))
	D.field(ui, rect, Color("121d2be8"), 9)
	D.label(ui, center - Vector2(0, 2), line, 18, tint)
	ui.draw_line(rect.end - Vector2(321, 2), rect.end - Vector2(3, 2), Color(tint, 0.2), 3)
	var origin := rect.end - Vector2(321, 2)
	ui.draw_line(origin, origin + Vector2(318 * value, 0), tint, 3)

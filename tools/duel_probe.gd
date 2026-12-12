extends SceneTree
## godot --headless --fixed-fps 60 -s tools/duel_probe.gd -- 965
## Unforced autoplay. Record timing without making the exact outcome a CI gate.
const NIGHT := preload("res://scripts/game/night_shift.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var failures := 0
	for id in CarRoster.ORDER:
		var opts := NIGHT.duel(id)
		opts.player_autopilot = true
		opts.career = false
		opts.hitstop = false
		opts.seed = 965 if args.is_empty() else int(args[0])
		MatchMenu.launch(self, opts)
		await scene_changed
		var g = current_scene.game
		var home = g.player
		var away = g.bots[0]
		var first_hit := -1.0
		var recovery := 0
		for frame in 120 * 60:
			if g.state == GameMode.ENDED:
				break
			await physics_frame
			if g.state == GameMode.PLAYING and first_hit < 0 and g.damage_score(home) + g.damage_score(away) > 0:
				first_hit = g.round_time - g.time_left
		if g.state != GameMode.ENDED or first_hit < 0:
			failures += 1
		for driver in [home, away]:
			recovery += driver.car.get_node("Brain").unstick_resets
		print("DUEL %s seed=%d %.2fs hit=%.2fs KOs=%d-%d damage=%d-%d winner=%s recoveries=%d" % [
			g.map.id, opts.seed, g.round_time - g.time_left, first_hit, home.kills, away.kills,
			g.damage_score(home), g.damage_score(away), g.winner.display_name if g.winner else "DRAW", recovery])
		unload_current_scene()
		await process_frame
		await process_frame
	print("DUELS_DONE failures=", failures)
	quit(failures)

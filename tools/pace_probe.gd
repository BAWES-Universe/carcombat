extends SceneTree
## Measure complete matches at ordinary physics speed. Use the same external script
## in either checkout: godot --headless --fixed-fps 60 -s tools/pace_probe.gd -- royale safat 965 44 212
var world
var first_ko := -1.0
var first_hit := -1.0
var halfway := -1.0
var pickups := 0
var opening_kos := 0


func _initialize() -> void:
	_run.call_deferred()


func _damage(_info: Dictionary) -> void:
	if first_hit < 0:
		first_hit = world.game.round_time - world.game.time_left


func _ko(_victim, _killer, _kind) -> void:
	var t: float = world.game.round_time - world.game.time_left
	if first_ko < 0:
		first_ko = t
	if t < 30:
		opening_kos += 1


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		print("Provide mode, map id and one or more seeds")
		quit(2)
		return
	for i in range(2, args.size()):
		first_ko = -1
		first_hit = -1
		halfway = -1
		opening_kos = 0
		pickups = 0
		world = load("res://main.tscn").instantiate()
		world.game_options = {"mode": args[0], "map": args[1], "seed": int(args[i]), "autostart": true,
			"player_autopilot": true, "hitstop": false, "career": false}
		root.add_child(world)
		var g = world.game
		if g.map.id != args[1] or g.mode_id() != args[0]:
			push_error("Unknown map or playlist")
			quit(1)
			return
		world.get_node("AudioDirector").queue_free()
		for c in g.combatants:
			c.hit_taken.connect(_damage)
			c.died.connect(_ko)
		g.pickups.picked.connect(func(_k, _c, _p): pickups += 1)
		var elapsed := 0.0
		var next := 30
		while g.state != g.ENDED:
			await process_frame
			if g.state != g.PLAYING:
				continue
			elapsed = g.flow.time_in_state
			if elapsed > g.round_time + 2:
				quit(3)
				return
			if elapsed >= next or (args[0] == "royale" and halfway < 0 and g.kill_log.size() >= g.combatants.size() / 2):
				var alive := 0
				for c in g.combatants:
					alive += int(c.alive)
				if args[0] == "royale" and halfway < 0 and alive * 2 <= g.combatants.size():
					halfway = elapsed
				if elapsed >= next:
					print("PACE ", args[i], " ", next, "s alive=", alive, " KOs=", g.kill_log.size(), " pads=", pickups)
					next += 30
		print("MATCH ", JSON.stringify({"mode": args[0], "map": args[1], "seed": int(args[i]),
			"cars": g.combatants.size(), "live": snappedf(g.round_time - g.time_left, 0.1), "first_hit": snappedf(first_hit, 0.1),
			"first_ko": snappedf(first_ko, 0.1), "half": snappedf(halfway, 0.1), "ko_30": opening_kos,
			"kos": g.kill_log.size(), "pickups": pickups, "winner": g.winner.display_name}))
		world.queue_free()
		await process_frame
		await process_frame
	quit()

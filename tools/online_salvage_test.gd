extends SceneTree
## Start two headless clients against a disposable local carcombat server. Pass
## -- --join to the second client. The visitor wrecks, host collects and spends,
## both must receive the same server-issued speed tier and see the drop disappear.
var world
var visitor := false
var teams := false
var elapsed := 0.0
var live := 0.0
var readied := false
var wrecked := false
var saw_drop := false
var purchased := false
var verified := 0.0


func _initialize() -> void:
	teams = "--teams" in OS.get_cmdline_user_args()
	visitor = "--join" in OS.get_cmdline_user_args()
	world = load("res://main.tscn").instantiate()
	world.game_options = {
		"map": "furnace",
		"online":
		{
			"mode": "team_deathmatch" if teams else "deathmatch",
			"create": not visitor,
			"one_time_token": true,
			"host": "http://127.0.0.1:3000",
			"database": "carcombat"
		}
	}
	root.add_child(world)


func _physics_process(dt: float) -> bool:
	elapsed += dt
	if elapsed > 45:
		print(
			"FAIL server salvage timeout, visitor=",
			visitor,
			" live=",
			live,
			" saw_drop=",
			saw_drop,
			" purchased=",
			purchased
		)
		quit(1)
		return true
	var g: OnlineMode = world.game
	if g and g.session.match_id and not readied and g.lobby.me() and g.remotes.size() > 0:
		g.lobby.set_ready(true)
		readied = true
	if not g or g.state != GameMode.PLAYING or g.remotes.is_empty():
		return false
	live += dt
	# Make the pickup race reproducible even when the server selects opposite corners.
	# Get the collector in range before the wreck, so the respawning driver can't win.
	var remote = g.remotes.values()[0]
	var gap: Vector3 = remote.car.position - g.player_car.position
	gap.y = 0
	if not visitor and not saw_drop:
		g.player_car.linear_velocity = gap.limit_length(26.0) if gap.length() > 9 else Vector3.ZERO
	# Wait until the 12-second rollout unlocks salvage claims.
	if visitor and not wrecked and live > 12.5 and gap.length() < 12:
		wrecked = true
		g.session.report_self_destruct()
	if not g._salvage_nodes.is_empty():
		saw_drop = true
		if not visitor:
			# Script a drive over the drop. Use normal position updates and claims.
			var goal: Vector3 = g._salvage_nodes.values()[0].position
			var d: Vector3 = goal - g.player_car.position
			d.y = 0
			g.player_car.linear_velocity = (d * 4.0).limit_length(22)
	if not visitor and not purchased and g.upgrades_ui.salvage() == 2:
		purchased = true
		g.upgrades_ui.buy("speed")
	var buyer = remote if visitor else g.player
	var levels = g.session.client.db.car_upgrade.first_by_mp_id(buyer.net_id)
	var row = g.session.player(buyer.net_id)
	if (
		saw_drop
		and g._salvage_nodes.is_empty()
		and levels
		and levels.speed == 1
		and row
		and row.salvage == 0
		and (not teams or (g.player.team > 0 and g.player.team != remote.team))
		and (visitor or is_equal_approx(buyer.car.max_speed, buyer.car.get_meta("base_max_speed") * 1.05))
	):
		verified += dt
		if verified > 1.0:
			print("PASS server drop, collection and speed upgrade, visitor=", visitor, " teams=", teams)
			quit(0)
			return true
	return false

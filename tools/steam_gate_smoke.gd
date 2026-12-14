extends SceneTree
## server/steam/smoke.sh owns the loopback instance and ephemeral fixture.
## Never accept a remote endpoint or pass credentials on the command line.
var folder: String
var url: String
var fails := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0]
	url = "http://127.0.0.1:%d" % int(args[1])
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		fails += 1
	return ok


func _login(id: String) -> CarcombatModuleClient:
	var c := CarcombatModuleClient.new()
	root.add_child(c)
	var options := SpacetimeDBConnectionOptions.new()
	options.token = FileAccess.get_file_as_string(folder.path_join(id))
	options.one_time_token = true
	options.save_token = false
	options.threading = false
	c.auto_request_token = false
	c.connect_db(url, "staging", options)
	await c.connected
	var confirmation: SpacetimeDBReducerCall = await c.reducers.confirm_steam().wait_for_response(8.0)
	_check(confirmation.is_ok(), id + " account verified")
	var s := c.subscribe(PackedStringArray(["SELECT * FROM player WHERE identity = :sender"]))
	_check(await s.wait_for_applied(10) == OK, id + " profile received")
	return c


func _profile(client: CarcombatModuleClient):
	for row in client.db.player.iter():
		return row
	return null


func _run() -> void:
	var driver := await _login("p1")
	var guest := await _login("p2")
	var original: PackedByteArray = _profile(driver).identity
	_check(original != _profile(guest).identity, "P2 has its own career")
	var refused: SpacetimeDBReducerCall = await guest.reducers.create_match("junkyard", "deathmatch", 0, 32).wait_for_response(8.0)
	_check(not refused.is_ok(), "P2 cannot host without P1")
	var start: SpacetimeDBReducerCall = await driver.reducers.create_match("junkyard", "deathmatch", 0, 32).wait_for_response(8.0)
	if not _check(start.is_ok(), "P1 opened a room"):
		quit(1)
		return
	var room: int = _profile(driver).current_match.unwrap()
	var join: SpacetimeDBReducerCall = await guest.reducers.join_match(room).wait_for_response(8.0)
	_check(join.is_ok(), "P2 paired with P1")
	await driver.reducers.set_ready(room, true).wait_for_response(8.0)
	await guest.reducers.set_ready(room, true).wait_for_response(8.0)
	var by := Time.get_ticks_msec() + 57000
	while Time.get_ticks_msec() < by and _profile(driver).xp == 0:
		await process_frame
	var xp: int = _profile(driver).xp
	_check(xp >= 100, "server settled match XP")
	driver.disconnect_db()
	guest.disconnect_db()
	await create_timer(1.2).timeout
	var fresh := await _login("return")
	_check(_profile(fresh).identity == original and _profile(fresh).xp == xp, "fresh login recovered identity and XP")
	fresh.disconnect_db()
	await process_frame
	print("STEAM_GATE_DONE fails=", fails)
	quit(fails)

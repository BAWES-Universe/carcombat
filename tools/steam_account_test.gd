extends SceneTree
## Offline signal contract for the pinned GodotSteam extension. No Steam API
## calls, production keys or network connections. Run after editor import.
const ACCOUNT := preload("res://scripts/steam/steam_account.gd")
const RELEASE := preload("res://scripts/release_info.gd")
var fails := 0

class FakeSteam extends RefCounted:
	signal get_ticket_for_web_api(handle, result, size, bytes)
	var user := 11
	var canceled := 0
	var services: Array[String] = []
	func loggedOn(): return true
	func getAppID(): return 1001
	func getSteamID(): return user
	func getAuthTicketForWebApi(service):
		services.append(service)
		return 41
	func cancelAuthTicket(handle):
		if handle == 41:
			canceled += 1


class Exchange extends ACCOUNT:
	var submitted := ""
	func _post(ticket: String) -> void:
		submitted = ticket


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		fails += 1


func _callback(v: Exchange, api: FakeSteam, valid: bool) -> void:
	var data := PackedByteArray()
	data.resize(32)
	data.fill(0xab)
	api.get_ticket_for_web_api.emit(29, 1, 32, data)
	_check(v.submitted == "", "foreign callback ignored")
	api.get_ticket_for_web_api.emit(41, 1, 24, data)
	_check(v.submitted == "ab".repeat(24), "only valid bytes sent")
	var body := {"iss": "https://accounts.example.test", "aud": "jh:1001:" + RELEASE.DATABASE,
		"sub": ("p2" if valid else "p1") + ":" + "a".repeat(64)}
	var segment := Marshalls.raw_to_base64(JSON.stringify(body).to_utf8_buffer()).replace("=", "")
	var fixture := JSON.stringify({"token": "x." + segment + ".x"})
	v._response(HTTPRequest.RESULT_SUCCESS, 200, [], fixture.to_utf8_buffer())


func _run() -> void:
	_check(ACCOUNT.protected(true, 1001, RELEASE.HOST, RELEASE.DATABASE), "official owned app")
	_check(not ACCOUNT.protected(true, 480, RELEASE.HOST, RELEASE.DATABASE), "Spacewar excluded")
	_check(not ACCOUNT.protected(false, 1001, RELEASE.HOST, RELEASE.DATABASE), "portable excluded")
	_check(not ACCOUNT.protected(true, 1001, RELEASE.HOST + ".example.test", RELEASE.DATABASE), "custom host excluded")
	_check(not ACCOUNT.protected(true, 1001, RELEASE.HOST, RELEASE.DATABASE + "2"), "custom database excluded")
	var api := FakeSteam.new()
	for valid in [true, false]:
		var v := Exchange.new()
		root.add_child(v)
		_callback.call_deferred(v, api, valid)
		var token := await v.obtain(api, 1001, api.user, "https://accounts.example.test", true)
		_check(token.is_empty() != valid, "accept only the requested seat")
		_check(api.services.back() == "jh:1001:" + RELEASE.DATABASE + ":p2", "bind ticket to audience and seat")
		_check(api.canceled == api.services.size(), "release on success and failure")
		v.queue_free()
	var invalid := Exchange.new()
	root.add_child(invalid)
	var denied := await invalid.obtain(api, 1001, api.user + 1, "https://accounts.example.test", false)
	_check(denied.is_empty() and api.services.size() == 2, "signed-in user changed")
	api.get_ticket_for_web_api.emit.call_deferred(41, 2, 0, PackedByteArray())
	denied = await invalid.obtain(api, 1001, api.user, "https://accounts.example.test", false)
	_check(denied.is_empty() and api.canceled == 3 and invalid.submitted.is_empty(), "Steam failure cancels before HTTP")
	invalid.queue_free()
	await process_frame
	print("STEAM_ACCOUNT_DONE fails=", fails)
	quit(fails)

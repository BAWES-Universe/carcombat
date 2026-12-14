extends Node

## One fresh ticket exchange. Neither the Steam ticket nor the resulting
## bearer is saved or included in a URL, error message or presence string.
signal completed(token: String)
const RELEASE := preload("res://scripts/release_info.gd")
const DEADLINE := 12.0

var _api
var _handle := 0
var _issuer := ""
var _audience := ""
var _seat := ""
var _user := 0
var _sent := false
var _request: HTTPRequest


## Custom servers, portable builds and Spacewar must never see an owned
## game's ticket or session. The trusted origin comes from the staged PCK.
static func protected(steam_build: bool, app: int, endpoint: String, database: String) -> bool:
	return steam_build and app != 480 and endpoint == RELEASE.HOST and database == RELEASE.DATABASE


func obtain(api, app: int, user: int, issuer: String, guest: bool) -> String:
	if not api or app <= 0 or app == 480 or user <= 0 or api.getSteamID() != user \
			or api.getAppID() != app or not api.loggedOn() or not issuer.begins_with("https://"):
		return ""
	_api = api
	_issuer = issuer
	_user = user
	_seat = "p2" if guest else "p1"
	_audience = "jh:%d:%s" % [app, RELEASE.DATABASE]
	_api.get_ticket_for_web_api.connect(_ticket)
	_handle = _api.getAuthTicketForWebApi(_audience + ":" + _seat)
	if not _handle:
		_release()
		return ""
	var deadline := Timer.new()
	deadline.one_shot = true
	deadline.ignore_time_scale = true
	deadline.timeout.connect(_finish.bind(""))
	add_child(deadline)
	deadline.start(DEADLINE)
	return await completed


func _ticket(handle: int, result: int, count: int, data: PackedByteArray) -> void:
	if handle != _handle or _sent:
		return
	_sent = true
	if result != 1 or count < 16 or count > 2560 or count > data.size() or _api.getSteamID() != _user:
		_finish("")
		return
	_post(data.slice(0, count).hex_encode())


func _post(ticket: String) -> void:
	_request = HTTPRequest.new()
	_request.body_size_limit = 4096
	_request.max_redirects = 0
	_request.timeout = 9.0
	add_child(_request)
	_request.request_completed.connect(_response)
	var body := JSON.stringify({"ticket": ticket, "seat": _seat})
	if _request.request(_issuer + "/steam", PackedStringArray(["Content-Type: application/json"]),
			HTTPClient.METHOD_POST, body) != OK:
		_finish("")


func _response(result: int, status: int, _headers: PackedStringArray, data: PackedByteArray) -> void:
	if not _handle:
		return
	if result == HTTPRequest.RESULT_SUCCESS and status == 200 and _api.getSteamID() == _user:
		var decoded = JSON.parse_string(data.get_string_from_utf8())
		if decoded is Dictionary and decoded.get("token") is String:
			# Routing sanity only. Maincloud verifies signature and expiry.
			var claims := SpacetimeDBClient.token_claims(decoded.token)
			if claims.get("iss") == _issuer and claims.get("aud") == _audience \
					and claims.get("sub") is String and claims.sub.begins_with(_seat + ":"):
				_finish(decoded.token)
				return
	_finish("")


func _release() -> void:
	if _api:
		_api.get_ticket_for_web_api.disconnect(_ticket)
		if _handle:
			_api.cancelAuthTicket(_handle)
		_api = null
		_handle = 0


func _finish(token: String) -> void:
	if _handle:
		_release()
		completed.emit(token)


func _exit_tree() -> void:
	_release()

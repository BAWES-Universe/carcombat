extends RefCounted
## Steam Game Recording owns capture and sharing. All the game supplies
## is a completed span and a suggestion, with no names, room or account IDs.
## https://partner.steamgames.com/doc/api/ISteamTimeline#AddRangeTimelineEvent
const STANDARD := 2
const FEATURED := 3


static func finish(stage: Node, cast) -> void:
	var hub := stage.get_node_or_null("/root/SteamHub")
	if hub and hub.connected and Engine.has_singleton("Steam"):
		suggest(Engine.get_singleton("Steam"), cast, Time.get_ticks_msec())


static func suggest(api, cast, end_ms: int) -> void:
	if not is_instance_valid(api) or not api.has_method("addRangeTimelineEvent"):
		return
	if not cast.local_driver or cast.radius <= 0 or cast.resolved < 0 or cast.headline().is_empty():
		return
	# Recording uses real time, including slow frames and hit stop. Skip
	# interrupted takes, e.g. a long pause with the settings menu visible.
	var seconds: float = (end_ms - cast.start_ms) * .001
	if seconds <= 0.0 or seconds > 9.0:
		return
	var kit: String = CarRoster.info(cast.variant).signature
	var featured: bool = cast.kos.size() >= 2
	api.addRangeTimelineEvent(kit, cast.headline(), "steam_explosion" if not cast.kos.is_empty() else "steam_bolt",
		80 if featured else 30, -seconds, seconds, FEATURED if featured else STANDARD)

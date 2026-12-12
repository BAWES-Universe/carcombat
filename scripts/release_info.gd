extends RefCounted
## Public service coordinates. Override via the build scripts for a separate deployment.
const HOST := "https://maincloud.spacetimedb.com"
const DATABASE := "junkyard-heat"
const DOWNLOADS := "https://github.com/BAWES-Universe/carcombat/releases/latest"


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "dev"))

extends RefCounted
## Auto-Cloud only. The client syncs four exact filenames before startup
## and after exit. Settings, endpoint credentials and log files stay local.
const PASS := preload("res://scripts/game/driver_pass.gd")
const RUSH := preload("res://scripts/game/rush_records.gd")
const PROFILE := "driver_pass.cfg"


static func activate(app_id: int, user: int, root := "user://") -> bool:
	if user <= 0 or app_id <= 0 or app_id == 480:
		return false
	var base := root.path_join("steam")
	var dir := base.path_join("%d/%d" % [app_id, user])
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return false
	var path := dir.path_join(PROFILE)
	# A pre-Steam career belongs only to the first account to import it.
	# Existing Auto-Cloud data wins, including when files were synced today.
	var existing := Array(DirAccess.get_files_at(dir))
	existing.erase("steam_autocloud.vdf") # Valve creates this even in an empty sync root.
	if existing.is_empty():
		_import_legacy(root, base, dir, user)
	if FileAccess.file_exists(path) and not _valid_book(path):
		# Preserve the unreadable copy for support. Do not overwrite a
		# newer unknown format during the first result of this session.
		var damaged := path + ".damaged-%d" % int(Time.get_unix_time_from_system())
		if DirAccess.rename_absolute(path, damaged) != OK:
			return false
		push_warning("Saved an unreadable Steam career separately. Looking for a local backup.")
	if not FileAccess.file_exists(path) and _valid_book(path + ".backup"):
		if not _copy(path + ".backup", path):
			return false
	PASS.save_path = path
	PASS._record = null
	RUSH.directory = dir
	checkpoint()
	return true


static func _import_legacy(root: String, base: String, dir: String, user: int) -> void:
	var owner_path := base.path_join("import_owner.txt")
	if FileAccess.file_exists(owner_path):
		if FileAccess.get_file_as_string(owner_path) != str(user):
			return
	else:
		var owner := FileAccess.open(owner_path, FileAccess.WRITE)
		if owner == null:
			return
		owner.store_string(str(user))
		owner.close()
		if FileAccess.get_file_as_string(owner_path) != str(user):
			return
	var old := root.path_join(PROFILE)
	if _valid_book(old):
		_copy(old, dir.path_join(PROFILE))
	var previous := RUSH.directory
	RUSH.directory = root
	for course in RUSH.COURSES:
		if not RUSH.read(course).is_empty():
			var src := RUSH._file(course)
			_copy(src, dir.path_join(src.get_file()))
	RUSH.directory = previous


## The career format only contains plain integer counters and paint toggles.
## Reject unexpected object constructors before handing a sync file to ConfigFile.
static func _valid_book(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > 65536 or file.get_length() == 0:
		return false
	var source := file.get_as_text()
	var plain := RegEx.create_from_string("^(\\[[a-z_]+\\]|[a-z_]+=(true|false|[0-9]{1,10}))$")
	for line in source.split("\n", false):
		if not plain.search(line.strip_edges()):
			return false
	var book := ConfigFile.new()
	if book.parse(source) != OK or book.get_sections().is_empty():
		return false
	for section in book.get_sections():
		var driver := section.begins_with("driver_") and section.trim_prefix("driver_") in CarRoster.ORDER
		if section != "garage" and section != "career" and not driver:
			return false
		for key in book.get_section_keys(section):
			var flag := (driver and key == "wrap") or (section == "garage" and key == "pearl")
			if typeof(book.get_value(section, key)) != (TYPE_BOOL if flag else TYPE_INT):
				return false
	return true


static func _copy(source: String, dest: String) -> bool:
	var pending := dest + ".pending"
	if DirAccess.copy_absolute(source, pending) == OK and DirAccess.rename_absolute(pending, dest) == OK:
		return true
	if FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	push_warning("Could not stage a Steam save copy. The original remains available.")
	return false


static func checkpoint() -> void:
	if _valid_book(PASS.save_path):
		_copy(PASS.save_path, PASS.save_path + ".backup")

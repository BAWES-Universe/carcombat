extends SceneTree
## Query the pinned engine for its component notices, without a network fetch.

func _initialize() -> void:
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	if not out:
		quit(1)
		return
	out.store_line("GODOT ENGINE\nhttps://godotengine.org/license\n")
	out.store_line(Engine.get_license_text())
	for item in Engine.get_copyright_info():
		out.store_line("\n" + item.name)
		for component in item.parts:
			out.store_line(", ".join(component.files))
			out.store_line("\n".join(component.copyright))
			out.store_line(component.license)
	var licenses := Engine.get_license_info()
	for key in licenses:
		out.store_line("\n" + key + "\n" + licenses[key])
	out.close()
	quit()

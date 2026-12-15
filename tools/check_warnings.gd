extends SceneTree

# Fails on any GDScript warning, including the kind only a script reload reports
# (which --check-only and a headless boot both stay quiet about). Two runs:
#   godot --headless --path . -s res://tools/check_warnings.gd -- --arm
#   godot --headless --path . -s res://tools/check_warnings.gd
# The first writes override.cfg with every enabled warning raised to an error;
# the second loads every script under it. verify.sh removes override.cfg after.

const PREFIX: String = "debug/gdscript/warnings/"
const OVERRIDE: String = "res://override.cfg"
const WARN: int = 1
const ERROR: int = 2

func _initialize() -> void:
	if OS.get_cmdline_user_args().has("--arm"):
		_arm()
		return
	if not FileAccess.file_exists(OVERRIDE):
		print("WARNINGS_FAIL: not armed, run with -- --arm first")
		quit(1)
		return
	var bad: PackedStringArray = PackedStringArray()
	var count: int = 0
	for path in _scripts("res://"):
		count += 1
		# Reloading the running script crashes Godot 4.7.1 once the VRM plugins are enabled; it was
		# already compiled under the armed rules to be run at all.
		if path == (get_script() as Script).resource_path:
			continue
		var script := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as GDScript
		if script == null or not script.can_instantiate():
			bad.append(path)
	if bad.is_empty():
		print("WARNINGS_PASS %d scripts" % count)
		quit(0)
	else:
		print("WARNINGS_FAIL: %s" % ", ".join(bad))
		quit(1)

func _arm() -> void:
	var lines := PackedStringArray(["[debug]", ""])
	for property in ProjectSettings.get_property_list():
		var key: String = property["name"]
		if key.begins_with(PREFIX) and typeof(ProjectSettings.get_setting(key)) == TYPE_INT and int(ProjectSettings.get_setting(key)) == WARN:
			lines.append("%s=%d" % [key.trim_prefix("debug/"), ERROR])
	var file := FileAccess.open(OVERRIDE, FileAccess.WRITE)
	file.store_string("\n".join(lines) + "\n")
	file.close()
	print("ARMED %d warnings" % (lines.size() - 2))
	quit(0)

func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".gd"):
			out.append(dir.path_join(name))
	for sub in DirAccess.get_directories_at(dir):
		# Third-party addons (addons/VERSIONS.md) are not held to our warning rule.
		if not sub.begins_with(".") and not (dir == "res://" and sub == "addons"):
			out.append_array(_scripts(dir.path_join(sub)))
	return out

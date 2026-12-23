@tool
extends EditorExportPlugin

const Autostart := preload("../autostart.gd")
const Client := preload("../playtoken.gd")
const LIVE_KEY_PREFIX := "pt_pk_live_"
const TEXT_EXTENSIONS := ["gd", "tscn", "tres", "cfg", "json", "txt"]
const MAX_FILE_WARNINGS := 5

func _get_name() -> String:
	return "PlayToken"

func _export_begin(_features: PackedStringArray, is_debug: bool, _path: String, _flags: int) -> void:
	var warnings := debug_warnings() if is_debug else release_warnings()
	for warning in warnings:
		_warn(warning)

static func debug_warnings() -> PackedStringArray:
	if Autostart.key_for_build(true).is_empty():
		return PackedStringArray()
	return PackedStringArray(["PlayToken: this is a Test build. Players who use it cannot earn real coins. To ship your game, export again and turn off Export With Debug in the save window."])

static func release_warnings(root := "res://") -> PackedStringArray:
	var warnings := PackedStringArray()
	var project := project_key_warning()
	if not project.is_empty():
		warnings.append(project)
	var files := test_key_files(root)
	for i in mini(files.size(), MAX_FILE_WARNINGS):
		warnings.append(_test_key_warning(files[i]))
	if files.size() > MAX_FILE_WARNINGS:
		warnings.append("PlayToken: this release export also contains Test keys in %d more files." % (files.size() - MAX_FILE_WARNINGS))
	return warnings

static func test_key_files(dir: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		var path := dir.path_join(file)
		if not file_key_warning(path).is_empty():
			found.append(path)
	for child in DirAccess.get_directories_at(dir):
		if not child.begins_with("."):
			found.append_array(test_key_files(dir.path_join(child)))
	return found

static func project_key_warning() -> String:
	var live_key := Autostart.key_for_build(false)
	if live_key.is_empty():
		if not Autostart.key_for_build(true).is_empty():
			return "PlayToken: this release export has no Live key, so PlayToken will not start in it. Click Connect again in the PlayToken dock to save the Live key."
	elif not live_key.begins_with(LIVE_KEY_PREFIX):
		return _test_key_warning("project.godot")
	return ""

static func file_key_warning(path: String) -> String:
	if not TEXT_EXTENSIONS.has(path.get_extension().to_lower()):
		return ""
	if FileAccess.get_file_as_string(path).contains(Client.TEST_KEY_PREFIX):
		return _test_key_warning(path)
	return ""

static func _test_key_warning(path: String) -> String:
	return "PlayToken: this release export contains a Test key (%s...) in %s. Players' events would go to Test. Use the Live key from Connect PlayToken." % [Client.TEST_KEY_PREFIX, path]

func _warn(warning: String) -> void:
	get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_WARNING, "PlayToken", warning.trim_prefix("PlayToken: "))

extends Node

const Client := preload("playtoken.gd")
const CAPTURE_FILE := "res://.godot/playtoken_test_capture"

var client: Node

func _ready() -> void:
	var key := str(ProjectSettings.get_setting("playtoken/publishable_key", ""))
	if key == "":
		return
	var code := ""
	if OS.is_debug_build() and FileAccess.file_exists(CAPTURE_FILE):
		code = FileAccess.get_file_as_string(CAPTURE_FILE).strip_edges()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CAPTURE_FILE))
	client = Client.new()
	add_child(client)
	var started: Dictionary = await client.start({
		"publishable_key": key,
		"api_base_url": str(ProjectSettings.get_setting("playtoken/api_base_url", Client.DEFAULT_API)),
		"mode": "capture" if code != "" else "linked",
	})
	if not started.get("ok", false):
		return
	if code != "":
		var paired: Dictionary = await client.start_test_capture(code)
		if not paired.get("ok", false):
			push_warning("[PlayToken] Test capture did not start: %s" % paired.get("code", "error"))
			return
		print("[PlayToken] Test capture is on for this Play session. Its events show in Studio.")
	client.track("session_start")
	client.flush()

func track(event_name: String, properties: Dictionary = {}) -> void:
	if client != null:
		client.track(event_name, properties)

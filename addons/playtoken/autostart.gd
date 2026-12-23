extends Node

const Client := preload("playtoken.gd")
const CAPTURE_FILE := "res://.godot/playtoken_test_capture"
const PAIR_REQUEST_FILE := "res://.godot/playtoken_pair_request"
const TEST_KEY_SETTING := "playtoken/publishable_key"
const LIVE_KEY_SETTING := "playtoken/live_publishable_key"
const GAME_ID_SETTING := "playtoken/game_id"

var client: Node

static func key_for_build(is_debug: bool) -> String:
	return str(ProjectSettings.get_setting(TEST_KEY_SETTING if is_debug else LIVE_KEY_SETTING, ""))

func _ready() -> void:
	var is_debug := OS.is_debug_build()
	var key := key_for_build(is_debug)
	if key == "":
		push_warning("[PlayToken] No %s key is set, so PlayToken did not start. Click Connect PlayToken in the PlayToken dock." % ("Test" if is_debug else "Live"))
		return
	var code := ""
	if is_debug and FileAccess.file_exists(CAPTURE_FILE):
		code = FileAccess.get_file_as_string(CAPTURE_FILE).strip_edges()
	client = Client.new()
	add_child(client)
	var started: Dictionary = await client.start({
		"publishable_key": key,
		"game_id": str(ProjectSettings.get_setting(GAME_ID_SETTING, "")),
		"api_base_url": str(ProjectSettings.get_setting("playtoken/api_base_url", Client.DEFAULT_API)),
		"mode": "capture" if code != "" else "linked",
	})
	if not started.get("ok", false):
		return
	if code != "":
		var request_id := ""
		if FileAccess.file_exists(PAIR_REQUEST_FILE):
			request_id = FileAccess.get_file_as_string(PAIR_REQUEST_FILE).strip_edges()
		if request_id == "":
			request_id = Crypto.new().generate_random_bytes(16).hex_encode()
			var request := FileAccess.open(PAIR_REQUEST_FILE, FileAccess.WRITE)
			request.store_string(request_id)
			request.close()
		var paired: Dictionary = await client.start_test_capture(code, request_id)
		if not paired.get("ok", false):
			push_warning("[PlayToken] Test capture did not start: %s" % paired.get("code", "error"))
			return
		var flushed: Dictionary = await client.flush()
		if flushed.get("ok", false):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(CAPTURE_FILE))
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PAIR_REQUEST_FILE))
		print("[PlayToken] Test capture is on for this Play session. Its events show in Studio.")
		return
	client.track("session_start")
	client.flush()

func track(event_name: String, properties: Dictionary = {}) -> void:
	if client != null:
		client.track(event_name, properties)

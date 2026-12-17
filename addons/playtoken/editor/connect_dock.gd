@tool
extends VBoxContainer

const DEFAULT_API := "https://api.playtoken.io"
const CAPTURE_FILE := "res://.godot/playtoken_test_capture"

var state := "idle"
var verification_url := ""
var studio_url := ""
var _token := ""
var _api := ""
var _title: Label
var _code: Label
var _body: Label
var button: Button
var _link: LinkButton
var _timer: Timer

func _ready() -> void:
	custom_minimum_size = Vector2(260, 0)
	add_theme_constant_override("separation", 12)
	_title = _label(20)
	_code = _label(34)
	_body = _label(15)
	button = Button.new()
	button.custom_minimum_size = Vector2(0, 44)
	button.pressed.connect(_on_button)
	add_child(button)
	_link = LinkButton.new()
	_link.pressed.connect(func() -> void: OS.shell_open(verification_url if state == "waiting" else studio_url))
	add_child(_link)
	_timer = Timer.new()
	_timer.timeout.connect(_tick)
	add_child(_timer)
	var game := str(ProjectSettings.get_setting("playtoken/game", ""))
	_show("idle" if game == "" else "ready", game)

func _label(size: int) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	add_child(label)
	return label

func _show(next: String, detail := "") -> void:
	state = next
	_code.visible = next == "waiting"
	_link.visible = next in ["waiting", "connected"]
	button.visible = next in ["idle", "waiting", "ready", "error"]
	match next:
		"idle":
			_title.text = "PlayToken"
			_body.text = "Connect this project to PlayToken. You approve it in your browser, no code or keys to copy."
			button.text = "Connect PlayToken"
		"waiting":
			_title.text = "Approve in your browser"
			_body.text = "Check that the browser shows the same code, then click Approve."
			_link.text = "Open the page again"
			button.text = "Cancel"
		"linked":
			_title.text = "✓ Linked to %s" % detail
			_body.text = "Press Play ▶ to send a test event. Nothing PlayToken shows up in your game.\n\nWaiting for the first event…"
		"connected":
			_title.text = "✓ Connected"
			_body.text = "Your game sent its first test event: %s.\n\nSetup is done. Continue in Studio to add quests and rewards." % detail
			_link.text = "Open Studio"
		"ready":
			_title.text = "PlayToken: %s" % detail
			_body.text = "This project is connected. Its test key is in Project Settings > PlayToken."
			button.text = "Connect again"
		"error":
			_title.text = "PlayToken"
			_body.text = detail
			button.text = "Try again"

func _on_button() -> void:
	if state == "waiting":
		_timer.stop()
		_show("idle")
		return
	_api = OS.get_environment("PLAYTOKEN_API_URL") if OS.has_environment("PLAYTOKEN_API_URL") else DEFAULT_API
	var project := str(ProjectSettings.get_setting("application/config/name", "My game"))
	var res := await _post("/v1/editor/connect", {"editor": "godot", "project": project})
	if res.status != 201:
		_show("error", "Could not reach PlayToken (%s). Check your internet connection and try again." % res.status)
		return
	_token = res.body.pollToken
	verification_url = res.body.verificationUrl
	_code.text = res.body.code
	_show("waiting")
	if not OS.has_environment("PLAYTOKEN_NO_BROWSER"):
		OS.shell_open(verification_url)
	_timer.start(float(res.body.intervalSeconds))

func _tick() -> void:
	if state == "waiting":
		var res := await _post("/v1/editor/connect/poll", {})
		if res.status == 200:
			_save(res.body)
		elif res.status not in [409, 429]:
			_timer.stop()
			_show("error", "The request was declined or expired. Click Try again.")
	elif state == "linked":
		var res := await _post("/v1/editor/connect/status", {})
		if res.status == 200 and res.body.get("connected", false):
			_timer.stop()
			_show("connected", str(res.body.events[0]))
		elif res.status == 401:
			_timer.stop()
			_show("error", "The test pass expired before your game sent an event. Click Try again.")

func _save(grant: Dictionary) -> void:
	ProjectSettings.set_setting("playtoken/publishable_key", grant.publishableKey)
	ProjectSettings.set_setting("playtoken/api_base_url", _api)
	ProjectSettings.set_setting("playtoken/game", grant.game)
	ProjectSettings.save()
	var file := FileAccess.open(CAPTURE_FILE, FileAccess.WRITE)
	file.store_string(grant.captureCode)
	file.close()
	studio_url = verification_url.get_slice("/studio/", 0) + "/studio/%s/overview" % grant.gameId
	_show("linked", grant.game)

func _post(path: String, body: Dictionary) -> Dictionary:
	var request := HTTPRequest.new()
	add_child(request)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if _token != "":
		headers.append("Authorization: Bearer " + _token)
	request.request(_api + path, headers, HTTPClient.METHOD_POST, JSON.stringify(body) if not body.is_empty() else "")
	var res: Array = await request.request_completed
	request.queue_free()
	var parsed: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	return {"status": res[1], "body": parsed if parsed is Dictionary else {}}

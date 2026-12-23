@tool
extends VBoxContainer

const Autostart := preload("../autostart.gd")
const Servers := preload("servers.gd")
const CAPTURE_FILE := "res://.godot/playtoken_test_capture"
const PAIR_REQUEST_FILE := "res://.godot/playtoken_pair_request"

var state := "idle"
var verification_url := ""
var studio_url := ""
var _token := ""
var _api := ""
var _interval := 2.0
var _title: Label
var _code: Label
var _body: Label
var button: Button
var _link: LinkButton
var _timer: Timer
var server_box: FoldableContainer
var server_picker: OptionButton
var custom_field: LineEdit

func _ready() -> void:
	custom_minimum_size = Vector2(_px(260), 0)
	add_theme_constant_override("separation", _px(12))
	_title = _label(20)
	_code = _label(34)
	_body = _label(15)
	button = Button.new()
	button.custom_minimum_size = Vector2(0, _px(44))
	button.pressed.connect(_on_button)
	add_child(button)
	_link = LinkButton.new()
	_link.pressed.connect(func() -> void: OS.shell_open(verification_url if state == "waiting" else studio_url))
	add_child(_link)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_tick)
	add_child(_timer)
	_build_server_box()
	var game := str(ProjectSettings.get_setting("playtoken/game", ""))
	_show("idle" if game == "" else "ready", game)

func _build_server_box() -> void:
	server_box = FoldableContainer.new()
	server_box.folded = true
	add_child(server_box)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", _px(8))
	server_box.add_child(rows)
	server_picker = OptionButton.new()
	server_picker.tooltip_text = "The PlayToken server this project connects to"
	for server in Servers.CHOICES:
		server_picker.add_item(Servers.LABELS[server])
	server_picker.selected = Servers.CHOICES.find(Servers.chosen())
	server_picker.item_selected.connect(func(index: int) -> void: choose_server(Servers.CHOICES[index], custom_field.text))
	rows.add_child(server_picker)
	custom_field = LineEdit.new()
	custom_field.placeholder_text = "http://localhost:8080"
	custom_field.text = Servers.custom_address()
	custom_field.text_submitted.connect(func(text: String) -> void: choose_server("custom", text))
	custom_field.focus_exited.connect(_on_custom_left)
	rows.add_child(custom_field)
	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", _px(13))
	hint.text = "Keep Production unless you test PlayToken itself. Custom takes https:// or http://localhost:<port>."
	rows.add_child(hint)
	var forced := Servers.override() != ""
	server_picker.disabled = forced
	custom_field.editable = not forced
	_refresh_server()

func _on_custom_left() -> void:
	if Servers.chosen() == "custom":
		choose_server("custom", custom_field.text)

func choose_server(server: String, custom := "") -> void:
	Servers.choose(server, custom)
	_refresh_server()
	if state in ["idle", "ready", "error"]:
		var game := str(ProjectSettings.get_setting("playtoken/game", ""))
		_show("idle" if game == "" else "ready", game)

func _refresh_server() -> void:
	server_box.title = "Server: " + Servers.summary()
	server_picker.selected = Servers.CHOICES.find(Servers.chosen())
	if custom_field.text != Servers.custom_address() and Servers.custom_address() != "":
		custom_field.text = Servers.custom_address()
	custom_field.visible = Servers.chosen() == "custom" and Servers.override() == ""

func _linked_elsewhere() -> String:
	var saved := str(ProjectSettings.get_setting("playtoken/api_base_url", "")).trim_suffix("/")
	var current := Servers.address()
	if saved == "" or current == "" or saved == current:
		return ""
	return "This project was linked on %s. Click Connect again to link it on %s." % [saved, current]

func _px(size: float) -> int:
	return roundi(size * (EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0))

func _label(size: int) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", _px(size))
	add_child(label)
	return label

func _show(next: String, detail := "") -> void:
	state = next
	_code.visible = next == "waiting"
	_link.visible = next in ["waiting", "connected"]
	button.visible = next in ["idle", "waiting", "ready", "error", "linked", "connected"]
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
			_body.text = "Press Play ▶ to send a test event. Nothing PlayToken shows up in your game.\n\n" + _release_key_status() + "\n\nWaiting for the first event…"
			button.text = "Connect again"
		"connected":
			_title.text = "✓ Connected"
			_body.text = "Your game sent its first test event: %s.\n\nSetup is done. Continue in Studio to add quests and rewards." % detail
			_link.text = "Open Studio"
			button.text = "Connect again"
		"ready":
			_title.text = "PlayToken: %s" % detail
			var moved := _linked_elsewhere()
			_body.text = moved if moved != "" else "This project is connected.\n\n" + _release_key_status()
			button.text = "Connect again"
		"error":
			_title.text = "PlayToken"
			_body.text = detail
			button.text = "Try again"

func _release_key_status() -> String:
	if Autostart.key_for_build(false).is_empty():
		return "Release exports will not start PlayToken without a Live key. Check Studio > Keys, then click Connect again in this dock."
	return "Play and debug exports use Test. To ship Live, turn off Export With Debug when you export."

func _on_button() -> void:
	if state == "waiting":
		_timer.stop()
		_show("idle")
		return
	_api = Servers.address()
	if _api == "":
		_show("error", "Enter a Custom server that starts with https://, or http://localhost:<port> for a local stack.")
		server_box.folded = false
		return
	var project := str(ProjectSettings.get_setting("application/config/name", "My game"))
	var res := await _post("/v1/editor/connect", {"editor": "godot", "project": project})
	if res.status != 201:
		_show("error", "Could not reach PlayToken at %s (%s). Check your internet connection and the Server setting below, then try again." % [_api, res.status])
		return
	_token = res.body.pollToken
	verification_url = res.body.verificationUrl
	_code.text = res.body.code
	_show("waiting")
	if not OS.has_environment("PLAYTOKEN_NO_BROWSER"):
		OS.shell_open(verification_url)
	_interval = maxf(1.0, float(res.body.intervalSeconds))
	_timer.start(_interval)

func _tick() -> void:
	if state == "waiting":
		var res := await _post("/v1/editor/connect/poll", {})
		if state != "waiting":
			return
		if res.status == 200:
			_save(res.body)
		elif res.status in [401, 403]:
			_show("error", "The request was declined or expired. Click Try again.")
			return
	elif state == "linked":
		var res := await _post("/v1/editor/connect/status", {})
		if state != "linked":
			return
		if res.status == 200 and res.body.get("connected", false):
			_show("connected", str(res.body.events[0]))
			return
		if res.status == 401:
			_show("error", "The test pass expired before your game sent an event. Click Try again.")
			return
	else:
		return
	_timer.start(_interval)

func _save(grant: Dictionary) -> void:
	ProjectSettings.set_setting(Autostart.TEST_KEY_SETTING, grant.publishableKey)
	ProjectSettings.set_setting(Autostart.LIVE_KEY_SETTING, grant.get("livePublishableKey", ""))
	ProjectSettings.set_setting(Autostart.GAME_ID_SETTING, grant.gameId)
	ProjectSettings.set_setting("playtoken/api_base_url", _api)
	ProjectSettings.set_setting("playtoken/game", grant.game)
	ProjectSettings.save()
	var file := FileAccess.open(CAPTURE_FILE, FileAccess.WRITE)
	file.store_string(grant.captureCode)
	file.close()
	var request := FileAccess.open(PAIR_REQUEST_FILE, FileAccess.WRITE)
	request.store_string(Crypto.new().generate_random_bytes(16).hex_encode())
	request.close()
	studio_url = verification_url.get_slice("/studio/", 0) + "/studio/%s/overview" % grant.gameId
	_show("linked", grant.game)

func _post(path: String, body: Dictionary) -> Dictionary:
	var request := HTTPRequest.new()
	request.timeout = 30.0
	add_child(request)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if _token != "":
		headers.append("Authorization: Bearer " + _token)
	request.request(_api + path, headers, HTTPClient.METHOD_POST, JSON.stringify(body) if not body.is_empty() else "")
	var res: Array = await request.request_completed
	request.queue_free()
	var json := JSON.new()
	var parsed: Variant = json.get_data() if json.parse((res[3] as PackedByteArray).get_string_from_utf8()) == OK else null
	return {"status": res[1], "body": parsed if parsed is Dictionary else {}}

@tool
extends RefCounted

const SERVER_SETTING := "playtoken/server"
const CUSTOM_SETTING := "playtoken/custom_api_url"
const ENV := "PLAYTOKEN_API_URL"
const CHOICES := ["production", "staging", "custom"]
const LABELS := {"production": "Production", "staging": "Staging", "custom": "Custom"}
const ORIGIN := "^https://[^/?#@\\s]+$|^http://(localhost|127[.]0[.]0[.]1):[0-9]{1,5}$"
const ADDRESSES := {"production": "https://api.playtoken.io", "staging": "https://staging-api.playtoken.io"}

static func chosen() -> String:
	var server := str(ProjectSettings.get_setting(SERVER_SETTING, "production"))
	return server if server in CHOICES else "production"

static func custom_address() -> String:
	return str(ProjectSettings.get_setting(CUSTOM_SETTING, "")).strip_edges()

static func override() -> String:
	return OS.get_environment(ENV).strip_edges() if OS.has_environment(ENV) else ""

static func address() -> String:
	var forced := override()
	if forced != "":
		return forced.trim_suffix("/")
	var server := chosen()
	if server == "custom":
		var custom := custom_address().trim_suffix("/")
		return custom if is_valid(custom) else ""
	return ADDRESSES[server]

static func is_valid(url: String) -> bool:
	return RegEx.create_from_string(ORIGIN).search(url) != null

static func choose(server: String, custom := "") -> void:
	ProjectSettings.set_setting(SERVER_SETTING, null if server == "production" else server)
	ProjectSettings.set_setting(CUSTOM_SETTING, custom.strip_edges() if server == "custom" and custom.strip_edges() != "" else null)
	ProjectSettings.save()

static func summary() -> String:
	if override() != "":
		return "%s (from %s)" % [override(), ENV]
	var server := chosen()
	if server == "custom":
		return "Custom: %s" % (custom_address() if custom_address() != "" else "not set")
	return LABELS[server]

@tool
extends EditorPlugin

const AUTOLOAD := "PlayTokenAuto"

var dock: Control
var _export_plugin: EditorExportPlugin

func _enter_tree() -> void:
	_export_plugin = preload("export_plugin.gd").new()
	add_export_plugin(_export_plugin)
	dock = preload("connect_dock.gd").new()
	dock.name = "PlayToken"
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	if str(ProjectSettings.get_setting("playtoken/game", "")) == "":
		_show_dock.call_deferred()
	if not ProjectSettings.has_setting("autoload/" + AUTOLOAD):
		add_autoload_singleton(AUTOLOAD, "res://addons/playtoken/autostart.gd")

func _show_dock() -> void:
	var child: Node = dock
	while child.get_parent() != null and not child.get_parent() is TabContainer:
		child = child.get_parent()
	var tabs := child.get_parent() as TabContainer
	if tabs != null:
		tabs.current_tab = tabs.get_tab_idx_from_control(child)

func _exit_tree() -> void:
	remove_export_plugin(_export_plugin)
	_export_plugin = null
	remove_control_from_docks(dock)
	dock.queue_free()

func _disable_plugin() -> void:
	remove_autoload_singleton(AUTOLOAD)

# Pause menu overlay. Keeps processing while the scene tree is paused.
class_name PauseMenu
extends CanvasLayer

signal resume_requested
signal quit_requested

var settings_panel = null
var content_manager = null
var importer_window = null
var panel: Panel
var root: Control


func _ready() -> void:
	layer = 20
	pause_mode = Node.PAUSE_MODE_PROCESS
	_build()
	visible = false


func _build() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_WIDE)
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_WIDE)
	root.add_child(dim)

	panel = Panel.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.margin_left = -220
	panel.margin_top = -230
	panel.margin_right = 220
	panel.margin_bottom = 230
	root.add_child(panel)

	var title := Label.new()
	title.text = "PAUSED"
	title.rect_position = Vector2(20, 16)
	title.rect_size = Vector2(400, 40)
	title.align = Label.ALIGN_CENTER
	panel.add_child(title)

	var vbox := VBoxContainer.new()
	vbox.rect_position = Vector2(40, 74)
	vbox.rect_size = Vector2(360, 340)
	vbox.add_constant_override("separation", 12)
	panel.add_child(vbox)

	vbox.add_child(_button("Resume", "_on_resume"))
	vbox.add_child(_button("Settings", "_on_settings"))
	vbox.add_child(_button("Content Manager", "_on_content"))
	vbox.add_child(_button("Import Trainz Addon", "_on_importer"))
	vbox.add_child(_button("Save note to log", "_on_note"))
	vbox.add_child(_button("Main Menu", "_on_quit"))


func _button(text: String, method: String) -> Button:
	var b := Button.new()
	b.text = text
	b.rect_min_size = Vector2(360, 46)
	b.connect("pressed", self, method)
	return b


func show_menu() -> void:
	visible = true
	root.visible = true


func _on_resume() -> void:
	visible = false
	emit_signal("resume_requested")


func _on_settings() -> void:
	if settings_panel == null:
		settings_panel = load("res://scripts/gameplay/settings_panel.gd").new()
		add_child(settings_panel)
	settings_panel.open()


func _on_content() -> void:
	if content_manager == null:
		content_manager = load("res://scripts/gameplay/content_manager.gd").new()
		add_child(content_manager)
	content_manager.open()


func _on_importer() -> void:
	if importer_window == null:
		importer_window = load("res://scripts/gameplay/importer_window.gd").new()
		add_child(importer_window)
	importer_window.open()


func _on_note() -> void:
	var f := File.new()
	if f.open("user://gameplay_notes.txt", File.READ_WRITE) == OK:
		f.seek_end()
		f.store_line("Session checkpoint at " + OS.get_datetime_string_from_system())
		f.close()


func _on_quit() -> void:
	visible = false
	emit_signal("quit_requested")

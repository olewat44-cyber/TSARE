# Main menu.
extends Control

var settings_panel = null
var content_manager = null
var importer_window = null
var status_label: Label


func _ready() -> void:
	_build()


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.09, 0.11)
	bg.set_anchors_preset(Control.PRESET_WIDE)
	add_child(bg)

	var sky := ColorRect.new()
	sky.color = Color(0.13, 0.18, 0.24)
	sky.anchor_right = 1.0
	sky.anchor_bottom = 0.55
	add_child(sky)

	var title := Label.new()
	title.text = "TRAINZ REIMPLEMENTATION"
	title.rect_position = Vector2(80, 96)
	title.rect_size = Vector2(1000, 60)
	title.add_color_override("font_color", Color(1.0, 0.82, 0.35))
	add_child(title)

	var subtitle := Label.new()
	subtitle.text = "An independent railway simulator with Trainz content import"
	subtitle.rect_position = Vector2(84, 150)
	subtitle.rect_size = Vector2(900, 30)
	subtitle.add_color_override("font_color", Color(0.75, 0.8, 0.85))
	add_child(subtitle)

	var vbox := VBoxContainer.new()
	vbox.rect_position = Vector2(84, 240)
	vbox.rect_size = Vector2(360, 380)
	vbox.add_constant_override("separation", 14)
	add_child(vbox)
	vbox.add_child(_button("Drive a train", "_on_drive"))
	vbox.add_child(_button("Content Manager", "_on_content"))
	vbox.add_child(_button("Import Trainz Addon", "_on_importer"))
	vbox.add_child(_button("Settings", "_on_settings"))
	vbox.add_child(_button("Quit", "_on_quit"))

	status_label = Label.new()
	status_label.rect_position = Vector2(84, 640)
	status_label.rect_size = Vector2(1100, 30)
	status_label.add_color_override("font_color", Color(0.6, 0.65, 0.7))
	add_child(status_label)

	var version := Label.new()
	version.text = "Godot 3.5  |  content: " + str(ContentRegistry.entries.size()) + " imported asset(s)"
	version.rect_position = Vector2(900, 690)
	version.rect_size = Vector2(360, 24)
	version.align = Label.ALIGN_RIGHT
	version.add_color_override("font_color", Color(0.5, 0.55, 0.6))
	add_child(version)


func _button(text: String, method: String) -> Button:
	var b := Button.new()
	b.text = text
	b.rect_min_size = Vector2(360, 52)
	b.connect("pressed", self, method)
	return b


func _on_drive() -> void:
	get_tree().change_scene("res://scenes/main_menu/RouteSelect.tscn")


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


func _on_quit() -> void:
	get_tree().quit()

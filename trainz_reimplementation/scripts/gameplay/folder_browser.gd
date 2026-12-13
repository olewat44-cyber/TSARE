# Small in-game folder browser.
#
# Godot 3.5 has no native folder picker on Android and Godot's FileDialog is
# designed for files, so the importer uses this browser to select addon folders.
class_name FolderBrowser
extends CanvasLayer

signal folder_selected(path)

var current_path := "user://addons"
var path_label: Label
var list: ItemList
var root: Control


func _ready() -> void:
	layer = 40
	pause_mode = Node.PAUSE_MODE_PROCESS
	_build()
	visible = false


func open(start_path: String = "") -> void:
	if start_path != "":
		if Directory.new().dir_exists(start_path):
			current_path = start_path
	_setup_roots()
	_refresh()
	visible = true


func _build() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_WIDE)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_WIDE)
	root.add_child(dim)

	var panel := Panel.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.margin_left = -360
	panel.margin_top = -280
	panel.margin_right = 360
	panel.margin_bottom = 280
	root.add_child(panel)

	path_label = Label.new()
	path_label.rect_position = Vector2(20, 16)
	path_label.rect_size = Vector2(680, 30)
	path_label.text = current_path
	panel.add_child(path_label)

	list = ItemList.new()
	list.rect_position = Vector2(20, 56)
	list.rect_size = Vector2(680, 380)
	list.connect("item_activated", self, "_on_open_item")
	panel.add_child(list)

	var buttons := HBoxContainer.new()
	buttons.rect_position = Vector2(20, 452)
	buttons.rect_size = Vector2(680, 52)
	buttons.add_constant_override("separation", 10)
	panel.add_child(buttons)

	var up := Button.new()
	up.text = "Up"
	up.rect_min_size = Vector2(110, 46)
	up.connect("pressed", self, "_on_up")
	buttons.add_child(up)

	var use := Button.new()
	use.text = "Use this folder"
	use.rect_min_size = Vector2(220, 46)
	use.connect("pressed", self, "_on_use")
	buttons.add_child(use)

	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.rect_min_size = Vector2(110, 46)
	cancel.connect("pressed", self, "_on_cancel")
	buttons.add_child(cancel)

	var hint := Label.new()
	hint.rect_position = Vector2(20, 508)
	hint.rect_size = Vector2(680, 24)
	hint.text = "Shortcuts: user://addons, user://, res://, /sdcard"
	hint.add_color_override("font_color", Color(0.6, 0.65, 0.7))
	panel.add_child(hint)


func _setup_roots() -> void:
	var addons := Directory.new()
	if not addons.dir_exists("user://addons"):
		addons.make_dir_recursive("user://addons")
	var f := File.new()
	if not f.file_exists("user://addons/README.txt"):
		if f.open("user://addons/README.txt", File.WRITE) == OK:
			f.store_string("Put extracted Trainz addon folders here, then use the importer.\n")
			f.close()


func _refresh() -> void:
	path_label.text = current_path
	list.clear()
	var d := Directory.new()
	if d.open(current_path) != OK:
		return
	d.list_dir_begin(true, true)
	var name := d.get_next()
	var dirs: Array = []
	while name != "":
		if d.current_is_dir() and name != "." and name != "..":
			dirs.append(name)
		name = d.get_next()
	d.list_dir_end()
	dirs.sort()
	for dir_name in dirs:
		list.add_item("[dir] " + String(dir_name))
	if list.get_item_count() == 0:
		list.add_item("(no sub-folders)")


func _on_open_item(index: int) -> void:
	if list.get_item_count() == 0:
		return
	var text: String = list.get_item_text(index)
	if not text.begins_with("[dir] "):
		return
	current_path = current_path.plus_file(text.substr(6))
	_refresh()


func _on_up() -> void:
	var parent := current_path.get_base_dir()
	if parent == "" or parent == current_path:
		return
	current_path = parent
	_refresh()


func _on_use() -> void:
	visible = false
	emit_signal("folder_selected", current_path)


func _on_cancel() -> void:
	visible = false

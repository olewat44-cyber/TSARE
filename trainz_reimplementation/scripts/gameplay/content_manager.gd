# Content manager: browse, inspect, preview and remove imported content.
class_name ContentManager
extends CanvasLayer

var root: Control
var category_list: ItemList
var asset_list: ItemList
var info_text: RichTextLabel
var preview = null
var status_label: Label
var remove_dialog: ConfirmationDialog
var categories: Array = []
var current_assets: Array = []
var pending_remove: Dictionary = {}


func _ready() -> void:
	layer = 35
	pause_mode = Node.PAUSE_MODE_PROCESS
	_build()
	visible = false


func _build() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_WIDE)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.06, 0.94)
	dim.set_anchors_preset(Control.PRESET_WIDE)
	root.add_child(dim)

	var title := Label.new()
	title.text = "CONTENT MANAGER"
	title.rect_position = Vector2(28, 18)
	title.rect_size = Vector2(600, 32)
	title.add_color_override("font_color", Color(1.0, 0.82, 0.35))
	root.add_child(title)

	var close := Button.new()
	close.text = "Close"
	close.anchor_left = 1.0
	close.anchor_right = 1.0
	close.margin_left = -130
	close.margin_right = -28
	close.rect_position = Vector2(0, 18)
	close.rect_size = Vector2(102, 42)
	close.connect("pressed", self, "_on_close")
	root.add_child(close)

	var cat_label := Label.new()
	cat_label.text = "Categories"
	cat_label.rect_position = Vector2(28, 66)
	root.add_child(cat_label)

	category_list = ItemList.new()
	category_list.rect_position = Vector2(28, 96)
	category_list.rect_size = Vector2(240, 460)
	category_list.connect("item_selected", self, "_on_category")
	root.add_child(category_list)

	var asset_label := Label.new()
	asset_label.text = "Imported assets"
	asset_label.rect_position = Vector2(288, 66)
	root.add_child(asset_label)

	asset_list = ItemList.new()
	asset_list.rect_position = Vector2(288, 96)
	asset_list.rect_size = Vector2(360, 460)
	asset_list.connect("item_selected", self, "_on_asset")
	root.add_child(asset_list)

	info_text = RichTextLabel.new()
	info_text.rect_position = Vector2(668, 96)
	info_text.rect_size = Vector2(580, 300)
	info_text.scroll_active = true
	info_text.text = "Select an imported asset."
	root.add_child(info_text)

	preview = load("res://scripts/gameplay/mesh_preview.gd").new()
	preview.rect_position = Vector2(668, 410)
	preview.rect_size = Vector2(300, 146)
	root.add_child(preview)

	status_label = Label.new()
	status_label.rect_position = Vector2(28, 566)
	status_label.rect_size = Vector2(1224, 30)
	status_label.text = "Imported content is stored under user://content."
	root.add_child(status_label)

	var actions := HBoxContainer.new()
	actions.rect_position = Vector2(28, 608)
	actions.rect_size = Vector2(1224, 56)
	actions.add_constant_override("separation", 8)
	root.add_child(actions)
	actions.add_child(_action("Refresh", "_on_refresh", 130))
	actions.add_child(_action("Preview 3D model", "_on_preview", 180))
	actions.add_child(_action("Check dependencies", "_on_check_deps", 190))
	actions.add_child(_action("Open importer", "_on_importer", 160))
	actions.add_child(_action("Remove asset", "_on_remove", 160))

	remove_dialog = ConfirmationDialog.new()
	remove_dialog.dialog_text = "Remove this imported asset from user://content? The source folder is not touched."
	remove_dialog.connect("confirmed", self, "_on_remove_confirmed")
	add_child(remove_dialog)


func _action(text: String, method: String, width: int) -> Button:
	var b := Button.new()
	b.text = text
	b.rect_min_size = Vector2(width, 50)
	b.connect("pressed", self, method)
	return b


func open() -> void:
	visible = true
	refresh()


func _on_close() -> void:
	visible = false


func refresh() -> void:
	ContentRegistry.rescan()
	categories = ContentRegistry.categories_present()
	category_list.clear()
	for c in categories:
		category_list.add_item(String(c).capitalize() + " (" + str(ContentRegistry.by_category(c).size()) + ")")
	asset_list.clear()
	info_text.text = "Select a category, then an asset."
	status_label.text = "Imported assets: " + str(ContentRegistry.entries.size()) + ". Storage: user://content"


func _on_refresh() -> void:
	refresh()


func _on_category(index: int) -> void:
	current_assets = ContentRegistry.by_category(categories[index])
	asset_list.clear()
	for e in current_assets:
		asset_list.add_item(String(e["name"]))


func _on_asset(index: int) -> void:
	if index < 0 or index >= current_assets.size():
		return
	var entry: Dictionary = current_assets[index]
	var meta: Dictionary = entry["meta"]
	var lines: Array = []
	lines.append("Name: " + String(entry["name"]))
	lines.append("Category: " + String(entry["category"]) + "   Kind: " + String(entry["kind"]))
	lines.append("KUID: " + String(entry["kuid"]))
	lines.append("Author: " + String(entry["author"]))
	lines.append("Compatibility at import: " + String(entry["status"]))
	lines.append("Folder: " + String(entry["path"]))
	lines.append("")
	lines.append("Meshes:")
	for m in entry.get("meshes", []):
		lines.append("  " + String(m.get("file", "")) + "  (" + str(m.get("triangles", 0)) + " triangles)")
	lines.append("Textures: " + str(entry.get("textures", []).size()))
	lines.append("")
	if entry.get("missing_dependencies", []).size() > 0:
		lines.append("Missing dependencies: " + str(entry["missing_dependencies"]))
	else:
		lines.append("Missing dependencies: none")
	if meta.has("description") and String(meta["description"]) != "":
		lines.append("")
		lines.append("Description:")
		lines.append(String(meta["description"]).substr(0, 600))
	info_text.text = PoolStringArray(lines).join("\n")
	status_label.text = "Selected: " + String(entry["name"])


func _on_preview() -> void:
	var selected := asset_list.get_selected_items()
	if selected.size() == 0:
		status_label.text = "Select an asset first"
		return
	var entry: Dictionary = current_assets[selected[0]]
	var best := {}
	var best_tris := -1
	for m in entry.get("meshes", []):
		if int(m.get("triangles", 0)) > best_tris:
			best_tris = int(m.get("triangles", 0))
			best = m
	if best.empty():
		preview.show_message("No mesh stored for this asset")
		return
	var path: String = String(entry["path"]).plus_file(String(best["file"]))
	var built = TsaService.build_mesh_scene(String(entry["path"]), path)
	if not built["ok"]:
		preview.show_message("Mesh error: " + String(built["error"]))
		return
	preview.show_spatial(built["spatial"])
	status_label.text = "Previewing " + String(best["file"])


func _on_check_deps() -> void:
	var selected := asset_list.get_selected_items()
	if selected.size() == 0:
		status_label.text = "Select an asset first"
		return
	var entry: Dictionary = current_assets[selected[0]]
	var status = TsaService.dependency_status(String(entry["path"]))
	var lines: Array = []
	lines.append("Dependency check: " + String(entry["name"]))
	for dep in status["dependencies"]:
		var present := true
		if status["missing"].has(String(dep["kuid"])):
			present = false
		lines.append("<kuid:" + String(dep["kuid"]) + ">  " + ("present" if present else "MISSING") +
			(" (built-in)" if dep["builtin"] else ""))
	if status["dependencies"].size() == 0:
		lines.append("No dependencies declared.")
	info_text.text = PoolStringArray(lines).join("\n")


func _on_importer() -> void:
	var importer = load("res://scripts/gameplay/importer_window.gd").new()
	add_child(importer)
	importer.open()


func _on_remove() -> void:
	var selected := asset_list.get_selected_items()
	if selected.size() == 0:
		status_label.text = "Select an asset first"
		return
	pending_remove = current_assets[selected[0]]
	remove_dialog.popup_centered(Vector2(540, 180))


func _on_remove_confirmed() -> void:
	if pending_remove.empty():
		return
	var result = ContentRegistry.remove_entry(pending_remove)
	if result["ok"]:
		status_label.text = "Removed " + String(pending_remove["name"])
		pending_remove = {}
		preview.clear()
		refresh()
	else:
		status_label.text = "Remove failed: " + String(result["error"])

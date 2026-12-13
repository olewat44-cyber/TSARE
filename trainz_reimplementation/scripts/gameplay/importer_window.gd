# Trainz addon importer window.
#
# Real pipeline: scan folders -> inspect (config, meshes, textures, dependencies)
# -> preview mesh -> import (convert and copy under user://content) -> history.
class_name ImporterWindow
extends CanvasLayer

var root: Control
var path_input: LineEdit
var addon_list: ItemList
var report_text: RichTextLabel
var preview = null
var status_label: Label
var buttons: Dictionary = {}
var folders: Array = []
var selected_folder := ""
var last_report: Dictionary = {}
var last_import: Dictionary = {}
var overwrite_dialog: ConfirmationDialog
var browser = null
var content_root_input: LineEdit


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
	dim.color = Color(0.04, 0.05, 0.06, 0.92)
	dim.set_anchors_preset(Control.PRESET_WIDE)
	root.add_child(dim)

	var title := Label.new()
	title.text = "TRAINZ ADDON IMPORTER"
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

	var path_row := HBoxContainer.new()
	path_row.rect_position = Vector2(28, 66)
	path_row.rect_size = Vector2(1224, 48)
	path_row.add_constant_override("separation", 8)
	root.add_child(path_row)

	var path_label := Label.new()
	path_label.text = "Addon folder:"
	path_label.rect_min_size = Vector2(110, 44)
	path_row.add_child(path_label)

	path_input = LineEdit.new()
	path_input.text = "user://addons"
	path_input.rect_min_size = Vector2(600, 44)
	path_row.add_child(path_input)

	var browse := Button.new()
	browse.text = "Browse"
	browse.rect_min_size = Vector2(100, 44)
	browse.connect("pressed", self, "_on_browse")
	path_row.add_child(browse)

	var scan := Button.new()
	scan.text = "Scan folder"
	scan.rect_min_size = Vector2(130, 44)
	scan.connect("pressed", self, "_on_scan")
	path_row.add_child(scan)

	var content_label := Label.new()
	content_label.text = "Content root:"
	content_label.rect_min_size = Vector2(110, 44)
	path_row.add_child(content_label)

	content_root_input = LineEdit.new()
	content_root_input.text = "user://content"
	content_root_input.rect_min_size = Vector2(200, 44)
	path_row.add_child(content_root_input)

	addon_list = ItemList.new()
	addon_list.rect_position = Vector2(28, 130)
	addon_list.rect_size = Vector2(380, 420)
	addon_list.connect("item_selected", self, "_on_select_addon")
	root.add_child(addon_list)

	report_text = RichTextLabel.new()
	report_text.rect_position = Vector2(424, 130)
	report_text.rect_size = Vector2(520, 420)
	report_text.scroll_active = true
	report_text.bbcode_enabled = false
	report_text.text = "Scan a folder that contains Trainz addons (folders with config.txt)."
	root.add_child(report_text)

	preview = load("res://scripts/gameplay/mesh_preview.gd").new()
	preview.rect_position = Vector2(960, 130)
	preview.rect_size = Vector2(292, 300)
	root.add_child(preview)

	status_label = Label.new()
	status_label.rect_position = Vector2(28, 566)
	status_label.rect_size = Vector2(1224, 30)
	status_label.text = "Ready"
	root.add_child(status_label)

	var actions := HBoxContainer.new()
	actions.rect_position = Vector2(28, 608)
	actions.rect_size = Vector2(1224, 56)
	actions.add_constant_override("separation", 8)
	root.add_child(actions)

	actions.add_child(_action("Inspect", "_on_inspect", 120))
	actions.add_child(_action("Preview model", "_on_preview", 150))
	actions.add_child(_action("View dependencies", "_on_dependencies", 170))
	actions.add_child(_action("View conversion errors", "_on_errors", 200))
	actions.add_child(_action("Import selected", "_on_import", 160))
	actions.add_child(_action("Import history", "_on_history", 150))
	actions.add_child(_action("Refresh content", "_on_refresh_content", 160))

	overwrite_dialog = ConfirmationDialog.new()
	overwrite_dialog.dialog_text = "This asset is already imported. Overwrite the imported copy?"
	overwrite_dialog.connect("confirmed", self, "_on_overwrite_confirmed")
	add_child(overwrite_dialog)


func _action(text: String, method: String, width: int) -> Button:
	var b := Button.new()
	b.text = text
	b.rect_min_size = Vector2(width, 50)
	b.connect("pressed", self, method)
	buttons[text] = b
	return b


func open() -> void:
	visible = true
	if addon_list.get_item_count() == 0:
		_on_scan()


func _on_close() -> void:
	visible = false


func _on_browse() -> void:
	if browser == null:
		browser = load("res://scripts/gameplay/folder_browser.gd").new()
		add_child(browser)
		browser.connect("folder_selected", self, "_on_folder_chosen")
	browser.open(path_input.text)


func _on_folder_chosen(path: String) -> void:
	path_input.text = path
	_on_scan()


func _on_scan() -> void:
	if content_root_input.text != "":
		TsaService.set_content_root(content_root_input.text)
	folders = TsaService.find_addon_folders(path_input.text)
	addon_list.clear()
	for folder in folders:
		addon_list.add_item(String(folder).get_file())
	status_label.text = "Found " + str(folders.size()) + " addon folder(s) in " + path_input.text
	report_text.text = "Select an addon on the left. Addon folders are folders that contain config.txt."
	if folders.size() == 0:
		report_text.text = "No addon folders found.\n\nPut extracted Trainz addons under user://addons (Browse can help) and press Scan folder again."


func _on_select_addon(index: int) -> void:
	if index < 0 or index >= folders.size():
		return
	selected_folder = folders[index]
	_on_inspect()


func _on_inspect() -> void:
	if selected_folder == "":
		status_label.text = "Select an addon first"
		return
	last_report = TsaService.inspect(selected_folder)
	report_text.text = _report_text(last_report)
	status_label.text = "Status: " + String(last_report.get("status_text", "?"))
	preview.show_message("Press Preview model")


func _report_text(report: Dictionary) -> String:
	if not report.get("ok", false):
		return "Inspection failed:\n" + String(report.get("error", ""))
	var lines: Array = []
	lines.append("Name: " + String(report["name"]))
	lines.append("KUID: " + String(report["kuid"]))
	lines.append("Kind: " + String(report["kind"]) + "   Category: " + String(report["category"]))
	lines.append("Author: " + String(report["author"]))
	lines.append("Trainz build: " + str(report["trainz_build"]))
	lines.append("Compatibility: " + String(report["status_text"]))
	lines.append("")
	var files: Dictionary = report["files"]
	lines.append("Files: " + str(files["meshes"].size()) + " mesh, " + str(files["images"].size()) + " image, " +
		str(files["audio"].size()) + " audio, " + str(files["configs"].size()) + " config")
	lines.append("")
	lines.append("Meshes:")
	for mesh in report["meshes"]:
		var ok_text := "OK" if mesh["ok"] else "FAIL"
		lines.append("  [" + ok_text + "] " + String(mesh["rel"]) + "  v=" + str(mesh["vertices"]) +
			" t=" + str(mesh["triangles"]) + " " + String(mesh["error"]))
	lines.append("")
	lines.append("Textures:")
	for tex in report["textures"]:
		var state := "OK" if tex["resolved"] else "MISSING"
		lines.append("  [" + state + "] " + String(tex["source"]).get_file() + " -> " + String(tex["path"]).get_file())
	lines.append("")
	lines.append("Dependencies: " + str(report["dependencies"].size()) +
		"   missing: " + str(report["missing_dependencies"].size()))
	for dep in report["dependencies"]:
		lines.append("  <kuid:" + String(dep["kuid"]) + ">  slot " + String(dep["slot"]) +
			(" (built-in)" if dep["builtin"] else ""))
	if report["missing_dependencies"].size() > 0:
		lines.append("  Missing: " + str(report["missing_dependencies"]))
	lines.append("")
	if report["issues"].size() > 0:
		lines.append("Issues:")
		for issue in report["issues"]:
			lines.append("  (" + String(issue["severity"]) + ") " + String(issue["message"]))
	return PoolStringArray(lines).join("\n")


func _first_previewable_mesh(report: Dictionary) -> String:
	var best := ""
	var best_tris := -1
	for mesh in report.get("meshes", []):
		if not mesh.get("ok", false):
			continue
		var ext := "." + String(mesh["path"]).get_extension().to_lower()
		if ext != ".im" and ext != ".obj":
			continue
		if int(mesh["triangles"]) > best_tris:
			best_tris = int(mesh["triangles"])
			best = String(mesh["path"])
	return best


func _on_preview() -> void:
	if last_report.empty():
		status_label.text = "Inspect an addon first"
		return
	var mesh_path := _first_previewable_mesh(last_report)
	if mesh_path == "":
		preview.show_message("No previewable mesh")
		return
	var built = TsaService.build_mesh_scene(selected_folder, mesh_path)
	if not built["ok"]:
		preview.show_message("Mesh error: " + String(built["error"]))
		return
	preview.show_spatial(built["spatial"])
	status_label.text = "Previewing " + mesh_path.get_file() + " (" + str(built.get("triangles", 0)) + " triangles)"


func _on_dependencies() -> void:
	if selected_folder == "":
		return
	var status = TsaService.dependency_status(selected_folder)
	var lines: Array = []
	lines.append("Dependency check for " + selected_folder.get_file())
	lines.append("")
	for dep in status["dependencies"]:
		var resolved = not status["missing"].has(String(dep["kuid"]))
		lines.append(("<kuid:" + String(dep["kuid"]) + ">  ") + ("present" if resolved else "MISSING") +
			("  (built-in)" if dep["builtin"] else ""))
	if status["dependencies"].size() == 0:
		lines.append("No kuid-table entries. Nothing to resolve.")
	lines.append("")
	lines.append("Missing: " + str(status["missing"]))
	var cycles: Array = status.get("cycles", [])
	if cycles.size() == 0:
		lines.append("Circular dependencies: none in the installed asset graph.")
	else:
		lines.append("Circular dependencies (" + str(cycles.size()) + "):")
		for cycle in cycles:
			lines.append("  " + PoolStringArray(cycle).join(" -> "))
	report_text.text = PoolStringArray(lines).join("\n")


func _on_errors() -> void:
	if last_report.empty():
		return
	var lines: Array = []
	lines.append("Conversion errors and warnings:")
	for issue in last_report.get("issues", []):
		lines.append("(" + String(issue["severity"]) + ") " + String(issue["message"]))
	for warning in last_report.get("warnings", []):
		lines.append("(warning) " + String(warning))
	if lines.size() == 1:
		lines.append("None.")
	if last_import.has("error") and String(last_import.get("error", "")) != "":
		lines.append("")
		lines.append("Last import error: " + String(last_import["error"]))
	report_text.text = PoolStringArray(lines).join("\n")


func _on_import() -> void:
	if selected_folder == "":
		status_label.text = "Select an addon first"
		return
	_import(false)


func _import(allow_overwrite: bool) -> void:
	var result = TsaService.import_asset(selected_folder, allow_overwrite)
	last_import = result
	if result["ok"]:
		ContentRegistry.rescan()
		status_label.text = ("Imported " + String(result["slug"]) + " (" + str(result["mesh_count"]) +
			" meshes, " + str(result["texture_count"]) + " textures) to " + String(result["target"]))
		report_text.text = _report_text(result["report"])
		GameSession.last_message = "Imported " + String(result["report"]["name"])
	elif result.get("needs_confirmation", false):
		overwrite_dialog.popup_centered(Vector2(520, 180))
		status_label.text = "Already imported: " + String(result.get("target", ""))
	else:
		status_label.text = "Import failed: " + String(result["error"])
		report_text.text = "Import failed:\n" + String(result["error"])


func _on_overwrite_confirmed() -> void:
	_import(true)


func _on_history() -> void:
	var history = TsaService.load_history()
	var lines: Array = []
	lines.append("Import history (" + str(history.size()) + " entries)")
	for entry in history:
		var stamp = OS.get_datetime_from_unix_time(int(entry.get("time", 0)))
		var stamp_text := str(stamp["year"]) + "-" + str(stamp["month"]) + "-" + str(stamp["day"]) + " " + str(stamp["hour"]) + ":" + str(stamp["minute"])
		lines.append(stamp_text + "  " + String(entry.get("name", "")) + "  ->  " + String(entry.get("category", "")) +
			"/" + String(entry.get("slug", "")))
	report_text.text = PoolStringArray(lines).join("\n")


func _on_refresh_content() -> void:
	ContentRegistry.rescan()
	status_label.text = "Content registry refreshed: " + str(ContentRegistry.entries.size()) + " asset(s)"

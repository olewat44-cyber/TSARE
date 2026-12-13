# ContentRegistry (autoload): lists imported Trainz assets that the game can use.
#
# Scans user://content and res://content for folders with asset.json.
# Never writes to res:// - imported content goes to user:// only.
extends Node

const IMPORTER := preload("res://addons/trainz_content_importer/core/importer.gd")

var entries: Array = []
var last_scan_error := ""

const CATEGORIES := ["locomotives", "rolling_stock", "tracks", "scenery", "buildings", "parts"]


func _ready() -> void:
	rescan()


func rescan() -> void:
	entries = []
	_scan_root("user://content", entries)
	_scan_root("res://content", entries)
	entries.sort_custom(self, "_sort_entries")


func _sort_entries(a: Dictionary, b: Dictionary) -> bool:
	if a["category"] == b["category"]:
		return a["name"].to_lower() < b["name"].to_lower()
	return a["category"] < b["category"]


func _scan_root(root: String, out: Array) -> void:
	var d := Directory.new()
	if d.open(root) != OK:
		return
	d.list_dir_begin(true, true)
	var name := d.get_next()
	while name != "":
		if d.current_is_dir():
			_scan_category(root.plus_file(name), name, out, 0)
		name = d.get_next()
	d.list_dir_end()


func _scan_category(path: String, category: String, out: Array, depth: int) -> void:
	if depth > 3:
		return
	var d := Directory.new()
	if d.open(path) != OK:
		return
	if d.file_exists("asset.json"):
		var entry = _read_entry(path, category)
		if not entry.empty():
			out.append(entry)
		return
	d.list_dir_begin(true, true)
	var name := d.get_next()
	while name != "":
		if d.current_is_dir():
			_scan_category(path.plus_file(name), category, out, depth + 1)
		name = d.get_next()
	d.list_dir_end()


func _read_entry(path: String, category: String) -> Dictionary:
	var f := File.new()
	var json_path := path.plus_file("asset.json")
	if f.open(json_path, File.READ) != OK:
		last_scan_error = "Cannot read " + json_path
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse(text)
	if parsed.error != OK or typeof(parsed.result) != TYPE_DICTIONARY:
		last_scan_error = "Bad asset.json in " + path
		return {}
	var meta: Dictionary = parsed.result
	return {
		"path": path,
		"category": category,
		"name": String(meta.get("name", path.get_file())),
		"kind": String(meta.get("kind", "")),
		"kuid": String(meta.get("kuid", "")),
		"author": String(meta.get("author", "")),
		"description": String(meta.get("description", "")),
		"status": String(meta.get("status", "")),
		"meshes": meta.get("meshes", []),
		"textures": meta.get("textures", []),
		"missing_dependencies": meta.get("missing_dependencies", []),
		"warnings": meta.get("warnings", []),
		"meta": meta
	}


func by_category(category: String) -> Array:
	var out: Array = []
	for e in entries:
		if e["category"] == category:
			out.append(e)
	return out


func find_by_name(text: String, category: String = "") -> Dictionary:
	var wanted := text.to_lower()
	for e in entries:
		if category != "" and e["category"] != category:
			continue
		if String(e["name"]).to_lower().find(wanted) >= 0:
			return e
	return {}


func first_of(category: String) -> Dictionary:
	var list := by_category(category)
	if list.size() > 0:
		return list[0]
	return {}


func categories_present() -> Array:
	var out: Array = []
	for c in CATEGORIES:
		if by_category(c).size() > 0:
			out.append(c)
	# Unknown categories stay visible instead of disappearing.
	for e in entries:
		if not out.has(e["category"]):
			out.append(e["category"])
	return out


# Removes an imported asset folder. Only user:// content can be removed.
func remove_entry(entry: Dictionary) -> Dictionary:
	var path: String = entry.get("path", "")
	if path == "":
		return {"ok": false, "error": "No path"}
	if not path.begins_with("user://"):
		return {"ok": false, "error": "Built-in content cannot be removed"}
	if path.find("..") >= 0:
		return {"ok": false, "error": "Invalid path"}
	_remove_tree(path)
	rescan()
	return {"ok": true, "error": ""}


func _remove_tree(path: String) -> void:
	var d := Directory.new()
	if d.open(path) != OK:
		return
	d.list_dir_begin(true, true)
	var name := d.get_next()
	while name != "":
		var full := path.plus_file(name)
		if d.current_is_dir():
			_remove_tree(full)
		else:
			d.remove(full)
		name = d.get_next()
	d.list_dir_end()
	d.open(path.get_base_dir())
	d.remove(path)

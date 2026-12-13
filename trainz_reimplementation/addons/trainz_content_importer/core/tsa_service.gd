# TsaService (autoload): the single entry point for Trainz addon import.
# The in-game importer window, the content manager and the editor dock all call
# this service, so there is one pipeline and one report format.
extends Node

const Inspector := preload("res://addons/trainz_content_importer/core/asset_inspector.gd")
const Importer := preload("res://addons/trainz_content_importer/core/importer.gd")
const IM := preload("res://addons/trainz_content_importer/core/im_parser.gd")
const ImMesh := preload("res://addons/trainz_content_importer/core/im_mesh.gd")
const ObjParser := preload("res://addons/trainz_content_importer/core/obj_parser.gd")
const AssetFiles := preload("res://addons/trainz_content_importer/core/asset_files.gd")
const DependencyChecker := preload("res://addons/trainz_content_importer/core/dependency_checker.gd")

const HISTORY_PATH := "user://import_history.json"

var content_root := "user://content"
var texture_cache := {}
var last_report := {}
var last_import := {}

var _library_index := {}
var _library_dirty := true


func _ready() -> void:
	Importer.make_dirs(content_root)


func set_content_root(path: String) -> void:
	if path == "":
		return
	content_root = path
	Importer.make_dirs(content_root)
	_library_dirty = true


# ---------------------------------------------------------------- inspection

func inspect(asset_dir: String) -> Dictionary:
	var report = Inspector.inspect(asset_dir, library_index())
	last_report = report
	return report


# Returns folder paths that look like Trainz assets (contain config.txt).
func find_addon_folders(root: String) -> Array:
	var out: Array = []
	_find_addons(root, out, 0)
	return out


func _find_addons(path: String, out: Array, depth: int) -> void:
	if depth > 4 or out.size() > 500:
		return
	var d := Directory.new()
	if d.open(path) != OK:
		return
	if depth > 0 and d.file_exists("config.txt"):
		out.append(path)
		return
	d.list_dir_begin(true, true)
	var name := d.get_next()
	while name != "":
		if d.current_is_dir():
			_find_addons(path.plus_file(name), out, depth + 1)
		name = d.get_next()
	d.list_dir_end()


func library_index(force_refresh: bool = false) -> Dictionary:
	if not _library_dirty and not force_refresh and not _library_index.empty():
		return _library_index
	var dirs: Array = []
	_collect_asset_dirs(content_root, dirs, 0)
	_collect_asset_dirs("res://content", dirs, 0)
	_library_index = DependencyChecker.build_library_index(dirs)
	_library_dirty = false
	return _library_index


func _collect_asset_dirs(path: String, out: Array, depth: int) -> void:
	if depth > 5:
		return
	var d := Directory.new()
	if d.open(path) != OK:
		return
	if d.file_exists("asset.json") or d.file_exists("config.txt"):
		if d.file_exists("config.txt"):
			out.append(path)
		return
	d.list_dir_begin(true, true)
	var name := d.get_next()
	while name != "":
		if d.current_is_dir():
			_collect_asset_dirs(path.plus_file(name), out, depth + 1)
		name = d.get_next()
	d.list_dir_end()


# Returns {"source": [], "missing": []} for an imported asset folder.
func dependency_status(asset_dir: String) -> Dictionary:
	var cfg_path := asset_dir.plus_file("config.txt")
	var result := {"dependencies": [], "missing": [], "cycles": [], "ok": false}
	if not File.new().file_exists(cfg_path):
		return result
	var parsed = load("res://addons/trainz_content_importer/core/config_parser.gd").parse_file(cfg_path)
	if not parsed["ok"]:
		return result
	var deps = DependencyChecker.extract_dependencies(parsed["data"])
	result["dependencies"] = deps
	result["missing"] = DependencyChecker.find_missing(deps, library_index(), asset_dir)
	result["cycles"] = _cycles_in_library()
	result["ok"] = true
	return result


# Builds the dependency graph of every installed asset and returns real
# cycles (empty when the installed library is acyclic).
func _cycles_in_library() -> Array:
	var graph := {}
	var index := library_index()
	for key in index.keys():
		var dirs: Array = index[key]
		if dirs.size() == 0:
			continue
		var cfg_path: String = String(dirs[0]).plus_file("config.txt")
		if not File.new().file_exists(cfg_path):
			continue
		var parsed = load("res://addons/trainz_content_importer/core/config_parser.gd").parse_file(cfg_path)
		if not parsed["ok"]:
			continue
		var children: Array = []
		for dep in DependencyChecker.extract_dependencies(parsed["data"]):
			if not dep["builtin"]:
				children.append(String(dep["kuid"]))
		graph[String(key)] = children
	return DependencyChecker.find_cycles(graph)


# ------------------------------------------------------------------- import

func import_asset(asset_dir: String, allow_overwrite: bool = false) -> Dictionary:
	var result = Importer.import_asset(asset_dir, content_root, {
		"allow_overwrite": allow_overwrite,
		"library_index": library_index()
	})
	last_import = result
	_library_dirty = true
	if result["ok"]:
		_add_history(result)
	return result


func import_folder_of_addons(root_dir: String, allow_overwrite: bool = false) -> Array:
	var results: Array = []
	for folder in find_addon_folders(root_dir):
		results.append(import_asset(folder, allow_overwrite))
	return results


func _add_history(result: Dictionary) -> void:
	var history := load_history()
	var report: Dictionary = result.get("report", {})
	history.insert(0, {
		"time": OS.get_unix_time(),
		"name": report.get("name", ""),
		"kuid": report.get("kuid", ""),
		"category": result.get("category", ""),
		"slug": result.get("slug", ""),
		"target": result.get("target", ""),
		"meshes": result.get("mesh_count", 0),
		"textures": result.get("texture_count", 0),
		"status": report.get("status", "")
	})
	while history.size() > 100:
		history.pop_back()
	_save_history(history)


func load_history() -> Array:
	var f := File.new()
	if not f.file_exists(HISTORY_PATH):
		return []
	if f.open(HISTORY_PATH, File.READ) != OK:
		return []
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse(text)
	if parsed.error != OK or typeof(parsed.result) != TYPE_ARRAY:
		return []
	return parsed.result


func _save_history(history: Array) -> void:
	var f := File.new()
	if f.open(HISTORY_PATH, File.WRITE) != OK:
		return
	f.store_string(JSON.print(history, "  "))
	f.close()


# --------------------------------------------------------------- mesh access

# Builds a preview scene for one mesh file inside an asset folder.
func build_mesh_scene(asset_dir: String, mesh_path: String) -> Dictionary:
	var files = AssetFiles.new()
	files.scan(asset_dir)
	var ext := "." + mesh_path.get_extension().to_lower()
	if ext == ".im":
		var im = IM.new().parse_file(mesh_path)
		if not im["ok"]:
			return {"ok": false, "error": im["error"], "spatial": null, "warnings": []}
		return ImMesh.build(im, files, mesh_path.get_base_dir(), texture_cache)
	elif ext == ".obj":
		var obj = ObjParser.parse_file(mesh_path)
		if not obj["ok"]:
			return {"ok": false, "error": obj["error"], "spatial": null, "warnings": []}
		var root := Spatial.new()
		root.name = "ObjMesh"
		var tris := 0
		for g in obj["groups"]:
			var arrays := []
			arrays.resize(ArrayMesh.ARRAY_MAX)
			arrays[ArrayMesh.ARRAY_VERTEX] = PoolVector3Array(g["vertices"])
			arrays[ArrayMesh.ARRAY_NORMAL] = PoolVector3Array(g["normals"])
			arrays[ArrayMesh.ARRAY_TEX_UV] = PoolVector2Array(g["uvs"])
			arrays[ArrayMesh.ARRAY_INDEX] = PoolIntArray(g["indices"])
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mi := MeshInstance.new()
			mi.mesh = mesh
			var mat := SpatialMaterial.new()
			mat.vertex_color_use_as_albedo = false
			var tex_name := ObjParser.mtl_texture(mesh_path.get_base_dir().plus_file(obj.get("mtllib", "")))
			if tex_name != "":
				var resolved = files.resolve_texture(tex_name, mesh_path.get_base_dir())
				if resolved["path"] != "":
					mat.albedo_texture = ImMesh.load_texture(resolved["path"], texture_cache)
			mi.material_override = mat
			root.add_child(mi)
			tris += g["indices"].size() / 3
		return {"ok": true, "error": "", "spatial": root, "triangles": tris, "vertices": 0, "warnings": []}
	return {"ok": false, "error": "Unsupported mesh format: " + ext, "spatial": null, "warnings": []}


# Builds every mesh of an imported asset (used by content preview and gameplay).
func build_asset_scene(asset_dir: String, metadata: Dictionary) -> Dictionary:
	var root := Spatial.new()
	root.name = "Asset"
	var total_tris := 0
	var errors: Array = []
	for mesh in metadata.get("meshes", []):
		var path: String = asset_dir.plus_file(String(mesh.get("file", "")))
		if not File.new().file_exists(path):
			errors.append("Missing mesh file: " + path)
			continue
		var built = build_mesh_scene(asset_dir, path)
		if not built["ok"]:
			errors.append(String(built["error"]))
			continue
		var spatial: Spatial = built["spatial"]
		spatial.name = "Mesh_" + String(mesh.get("source", "")).get_file()
		root.add_child(spatial)
		total_tris += int(built.get("triangles", 0))
	return {"ok": root.get_child_count() > 0, "spatial": root, "triangles": total_tris, "errors": errors}

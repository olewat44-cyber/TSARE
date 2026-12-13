# Inspects a Trainz asset folder and reports what can be imported.
#
# Formats handled by this importer:
#   .im   - Auran Indexed Mesh, parsed (INFO/CHNK/MATL/GEOM)
#   .obj  - Wavefront OBJ, parsed
#   .tga  - decoded by TsaTgaDecoder
#   .png/.jpg/.bmp - decoded by the engine, converted to PNG on import
#   .wav  - copied and loadable by Godot
# Formats detected but NOT converted: .fbx, .gltf/.glb (need the Godot editor
# importer), .kin (animation, structure not verified here), .trainzmesh,
# .ja (archive), .texture (Trainz compiled texture, unsupported).
class_name TsaAssetInspector
extends Reference

const ConfigParser := preload("res://addons/trainz_content_importer/core/config_parser.gd")
const IMParser := preload("res://addons/trainz_content_importer/core/im_parser.gd")
const ObjParser := preload("res://addons/trainz_content_importer/core/obj_parser.gd")
const AssetFiles := preload("res://addons/trainz_content_importer/core/asset_files.gd")
const TextureTxt := preload("res://addons/trainz_content_importer/core/texture_txt.gd")
const DependencyChecker := preload("res://addons/trainz_content_importer/core/dependency_checker.gd")

const STATUS_FULL := "fully_compatible"
const STATUS_PARTIAL := "partially_compatible"
const STATUS_CONVERT := "requires_conversion"
const STATUS_MISSING_DEPS := "missing_dependencies"
const STATUS_UNSUPPORTED := "unsupported"

const SUPPORTED_MESH_EXTS := [".im", ".obj"]
const KNOWN_MESH_EXTS := [".im", ".obj", ".fbx", ".gltf", ".glb", ".kin", ".trainzmesh"]
const AUDIO_EXTS := [".wav", ".ogg", ".mp3"]


static func inspect(asset_dir: String, library_index: Dictionary = {}) -> Dictionary:
	var report := {
		"ok": false,
		"error": "",
		"path": asset_dir,
		"name": asset_dir.get_file(),
		"username": "",
		"kind": "",
		"kuid": "",
		"author": "",
		"description": "",
		"trainz_build": 0.0,
		"category": "",
		"files": {"meshes": [], "images": [], "audio": [], "configs": [], "scripts": [], "unsupported": [], "other": 0},
		"meshes": [],
		"textures": [],
		"dependencies": [],
		"missing_dependencies": [],
		"issues": [],
		"status": STATUS_UNSUPPORTED,
		"warnings": []
	}
	var dir := Directory.new()
	if not dir.dir_exists(asset_dir):
		report["error"] = "Folder does not exist: " + asset_dir
		return report
	var config_path := asset_dir.plus_file("config.txt")
	if not File.new().file_exists(config_path):
		report["error"] = "No config.txt in folder (not a Trainz asset)"
		report["issues"].append({"severity": "error", "message": "Missing config.txt"})
		return report

	var cfg_result := ConfigParser.parse_file(config_path)
	if not cfg_result["ok"]:
		report["error"] = cfg_result["error"]
		return report
	var cfg: Dictionary = cfg_result["data"]
	report["config"] = cfg
	report["username"] = ConfigParser.get_str(cfg, "username", "")
	report["name"] = report["username"] if report["username"] != "" else asset_dir.get_file()
	report["kind"] = ConfigParser.get_str(cfg, "kind", "")
	report["author"] = ConfigParser.get_str(cfg, "author", "")
	report["description"] = ConfigParser.get_str(cfg, "description", "")
	report["trainz_build"] = ConfigParser.get_float(cfg, "trainz-build", 0.0)
	report["category_class"] = ConfigParser.get_str(cfg, "category-class", "")
	var kuid = cfg.get("kuid", {})
	if typeof(kuid) == TYPE_DICTIONARY:
		report["kuid"] = kuid.get("kuid", "")
	report["category"] = category_for_kind(report["kind"], ConfigParser.get_int(cfg, "engine", 0))

	var files = AssetFiles.new()
	files.scan(asset_dir)
	report["file_index"] = files

	for path in files.files:
		var ext: String = "." + String(path).get_extension().to_lower()
		var rel: String = String(path).replace(asset_dir + "/", "")
		if ext == ".im" or ext == ".obj" or ext == ".fbx" or ext == ".gltf" or ext == ".glb" or ext == ".kin" or ext == ".trainzmesh":
			report["files"]["meshes"].append(rel)
		elif AssetFiles.is_image(path):
			report["files"]["images"].append(rel)
		elif AUDIO_EXTS.has(ext):
			report["files"]["audio"].append(rel)
		elif path.get_file().to_lower() == "config.txt" or ext == ".texture.txt" or path.get_file().to_lower().ends_with(".texture.txt"):
			report["files"]["configs"].append(rel)
		elif ext == ".gs":
			report["files"]["scripts"].append(rel)
		elif ext == ".texture" or ext == ".ja" or ext == ".tja" or ext == ".exe" or ext == ".dll":
			report["files"]["unsupported"].append(rel)
		else:
			report["files"]["other"] = int(report["files"]["other"]) + 1

	# Parse every mesh that this importer can read.
	var seen_textures := {}
	var any_mesh_ok := false
	var any_mesh_failed := false
	var unsupported_mesh := false
	for rel in report["files"]["meshes"]:
		var path: String = asset_dir.plus_file(rel)
		var ext := "." + path.get_extension().to_lower()
		var entry := {"path": path, "rel": rel, "format": ext, "ok": false, "error": "",
			"vertices": 0, "triangles": 0, "chunks": 0, "attachments": 0, "materials": []}
		if not SUPPORTED_MESH_EXTS.has(ext):
			entry["error"] = "Format not converted by this importer"
			unsupported_mesh = true
			report["meshes"].append(entry)
			continue
		if ext == ".im":
			var parser = IMParser.new()
			var im = parser.parse_file(path)
			entry["ok"] = im["ok"]
			entry["error"] = im["error"]
			entry["vertices"] = im["vertices"]
			entry["triangles"] = im["triangles"]
			entry["chunks"] = im["chunks"].size()
			entry["attachments"] = im["attachments"].size()
			var warns: Array = im["warnings"]
			entry["warnings"] = warns
			for w in warns:
				report["warnings"].append(rel + ": " + String(w))
			if im["ok"]:
				for chunk in im["chunks"]:
					var mat = chunk["material"]
					entry["materials"].append(String(mat.get("name", "")))
					for tex in mat.get("textures", []):
						var resolved = files.resolve_texture(String(tex.get("source", "")), asset_dir)
						var key := String(tex.get("source", ""))
						if not seen_textures.has(key):
							seen_textures[key] = {
								"source": key,
								"path": resolved["path"],
								"texture_txt": resolved["texture_txt"],
								"resolved": resolved["path"] != "",
								"error": resolved["error"]
							}
		else:
			var obj = ObjParser.parse_file(path)
			entry["ok"] = obj["ok"]
			entry["error"] = obj["error"]
			entry["chunks"] = obj["groups"].size()
			for g in obj["groups"]:
				entry["vertices"] += g["vertices"].size()
				entry["triangles"] += g["indices"].size() / 3
				entry["materials"].append(String(g["material"]))
		if entry["ok"]:
			any_mesh_ok = true
		else:
			any_mesh_failed = true
			report["issues"].append({"severity": "error", "message": rel + ": " + String(entry["error"])})
		report["meshes"].append(entry)

	for key in seen_textures.keys():
		report["textures"].append(seen_textures[key])
		if not seen_textures[key]["resolved"]:
			report["issues"].append({"severity": "warning",
				"message": "Texture missing: " + String(key) + " (" + String(seen_textures[key]["error"]) + ")"})

	# Dependencies from kuid-table.
	var deps := DependencyChecker.extract_dependencies(cfg)
	report["dependencies"] = deps
	var missing := DependencyChecker.find_missing(deps, library_index, asset_dir)
	report["missing_dependencies"] = missing
	for m in missing:
		report["issues"].append({"severity": "warning", "message": "Missing dependency kuid " + String(m)})

	for u in report["files"]["unsupported"]:
		report["issues"].append({"severity": "warning",
			"message": "Not converted: " + String(u) + " (compiled/archived format)"})

	# Status decision.
	var missing_tex := false
	for t in report["textures"]:
		if not t["resolved"]:
			missing_tex = true
	var kind_ok = report["category"] != ""
	if not kind_ok:
		report["issues"].append({"severity": "error", "message": "Unsupported asset kind: " + String(report["kind"])})

	if not kind_ok or (not any_mesh_ok and report["files"]["meshes"].size() > 0):
		report["status"] = STATUS_UNSUPPORTED
	elif missing.size() > 0 and not any_mesh_ok:
		report["status"] = STATUS_MISSING_DEPS
	elif not any_mesh_ok and report["files"]["meshes"].size() == 0:
		report["status"] = STATUS_CONVERT
	elif any_mesh_failed or missing_tex or unsupported_mesh or missing.size() > 0:
		report["status"] = STATUS_PARTIAL
	else:
		var needs_texture_conversion := false
		for t in report["textures"]:
			if t["path"] != "" and t["path"].get_extension().to_lower() != "png":
				needs_texture_conversion = true
		report["status"] = STATUS_CONVERT if needs_texture_conversion else STATUS_FULL

	report["ok"] = true
	report["status_text"] = status_text(report["status"])
	return report


static func category_for_kind(kind: String, is_engine: int) -> String:
	match kind.to_lower():
		"traincar":
			if is_engine == 1:
				return "locomotives"
			return "rolling_stock"
		"track", "trackwood", "turntable":
			return "tracks"
		"scenery", "building", "mocrossing", "signal", "signalpost", "groundtexture":
			return "scenery"
		"bogey", "attachment", "corona", "mesh", "hornsound", "enginesound", "cab", "interior":
			return "parts"
		"enginespec":
			return "parts"
		_:
			return ""


static func status_text(status: String) -> String:
	match status:
		STATUS_FULL:
			return "Fully compatible"
		STATUS_PARTIAL:
			return "Partially compatible"
		STATUS_CONVERT:
			return "Requires conversion"
		STATUS_MISSING_DEPS:
			return "Missing dependencies"
		_:
			return "Unsupported"

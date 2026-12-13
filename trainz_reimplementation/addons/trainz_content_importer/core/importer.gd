# Trainz content import pipeline.
#
# Steps: inspect -> validate -> copy source -> convert meshes/textures ->
#        write metadata -> write compatibility report -> history entry.
#
# Imported layout (under the chosen content root):
#   <category>/<slug>/asset.json      metadata + file lists
#   <category>/<slug>/config.txt      original asset configuration
#   <category>/<slug>/source/         untouched copy of the addon folder
#   <category>/<slug>/meshes/         .im / .obj files used at runtime
#   <category>/<slug>/textures/       PNG conversions of referenced textures
#   <category>/<slug>/report.json     compatibility report
#
# Existing content is never overwritten unless allow_overwrite is true.
class_name TsaImporter
extends Reference

const Inspector := preload("res://addons/trainz_content_importer/core/asset_inspector.gd")
const TgaDecoder := preload("res://addons/trainz_content_importer/core/tga_decoder.gd")


static func slugify(text: String, kuid: String) -> String:
	var s := text.to_lower()
	var out := ""
	for i in range(s.length()):
		var c := s[i]
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
		elif c == " " or c == "-" or c == "_" or c == "/" or c == ".":
			out += "_"
	while out.find("__") >= 0:
		out = out.replace("__", "_")
	out = out.strip_edges()
	while out.begins_with("_"):
		out = out.substr(1)
	while out.ends_with("_"):
		out = out.substr(0, out.length() - 1)
	if out == "":
		out = "asset"
	if kuid != "":
		out += "_" + kuid.replace(":", "_").replace("-", "n")
	return out


static func make_dirs(path: String) -> bool:
	var d := Directory.new()
	if d.dir_exists(path):
		return true
	var parent := path.get_base_dir()
	if parent != "" and parent != path and not d.dir_exists(parent):
		if not make_dirs(parent):
			return false
	return d.make_dir(path) == OK


static func copy_file(from: String, to: String) -> bool:
	var src := File.new()
	if not src.file_exists(from):
		return false
	if src.open(from, File.READ) != OK:
		return false
	var data := src.get_buffer(src.get_len())
	src.close()
	var dst := File.new()
	if dst.open(to, File.WRITE) != OK:
		return false
	dst.store_buffer(data)
	dst.close()
	return true


static func copy_tree(from: String, to: String, skip_dirs: Array = []) -> int:
	make_dirs(to)
	var d := Directory.new()
	if d.open(from) != OK:
		return 0
	var copied := 0
	d.list_dir_begin(true, true)
	var name := d.get_next()
	while name != "":
		var src_path := from.plus_file(name)
		var dst_path := to.plus_file(name)
		if d.current_is_dir():
			if not skip_dirs.has(name.to_lower()):
				copied += copy_tree(src_path, dst_path, skip_dirs)
		elif copy_file(src_path, dst_path):
			copied += 1
		name = d.get_next()
	d.list_dir_end()
	return copied


static func import_asset(asset_dir: String, content_root: String, options: Dictionary = {}) -> Dictionary:
	var allow_overwrite: bool = bool(options.get("allow_overwrite", false))
	var library_index: Dictionary = options.get("library_index", {})
	var copy_source: bool = bool(options.get("copy_source", true))
	var convert_textures: bool = bool(options.get("convert_textures", true))

	var report = Inspector.inspect(asset_dir, library_index)
	if not report["ok"]:
		return {"ok": false, "error": report["error"], "report": report, "needs_confirmation": false}
	if report["status"] == Inspector.STATUS_UNSUPPORTED:
		return {"ok": false, "error": "Unsupported asset", "report": report, "needs_confirmation": false}

	var category: String = report["category"]
	if category == "":
		return {"ok": false, "error": "Unknown asset category", "report": report, "needs_confirmation": false}
	var slug := slugify(String(report["name"]), String(report["kuid"]))
	var target_dir := content_root.plus_file(category).plus_file(slug)
	var existed := Directory.new().dir_exists(target_dir)
	if existed and not allow_overwrite:
		return {
			"ok": false,
			"error": "Asset already imported: " + slug,
			"needs_confirmation": true,
			"target": target_dir,
			"report": report
		}

	if existed:
		_remove_tree(target_dir)
	if not make_dirs(target_dir.plus_file("meshes")) or not make_dirs(target_dir.plus_file("textures")):
		return {"ok": false, "error": "Cannot create target folder", "report": report, "needs_confirmation": false}

	var copied_source := 0
	if copy_source:
		copied_source = copy_tree(asset_dir, target_dir.plus_file("source"))

	copy_file(asset_dir.plus_file("config.txt"), target_dir.plus_file("config.txt"))

	var mesh_records: Array = []
	for entry in report["meshes"]:
		if not entry["ok"]:
			continue
		var rel_name: String = String(entry["rel"]).replace("/", "_")
		var dst := target_dir.plus_file("meshes").plus_file(rel_name)
		if copy_file(String(entry["path"]), dst):
			mesh_records.append({
				"file": "meshes/" + rel_name,
				"source": entry["rel"],
				"format": entry["format"],
				"vertices": entry["vertices"],
				"triangles": entry["triangles"],
				"chunks": entry["chunks"],
				"attachments": entry["attachments"]
			})

	# Texture conversion: resolve through .texture.txt, then write a PNG so the
	# game can decode it with load_png_from_buffer (works in exported builds).
	var texture_records: Array = []
	var texture_cache := {}
	var files_index = report.get("file_index", null)
	for tex in report["textures"]:
		if not tex["resolved"]:
			texture_records.append({"source": tex["source"], "file": "", "converted": false,
				"error": tex["error"]})
			continue
		var src_path: String = tex["path"]
		var base := src_path.get_file().get_basename()
		var png_name := base + ".png"
		var dst := target_dir.plus_file("textures").plus_file(png_name)
		var ok := false
		var copy_to := ""
		if convert_textures:
			ok = convert_texture_to_png(src_path, dst)
			if ok:
				copy_to = "textures/" + png_name
		if not ok:
			# Keep the original image; the runtime loader will decode it.
			var dst2 := target_dir.plus_file("textures").plus_file(src_path.get_file())
			if copy_file(src_path, dst2):
				copy_to = "textures/" + src_path.get_file()
				ok = true
		texture_cache[src_path] = copy_to
		texture_records.append({
			"source": tex["source"],
			"file": copy_to,
			"original": src_path,
			"converted": copy_to.ends_with(".png"),
			"error": ""
		})

	var meta := {
		"format": "tsa-asset-v1",
		"name": report["name"],
		"username": report["username"],
		"kind": report["kind"],
		"category": category,
		"kuid": report["kuid"],
		"author": report["author"],
		"description": report["description"],
		"trainz_build": report["trainz_build"],
		"category_class": report["category_class"],
		"status": report["status"],
		"imported_at": OS.get_unix_time(),
		"source_path": asset_dir,
		"meshes": mesh_records,
		"textures": texture_records,
		"dependencies": report["dependencies"],
		"missing_dependencies": report["missing_dependencies"],
		"warnings": report["warnings"],
		"issues": report["issues"]
	}
	_save_json(target_dir.plus_file("asset.json"), meta)
	var report_copy = report.duplicate(true)
	report_copy.erase("file_index")
	_save_json(target_dir.plus_file("report.json"), report_copy)

	return {
		"ok": true,
		"error": "",
		"needs_confirmation": false,
		"target": target_dir,
		"slug": slug,
		"category": category,
		"mesh_count": mesh_records.size(),
		"texture_count": texture_records.size(),
		"source_files": copied_source,
		"report": report
	}


static func convert_texture_to_png(src_path: String, dst_path: String) -> bool:
	var img = null
	var ext := src_path.get_extension().to_lower()
	if ext == "tga":
		var tga = TgaDecoder.decode_file(src_path)
		if tga["ok"]:
			img = tga["image"]
		else:
			return false
	else:
		img = Image.new()
		var f := File.new()
		if f.open(src_path, File.READ) != OK:
			return false
		var data := f.get_buffer(f.get_len())
		f.close()
		var err = OK
		match ext:
			"png":
				err = img.load_png_from_buffer(data)
			"jpg", "jpeg":
				err = img.load_jpg_from_buffer(data)
			"webp":
				err = img.load_webp_from_buffer(data)
			"bmp":
				err = img.load_bmp_from_buffer(data)
			_:
				err = img.load(src_path)
		if err != OK:
			return false
	if img == null or img.is_empty():
		return false
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img.save_png(dst_path) == OK


static func _save_json(path: String, data: Dictionary) -> bool:
	var f := File.new()
	if f.open(path, File.WRITE) != OK:
		return false
	f.store_string(JSON.print(data, "  "))
	f.close()
	return true


static func _remove_tree(path: String) -> void:
	var d := Directory.new()
	if not d.dir_exists(path):
		return
	d.open(path)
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

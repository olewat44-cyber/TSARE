# Recursive file index for a Trainz asset folder.
# Used for texture lookup: Trainz materials point at "<name>.texture" files that
# live next to a "<name>.texture.txt" describing the real image file.
class_name TsaAssetFiles
extends Reference

const ImageExts := [".png", ".jpg", ".jpeg", ".tga", ".bmp", ".dds", ".webp"]

var root := ""
var files: Array = []              # absolute paths
var by_basename := {}              # lower-case file name -> Array of paths
var by_stem := {}                  # lower-case name without extension -> Array of paths
var max_files := 20000


func scan(dir_path: String) -> void:
	root = dir_path
	files = []
	by_basename = {}
	by_stem = {}
	_scan(dir_path)


func _scan(dir_path: String) -> void:
	if files.size() >= max_files:
		return
	var d := Directory.new()
	if d.open(dir_path) != OK:
		return
	d.list_dir_begin(true, true)
	var name := d.get_next()
	while name != "":
		var full := dir_path.plus_file(name)
		if d.current_is_dir():
			_scan(full)
		else:
			_add(full)
			if files.size() >= max_files:
				break
		name = d.get_next()
	d.list_dir_end()


func _add(path: String) -> void:
	files.append(path)
	var base := path.get_file().to_lower()
	var stem := base.get_basename()
	if not by_basename.has(base):
		by_basename[base] = []
	by_basename[base].append(path)
	if not by_stem.has(stem):
		by_stem[stem] = []
	by_stem[stem].append(path)


func find_name(name: String, extensions: Array = []) -> String:
	var wanted := name.to_lower()
	if by_basename.has(wanted):
		return by_basename[wanted][0]
	return ""


func find_stem_with_exts(stem: String, extensions: Array) -> String:
	var key := stem.to_lower()
	if not by_stem.has(key):
		return ""
	for p in by_stem[key]:
		if extensions.has("." + p.get_extension().to_lower()):
			return p
	return ""


# Resolve a Trainz material texture reference to a real image file.
# Returns {"path": String, "texture_txt": String, "error": String}.
func resolve_texture(source: String, base_dir: String) -> Dictionary:
	if source == "":
		return {"path": "", "texture_txt": "", "error": "empty reference"}
	var norm := source.replace("\\", "/")
	var file_name := norm.get_file()

	# Direct image reference.
	if not file_name.to_lower().ends_with(".texture"):
		var direct := ""
		if base_dir != "" and File.new().file_exists(base_dir.plus_file(file_name)):
			direct = base_dir.plus_file(file_name)
		if direct == "":
			direct = find_name(file_name, ImageExts)
		if direct != "" and is_image(direct):
			return {"path": direct, "texture_txt": "", "error": ""}

	# "<name>.texture" -> find "<name>.texture.txt".
	var stem := file_name.get_basename()
	var txt := ""
	if base_dir != "":
		var local := base_dir.plus_file(stem + ".texture.txt")
		if File.new().file_exists(local):
			txt = local
	if txt == "":
		txt = find_name(stem + ".texture.txt")
	if txt == "":
		txt = find_name(stem.to_lower() + ".texture.txt")
	if txt != "":
		var meta = load("res://addons/trainz_content_importer/core/texture_txt.gd").parse_file(txt)
		if meta.get("ok", false):
			var primary: String = meta.get("primary", "")
			if primary != "":
				var p := ""
				var dir := txt.get_base_dir()
				if File.new().file_exists(dir.plus_file(primary)):
					p = dir.plus_file(primary)
				if p == "":
					p = find_name(primary.get_file(), ImageExts)
				if p == "":
					p = find_stem_with_exts(primary.get_file().get_basename(), ImageExts)
				if p != "":
					return {"path": p, "texture_txt": txt, "error": ""}
				return {"path": "", "texture_txt": txt, "error": "texture image missing: " + primary}

	# Fall back to a same-named image anywhere in the asset.
	var fallback := find_stem_with_exts(stem, ImageExts)
	if fallback != "":
		return {"path": fallback, "texture_txt": txt, "error": ""}
	return {"path": "", "texture_txt": txt, "error": "texture not found: " + source}


static func is_image(path: String) -> bool:
	return ImageExts.has("." + path.get_extension().to_lower())


func image_files() -> Array:
	var out: Array = []
	for p in files:
		if is_image(p):
			out.append(p)
	return out


func mesh_files() -> Array:
	var out: Array = []
	for p in files:
		var ext = "." + String(p).get_extension().to_lower()
		if ext == ".im" or ext == ".obj" or ext == ".fbx" or ext == ".gltf" or ext == ".glb" or ext == ".kin":
			out.append(p)
	return out

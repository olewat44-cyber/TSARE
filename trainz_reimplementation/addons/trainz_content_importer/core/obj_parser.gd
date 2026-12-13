# Wavefront OBJ parser used by the Trainz importer for .obj assets.
# Supports v / vt / vn, faces with v, v/vt, v//vn and v/vt/vn indexes,
# "o"/"g" groups, "usemtl" and "mtllib" (for a diffuse texture name only).
class_name TsaObj
extends Reference


static func parse_file(path: String) -> Dictionary:
	var f := File.new()
	if not f.file_exists(path):
		return {"ok": false, "error": "File not found: " + path, "groups": [], "mtllib": ""}
	if f.open(path, File.READ) != OK:
		return {"ok": false, "error": "Cannot open: " + path, "groups": [], "mtllib": ""}
	var text := f.get_as_text()
	f.close()
	return parse_text(text)


static func parse_text(text: String) -> Dictionary:
	if text.length() > 0 and text[0] == char(0xFEFF):
		text = text.substr(1)
	var positions: Array = []
	var uvs: Array = []
	var normals: Array = []
	var groups: Array = []
	var current := {"name": "default", "material": "", "vertices": [], "uvs": [], "normals": [], "indices": []}
	var mtllib := ""

	for raw_line in text.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
		var line: String = String(raw_line).strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var parts = line.split(" ", false)
		if parts.size() == 0:
			continue
		var tag: String = String(parts[0])
		if tag == "v" and parts.size() >= 4:
			positions.append(Vector3(parts[1].to_float(), parts[2].to_float(), parts[3].to_float()))
		elif tag == "vt" and parts.size() >= 3:
			uvs.append(Vector2(parts[1].to_float(), 1.0 - parts[2].to_float()))
		elif tag == "vn" and parts.size() >= 4:
			normals.append(Vector3(parts[1].to_float(), parts[2].to_float(), parts[3].to_float()))
		elif tag == "mtllib" and parts.size() >= 2:
			mtllib = parts[1]
		elif tag == "usemtl" and parts.size() >= 2:
			if current["indices"].size() > 0:
				groups.append(current)
				current = {"name": current["name"], "material": parts[1], "vertices": [], "uvs": [], "normals": [], "indices": []}
			else:
				current["material"] = parts[1]
		elif tag == "o" or tag == "g":
			if current["indices"].size() > 0:
				groups.append(current)
				current = {"name": parts[1] if parts.size() > 1 else "group", "material": "", "vertices": [], "uvs": [], "normals": [], "indices": []}
			else:
				current["name"] = parts[1] if parts.size() > 1 else "group"
		elif tag == "f" and parts.size() >= 4:
			# Fan triangulation of polygons.
			var corners: Array = []
			for i in range(1, parts.size()):
				var ref = parts[i]
				var sub = ref.split("/", true)
				var pi := int(sub[0])
				if pi < 0:
					pi = positions.size() + pi + 1
				var ti := int(sub[1]) if sub.size() > 1 and sub[1] != "" else 0
				if ti < 0:
					ti = uvs.size() + ti + 1
				var ni := int(sub[2]) if sub.size() > 2 and sub[2] != "" else 0
				if ni < 0:
					ni = normals.size() + ni + 1
				corners.append([pi - 1, ti - 1, ni - 1])
			for k in range(1, corners.size() - 1):
				for idx in [0, k, k + 1]:
					var c = corners[idx]
					var vi: int = c[0]
					var ti: int = c[1]
					var ni: int = c[2]
					var pos := Vector3.ZERO
					if vi >= 0 and vi < positions.size():
						pos = positions[vi]
					var uv := Vector2.ZERO
					if ti >= 0 and ti < uvs.size():
						uv = uvs[ti]
					var nrm := Vector3(0, 1, 0)
					if ni >= 0 and ni < normals.size():
						nrm = normals[ni]
					current["vertices"].append(pos)
					current["uvs"].append(uv)
					current["normals"].append(nrm)
					current["indices"].append(current["indices"].size())
	if current["indices"].size() > 0:
		groups.append(current)
	return {"ok": true, "error": "", "groups": groups, "mtllib": mtllib}


# Reads a diffuse texture name from a .mtl file (map_Kd).
static func mtl_texture(path: String) -> String:
	var f := File.new()
	if not f.file_exists(path) or f.open(path, File.READ) != OK:
		return ""
	var current_tex := ""
	var current_mat := ""
	for raw_line in f.get_as_text().split("\n"):
		var line: String = String(raw_line).strip_edges()
		if line.begins_with("newmtl "):
			current_mat = line.substr(7).strip_edges()
		elif line.begins_with("map_Kd "):
			current_tex = line.substr(7).strip_edges()
	f.close()
	return current_tex

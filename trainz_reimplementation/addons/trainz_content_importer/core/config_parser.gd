# Trainz config.txt parser (Auran/Trainz asset configuration).
#
# Format facts taken from the real assets in this workspace:
#   - optional UTF-8 BOM, CRLF line endings
#   - "key value" pairs, quoted strings that may span lines
#   - brace blocks: mesh-table { default { mesh "x.im" } }
#   - KUID tags: <kuid:501228:100385>, <kuid2:58969:100020:1>, <kuid:-3:10194>
#
# Produces a nested Dictionary. Keys are lower case. Comments start with ';'
# or '//' at the beginning of a token.
class_name TsaConfigParser
extends Reference


static func parse_file(path: String) -> Dictionary:
	var f := File.new()
	if not f.file_exists(path):
		return {"ok": false, "error": "File not found: " + path, "data": {}}
	if f.open(path, File.READ) != OK:
		return {"ok": false, "error": "Cannot open: " + path, "data": {}}
	var text := f.get_as_text()
	f.close()
	var data := parse_text(text)
	return {"ok": true, "error": "", "data": data}


static func parse_text(text: String) -> Dictionary:
	# Strip BOM and normalise line endings.
	if text.length() > 0 and text[0] == char(0xFEFF):
		text = text.substr(1)
	text = text.replace("\r\n", "\n").replace("\r", "\n")

	var root := {}
	var stack: Array = [root]
	var i := 0
	var n := text.length()
	var pending_key := ""

	while i < n:
		var c := text[i]
		if c == " " or c == "\t" or c == "\n":
			i += 1
			continue
		if c == ";":
			while i < n and text[i] != "\n":
				i += 1
			continue
		if c == "/" and i + 1 < n and text[i + 1] == "/":
			while i < n and text[i] != "\n":
				i += 1
			continue
		if c == "{":
			if pending_key != "":
				var block := {}
				stack.back()[pending_key] = block
				stack.push_back(block)
				pending_key = ""
			i += 1
			continue
		if c == "}":
			if stack.size() > 1:
				stack.pop_back()
			pending_key = ""
			i += 1
			continue
		# Read one token (quoted or bare).
		var token := ""
		var start := i
		if c == "\"":
			i += 1
			while i < n:
				var ch := text[i]
				if ch == "\\" and i + 1 < n:
					var esc := text[i + 1]
					if esc == "n":
						token += "\n"
					elif esc == "t":
						token += "\t"
					elif esc == "\"":
						token += "\""
					elif esc == "\\":
						token += "\\"
					else:
						token += esc
					i += 2
					continue
				if ch == "\"":
					i += 1
					break
				token += ch
				i += 1
		elif c == "<":
			# KUID tag, read to '>'.
			while i < n and text[i] != ">":
				token += text[i]
				i += 1
			if i < n:
				token += ">"
				i += 1
		else:
			while i < n:
				var ch2 := text[i]
				if ch2 == " " or ch2 == "\t" or ch2 == "\n" or ch2 == "{" or ch2 == "}" or ch2 == "\"":
					break
				token += ch2
				i += 1
		if i == start:
			i += 1
			continue
		if pending_key == "":
			pending_key = token.to_lower()
		else:
			stack.back()[pending_key] = _convert_value(token)
			pending_key = ""
	if pending_key != "" and stack.size() >= 1:
		stack.back()[pending_key] = ""
	return root


static func _convert_value(token: String):
	if token.begins_with("<") and token.ends_with(">"):
		return parse_kuid(token)
	if token.is_valid_integer():
		return int(token)
	var fl = token.to_float()
	# Only accept a float when the whole token is numeric.
	if token.find(".") >= 0 and token.replace(".", "").replace("-", "").is_valid_integer():
		return fl
	return token

# "kuid2:58969:100020:1" -> {"kuid": "58969:100020", "user": 58969, "asset": 100020,
#                            "revision": 1, "kind": "kuid2"}
static func parse_kuid(raw: String) -> Dictionary:
	var s := raw.strip_edges()
	if s.begins_with("<"):
		s = s.substr(1)
	if s.ends_with(">"):
		s = s.substr(0, s.length() - 1)
	var parts := s.split(":", true)
	var out := {"kuid": s, "kind": "", "user": 0, "asset": 0, "revision": 0, "valid": false}
	if parts.size() < 3:
		return out
	out["kind"] = parts[0].to_lower()
	var ok := false
	if parts[0].to_lower().begins_with("kuid"):
		if parts.size() >= 4:
			out["user"] = int(parts[1])
			out["asset"] = int(parts[2])
			out["revision"] = int(parts[3])
		else:
			out["user"] = int(parts[1])
			out["asset"] = int(parts[2])
		ok = true
	out["valid"] = ok
	out["kuid"] = str(out["user"]) + ":" + str(out["asset"])
	return out


static func get_str(cfg: Dictionary, key: String, def: String = "") -> String:
	var v = cfg.get(key, def)
	if typeof(v) == TYPE_STRING:
		return v
	return def


static func get_float(cfg: Dictionary, key: String, def: float = 0.0) -> float:
	var v = cfg.get(key, def)
	if typeof(v) == TYPE_REAL or typeof(v) == TYPE_INT:
		return float(v)
	if typeof(v) == TYPE_STRING:
		return v.to_float()
	return def


static func get_int(cfg: Dictionary, key: String, def: int = 0) -> int:
	var v = cfg.get(key, def)
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_REAL:
		return int(v)
	if typeof(v) == TYPE_STRING and v.is_valid_integer():
		return int(v)
	return def


# Flatten mesh-table blocks into an ordered list of mesh records.
static func mesh_entries(cfg: Dictionary, base_dir: String) -> Array:
	var out: Array = []
	var table = cfg.get("mesh-table", {})
	if typeof(table) != TYPE_DICTIONARY:
		table = cfg.get("mesh-table-lod", table)
	if typeof(table) != TYPE_DICTIONARY:
		return out
	for name in table.keys():
		var entry = table[name]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var mesh := get_str(entry, "mesh", "")
		if mesh == "":
			continue
		out.append({
			"name": String(name),
			"mesh": mesh,
			"path": base_dir.plus_file(mesh.replace("\\", "/")),
			"auto_create": get_int(entry, "auto-create", 1) != 0,
			"att_parent": get_str(entry, "att-parent", ""),
			"position": _vec(entry.get("position", "0,0,0")),
			"orientation": _vec(entry.get("orientation", "0,0,0")),
			"light": get_int(entry, "light", 0) != 0
		})
	return out


static func _vec(v) -> Vector3:
	if typeof(v) != TYPE_STRING:
		return Vector3.ZERO
	var p = v.split(",", false)
	if p.size() < 3:
		return Vector3.ZERO
	return Vector3(p[0].to_float(), p[1].to_float(), p[2].to_float())

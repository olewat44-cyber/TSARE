# Trainz dependency checking.
#
# Dependencies are the <kuid:...> entries in the "kuid-table" block of
# config.txt. Built-in Trainz KUIDs (negative user ids such as <kuid:-3:10194>)
# are part of the Trainz installation, not of a content folder, so they are
# reported separately as "built-in" instead of "missing".
class_name TsaDependencyChecker
extends Reference

const ConfigParser := preload("res://addons/trainz_content_importer/core/config_parser.gd")


static func extract_dependencies(cfg: Dictionary) -> Array:
	var out: Array = []
	var table = cfg.get("kuid-table", {})
	if typeof(table) != TYPE_DICTIONARY:
		return out
	for key in table.keys():
		var value = table[key]
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var kuid := String(value.get("kuid", ""))
		if kuid == "":
			continue
		out.append({
			"slot": String(key),
			"kuid": kuid,
			"user": int(value.get("user", 0)),
			"asset": int(value.get("asset", 0)),
			"revision": int(value.get("revision", 0)),
			"builtin": int(value.get("user", 0)) < 0
		})
	return out


# library_index: {"<user>:<asset>": [asset_dir, ...]}
static func find_missing(deps: Array, library_index: Dictionary, own_dir: String = "") -> Array:
	var missing: Array = []
	for dep in deps:
		if dep["builtin"]:
			continue
		var key: String = String(dep["kuid"])
		if library_index.has(key) and library_index[key].size() > 0:
			var found_dir: String = library_index[key][0]
			if own_dir != "" and found_dir == own_dir:
				continue
			continue
		missing.append(key)
	return missing


# Builds {"kuid": [dir, ...]} from a list of asset folders.
static func build_library_index(asset_dirs: Array) -> Dictionary:
	var index := {}
	for dir in asset_dirs:
		var cfg_path: String = String(dir).plus_file("config.txt")
		if not File.new().file_exists(cfg_path):
			continue
		var res := ConfigParser.parse_file(cfg_path)
		if not res["ok"]:
			continue
		var cfg: Dictionary = res["data"]
		var kuid = cfg.get("kuid", {})
		if typeof(kuid) != TYPE_DICTIONARY:
			continue
		var key := String(kuid.get("kuid", ""))
		if key == "":
			continue
		if not index.has(key):
			index[key] = []
		index[key].append(String(dir))
	return index


# Circular dependency detection inside the asset graph.
# graph: {"kuid": ["dep_kuid", ...]}
static func find_cycles(graph: Dictionary) -> Array:
	var cycles: Array = []
	var state := {}
	for node in graph.keys():
		if not state.has(node):
			_walk(String(node), graph, state, [], cycles)
	return cycles


static func _walk(node: String, graph: Dictionary, state: Dictionary, path: Array, cycles: Array) -> void:
	state[node] = 1
	path.append(node)
	var children: Array = graph.get(node, [])
	for child in children:
		var key := String(child)
		if not state.has(key):
			_walk(key, graph, state, path, cycles)
		elif int(state[key]) == 1:
			var at := path.find(key)
			if at >= 0:
				var cycle := path.slice(at, path.size())
				cycle.append(key)
				if cycles.size() < 32:
					cycles.append(cycle)
	state[node] = 2
	path.pop_back()

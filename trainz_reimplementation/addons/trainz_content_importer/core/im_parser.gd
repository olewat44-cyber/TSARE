# Trainz / Auran "Indexed Mesh" (.im) binary parser.
#
# Format facts verified against real assets in this workspace and against the
# documented chunk layout (JIRF container -> IDXM resource -> INFO/CHNK/MATL/GEOM):
#
#   JIRF <u32 payload_size> IDXM
#   INFO <u32 len>  version:u32 position:3f rotation:4f chunk_count:u32
#                   [>=102] max_influences:2u32 [>=104] bounds_min:3f bounds_max:3f
#   CHNK <u32 len>  version:u32 index:u32 { MATL ... GEOM ... }
#   MATL <u32 len>  version:u32 [>=102] name:jetstr props {jetstr jetstr}
#                   two_sided:u32 [>=102] opacity:f32 ambient:3f diffuse:3f
#                   specular:3f emissive:3f shininess:f32 texture_count:u32
#                   { slot:u32 source:jetstr amount:f32 }
#   GEOM <u32 len>  version:u32 [>=101] prim_flags:u32 [>=201] tangents:u32
#                   area:f32 vertex_count:u32 prim_count:u32 [>=101] index_count:u32
#                   face_normal_count:u32 [103/104] uv_set_count:u32 [>=102]
#                   max_influences:u32 [>=200] parent_bone:jetstr
#                   vertex:3f + uv_set_count * 2f
#                   indices:u16|u32  normals:3f  face_normals:3f
#                   [104] optional rgba8 per vertex [>=201] tangents:3f
#   ATCH  attachments    SKEL/INFL bone data
#
# JET strings are u32 length; 0x40000000 marks UTF-16LE strings.
#
# This is a parser for user-owned/ freeware content. It does not touch DRM.
class_name TsaIM
extends Reference

const MAX_VERTICES := 20000000
const MAX_INDICES := 100000000
const MAX_STRINGS := 1000000

var warnings: Array = []
var error := ""

var _bytes: PoolByteArray


class Reader:
	var buf: StreamPeerBuffer
	var start := 0
	var end := 0
	var label := ""
	var failed := false
	var error := ""
	var source_data: PoolByteArray

	func _init(data: PoolByteArray, s: int, e: int, l: String):
		buf = StreamPeerBuffer.new()
		buf.big_endian = false
		buf.data_array = data
		start = s
		end = e
		label = l
		buf.seek(s)

	func tell() -> int:
		return buf.get_position()

	func remaining() -> int:
		return end - buf.get_position()

	func _fail(msg: String) -> void:
		if not failed:
			failed = true
			error = msg

	func read(n: int) -> PoolByteArray:
		if n < 0 or buf.get_position() + n > end:
			_fail("Unexpected end of " + label + " at " + str(buf.get_position()))
			return PoolByteArray()
		var res = buf.get_data(n)
		if res[0] != OK:
			_fail("Read error in " + label)
			return PoolByteArray()
		return res[1]

	func u8() -> int:
		if buf.get_position() + 1 > end:
			_fail("u8 past end of " + label)
			return 0
		return buf.get_u8()

	func u16() -> int:
		if buf.get_position() + 2 > end:
			_fail("u16 past end of " + label)
			return 0
		return buf.get_u16()

	func u32() -> int:
		if buf.get_position() + 4 > end:
			_fail("u32 past end of " + label)
			return 0
		return buf.get_u32()

	func f32() -> float:
		if buf.get_position() + 4 > end:
			_fail("f32 past end of " + label)
			return 0.0
		return buf.get_float()

	func floats(count: int) -> PoolRealArray:
		var out := PoolRealArray()
		out.resize(count)
		for i in range(count):
			out[i] = f32()
		return out

	func jet_string() -> String:
		if remaining() < 4:
			_fail("Missing JET string length")
			return ""
		var raw := u32()
		var wide := (raw & 0x40000000) != 0
		var length := raw & 0x3FFFFFFF
		if length > MAX_STRINGS or length > remaining():
			_fail("Invalid JET string length " + str(length))
			return ""
		var bytes := read(length)
		if bytes.size() == 0:
			return ""
		if wide:
			var s := ""
			var i := 0
			while i + 1 < bytes.size():
				var code := bytes[i] | (bytes[i + 1] << 8)
				if code != 0:
					s += char(code)
				i += 2
			return s
		return bytes.get_string_from_utf8().replace(char(0), "")

	func padding(bytes: PoolByteArray) -> bool:
		for b in bytes:
			if b != 0:
				return false
		return true


# Small helper that builds a Reader over the same backing buffer.
# GDScript inner classes cannot call sibling constructors with extra data, so
# this function is defined on the parser and used by Reader.sub_reader through
# a static-like call below.
func make_reader(s: int, e: int, l: String) -> Reader:
	var r := Reader.new(_bytes, s, e, l)
	r.source_data = _bytes
	return r


func _read_chunk(r: Reader) -> Dictionary:
	var offset := r.tell()
	var chunk_id := r.read(4).get_string_from_ascii()
	var size := r.u32()
	if r.failed:
		return {"id": "", "reader": make_reader(offset, offset, "bad"), "offset": offset}
	var payload_start := r.tell()
	if size < 0 or payload_start + size > r.end:
		r.failed = true
		r.error = "Chunk " + chunk_id + " exceeds its parent"
		return {"id": "", "reader": make_reader(offset, offset, "bad"), "offset": offset}
	r.buf.seek(payload_start + size)
	return {"id": chunk_id, "reader": make_reader(payload_start, payload_start + size, chunk_id), "offset": offset}


func _is_padding(r: Reader, n: int) -> bool:
	var pos := r.tell()
	var b := r.read(n)
	r.buf.seek(pos)
	return r.padding(b)


func parse_file(path: String) -> Dictionary:
	var f := File.new()
	if not f.file_exists(path):
		return _error_result("File not found: " + path)
	if f.open(path, File.READ) != OK:
		return _error_result("Cannot open: " + path)
	_bytes = f.get_buffer(f.get_len())
	f.close()
	return parse_buffer(_bytes)


func parse_buffer(data: PoolByteArray) -> Dictionary:
	_bytes = data
	warnings = []
	error = ""
	if data.size() < 12:
		return _error_result("File too small to be an Indexed Mesh")
	var head := _str_at(data, 0, 4)
	var resource := "JIRF/IDXM"
	var start := 0
	if head == "JIRF":
		var declared := _u32_at(data, 4)
		var resource_end := 8 + declared
		if resource_end > data.size():
			warnings.append("Declared JIRF size exceeds file size; using available bytes")
			resource_end = data.size()
		if _str_at(data, 8, 4) != "IDXM":
			return _error_result("JIRF resource is not IDXM")
		start = 12
		var r = make_reader(start, resource_end, "IDXM")
		return _parse_resource(r, resource)
	elif head == "IDXM":
		warnings.append("Raw IDXM without JIRF wrapper")
		var r2 = make_reader(4, data.size(), "IDXM")
		return _parse_resource(r2, "raw IDXM")
	return _error_result("Not a Trainz Indexed Mesh (no JIRF/IDXM header)")


func _parse_resource(r: Reader, resource: String) -> Dictionary:
	var info := {}
	var chunks: Array = []
	var attachments: Array = []
	var bones := {}
	var unknown: Array = []
	var expected_chunks := -1

	while r.remaining() >= 8:
		if _is_padding(r, min(32, r.remaining())):
			break
		var chunk = _read_chunk(r)
		if r.failed:
			break
		var id: String = chunk["id"]
		var payload: Reader = chunk["reader"]
		if id == "INFO":
			info = _parse_info(payload)
			expected_chunks = int(info.get("chunk_count", -1))
		elif id == "CHNK" or id == "ATTR":
			var mc = _parse_mesh_chunk(payload, chunks.size())
			if typeof(mc) == TYPE_DICTIONARY:
				chunks.append(mc)
		elif id == "ATCH":
			attachments = _parse_attachments(payload)
		elif id == "SKEL":
			_parse_skeleton(payload, bones)
		elif id == "INFL":
			_parse_influences(payload, bones)
		else:
			unknown.append(id)
		if r.failed:
			break
		if info.empty():
			# INFO may follow geometry in damaged files; keep going.
			pass

	if chunks.empty():
		return _error_result(error if error != "" else "No readable CHNK geometry found")
	if expected_chunks >= 0 and expected_chunks != chunks.size():
		warnings.append("INFO declares " + str(expected_chunks) + " chunks, read " + str(chunks.size()))

	var vertices := 0
	var triangles := 0
	for c in chunks:
		vertices += c["geometry"]["vertices"].size()
		triangles += c["geometry"]["indices"].size() / 3
	var result := {
		"ok": true,
		"error": "",
		"warnings": warnings,
		"resource": resource,
		"info": info,
		"chunks": chunks,
		"attachments": attachments,
		"bones": bones,
		"unknown_chunks": unknown,
		"vertices": vertices,
		"triangles": triangles
	}
	return result


func _parse_info(r: Reader) -> Dictionary:
	var version := r.u32()
	var position := r.floats(3)
	var rotation := r.floats(4)
	var count := r.u32()
	if version >= 102 and r.remaining() >= 8:
		r.u32()
		r.u32()
	var bmin := Vector3()
	var bmax := Vector3()
	if version >= 104 and r.remaining() >= 24:
		var lo := r.floats(3)
		var hi := r.floats(3)
		bmin = Vector3(lo[0], lo[1], lo[2])
		bmax = Vector3(hi[0], hi[1], hi[2])
	return {
		"version": version,
		"position": Vector3(position[0], position[1], position[2]),
		"rotation": Quat(rotation[0], rotation[1], rotation[2], rotation[3]),
		"chunk_count": count,
		"bounds_min": bmin,
		"bounds_max": bmax
	}


func _parse_mesh_chunk(r: Reader, fallback_index: int) -> Dictionary:
	if r.remaining() < 4:
		return {}
	var chunk_version := r.u32()
	var chunk_index := fallback_index
	if r.remaining() >= 4:
		var peek := r.buf.get_position()
		var tag := r.read(4).get_string_from_ascii()
		r.buf.seek(peek)
		if tag != "MATL" and tag != "GEOM" and tag != "NINF":
			chunk_index = r.u32()
	var material := {}
	var geometry := {}
	while r.remaining() >= 8:
		var chunk = _read_chunk(r)
		var id: String = chunk["id"]
		var payload: Reader = chunk["reader"]
		if id == "MATL":
			material = _parse_material(payload, chunk_index)
		elif id == "GEOM":
			geometry = _parse_geometry(payload, chunk_index)
		if r.failed:
			break
	if geometry.empty():
		warnings.append("Chunk " + str(chunk_index) + " has no readable GEOM")
		return {}
	if material.empty():
		material = _default_material(chunk_index)
	return {
		"index": chunk_index,
		"version": chunk_version,
		"material": material,
		"geometry": geometry
	}


func _default_material(chunk_index: int) -> Dictionary:
	return {
		"name": "material_" + str(chunk_index),
		"version": 0,
		"two_sided": false,
		"opacity": 1.0,
		"diffuse": Color(1, 1, 1),
		"specular": Color(0, 0, 0),
		"emissive": Color(0, 0, 0),
		"shininess": 0.0,
		"textures": []
	}


func _parse_material(r: Reader, chunk_index: int) -> Dictionary:
	var version := r.u32()
	var body_start := r.tell()
	var with_name := version >= 102
	var candidates := [with_name]
	if not with_name:
		candidates = [false, true]
	for use_name in candidates:
		var trial = make_reader(body_start, r.end, r.label)
		var m = _parse_material_body(trial, chunk_index, version, use_name)
		if not trial.failed and not m.empty():
			return m
	return {}


func _parse_material_body(r: Reader, chunk_index: int, version: int, with_name: bool) -> Dictionary:
	var mat_name := "material_" + str(chunk_index)
	if with_name:
		var n := r.jet_string()
		if n != "":
			mat_name = n
		if version >= 102:
			var prop_count := r.u32()
			if prop_count > 10000:
				return {}
			for _i in range(prop_count):
				var k := r.jet_string()
				var v := r.jet_string()
				if k == "name" and v != "":
					mat_name = v
	var two_sided := r.u32()
	if two_sided != 0 and two_sided != 1:
		return {}
	var opacity := 1.0
	if version >= 102:
		opacity = r.f32()
	var ambient := r.floats(3)
	var diffuse := r.floats(3)
	var specular := r.floats(3)
	var emissive := r.floats(3)
	var shininess := r.f32()
	var tex_count := r.u32()
	if tex_count > 4096:
		return {}
	var textures: Array = []
	for _i in range(tex_count):
		var slot := r.u32()
		var source := r.jet_string()
		var amount := r.f32()
		textures.append({"slot": slot, "source": source, "amount": amount})
	if r.failed:
		return {}
	return {
		"name": mat_name,
		"version": version,
		"two_sided": two_sided != 0,
		"opacity": opacity,
		"diffuse": Color(diffuse[0], diffuse[1], diffuse[2]),
		"ambient": Color(ambient[0], ambient[1], ambient[2]),
		"specular": Color(specular[0], specular[1], specular[2]),
		"emissive": Color(emissive[0], emissive[1], emissive[2]),
		"shininess": shininess,
		"textures": textures
	}


func _parse_geometry(r: Reader, chunk_index: int) -> Dictionary:
	var version := r.u32()
	var primitive_flags := 4
	if version >= 101:
		primitive_flags = r.u32()
	var use_tangents := false
	if version >= 201:
		use_tangents = r.u32() != 0
	var area := r.f32()
	var vertex_count := r.u32()
	var primitive_count := r.u32()
	var index_count := 0
	var face_normal_count := 0
	if version >= 101:
		index_count = r.u32()
		face_normal_count = r.u32()
	else:
		var stride := 3
		if primitive_flags == 2:
			stride = 2
		elif primitive_flags == 1:
			stride = 1
		index_count = primitive_count * stride
	var uv_set_count := 1
	if version == 103 or version == 104:
		uv_set_count = r.u32()
	var max_influences := 0
	if version >= 102:
		max_influences = r.u32()
	var parent_bone := ""
	if version >= 200:
		parent_bone = r.jet_string()
	if r.failed:
		return {}
	if vertex_count > MAX_VERTICES or index_count > MAX_INDICES:
		error = "Implausible geometry counts in chunk " + str(chunk_index)
		return {}
	if uv_set_count < 1 or uv_set_count > 32:
		error = "Unsupported UV set count"
		return {}
	if vertex_count <= 0:
		error = "Chunk has no vertices"
		return {}

	var body_start := r.tell()
	var index_sizes := [2, 4]
	if vertex_count > 65535:
		index_sizes = [4, 2]
	for isize in index_sizes:
		var trial = make_reader(body_start, r.end, r.label)
		var g = _parse_geometry_body(trial, version, primitive_flags, use_tangents, vertex_count,
			index_count, face_normal_count, uv_set_count, max_influences, parent_bone, isize)
		if not trial.failed and not g.empty():
			if isize == 4:
				warnings.append("Chunk " + str(chunk_index) + ": nonstandard 32-bit indices")
			if parent_bone != "":
				warnings.append("Chunk " + str(chunk_index) + " is bound to bone " + parent_bone + " (rigid bind, not animated)")
			return g
	if error == "":
		error = "Could not decode GEOM " + str(version) + " in chunk " + str(chunk_index)
	return {}


func _parse_geometry_body(r: Reader, version: int, primitive_flags: int, use_tangents: bool,
		vertex_count: int, index_count: int, face_normal_count: int, uv_set_count: int,
		max_influences: int, parent_bone: String, index_size: int) -> Dictionary:
	var needed := vertex_count * (12 + uv_set_count * 8) + index_count * index_size \
		+ vertex_count * 12 + face_normal_count * 12
	if version >= 201 and use_tangents:
		needed += vertex_count * 12
	if needed > r.remaining():
		return {}

	var verts := PoolVector3Array()
	var uvs := PoolVector2Array()
	verts.resize(vertex_count)
	uvs.resize(vertex_count)
	for i in range(vertex_count):
		var x := r.f32()
		var y := r.f32()
		var z := r.f32()
		for s in range(uv_set_count):
			var u := r.f32()
			var v := r.f32()
			if s == 0:
				uvs[i] = Vector2(u, 1.0 - v)
		# Trainz is Z-up. Rotate to Godot's Y-up: (x, y, z) -> (x, z, -y).
		verts[i] = Vector3(x, z, -y)

	var indices := PoolIntArray()
	indices.resize(index_count)
	for i in range(index_count):
		var idx := r.u16() if index_size == 2 else r.u32()
		if idx >= vertex_count:
			return {}
		indices[i] = idx

	var normals := PoolVector3Array()
	normals.resize(vertex_count)
	for i in range(vertex_count):
		var nx := r.f32()
		var ny := r.f32()
		var nz := r.f32()
		normals[i] = Vector3(nx, nz, -ny).normalized()
	for _i in range(face_normal_count):
		r.f32()
		r.f32()
		r.f32()

	if version == 104 and r.remaining() >= vertex_count * 4:
		for _i in range(vertex_count):
			r.u8()
			r.u8()
			r.u8()
			r.u8()
	if version >= 201 and use_tangents:
		for _i in range(vertex_count):
			r.f32()
			r.f32()
			r.f32()
	if r.failed:
		return {}

	return {
		"version": version,
		"primitive_flags": primitive_flags,
		"area": 0.0,
		"vertices": verts,
		"uvs": uvs,
		"normals": normals,
		"indices": indices,
		"parent_bone": parent_bone,
		"max_influences": max_influences,
		"index_size": index_size,
		"uv_sets": uv_set_count
	}


func _parse_attachments(r: Reader) -> Array:
	var version := r.u32()
	var count := r.u32()
	if count > 100000:
		return []
	var out: Array = []
	for _i in range(count):
		var name := r.jet_string()
		var orientation := r.floats(9)
		var pos := r.floats(3)
		out.append({
			"name": name,
			"position": Vector3(pos[0], pos[2], -pos[1]),
			"orientation": orientation
		})
	if version != 100:
		warnings.append("ATCH version " + str(version) + " read as v100 layout")
	return out


func _parse_skeleton(r: Reader, bones: Dictionary) -> void:
	r.u32()
	while r.remaining() >= 8:
		var chunk = _read_chunk(r)
		if chunk["id"] == "BONE":
			_parse_bone(chunk["reader"], "", bones)
		if r.failed:
			break


func _parse_bone(r: Reader, parent: String, bones: Dictionary) -> void:
	r.u32()
	var name := r.jet_string()
	var pos := r.floats(3)
	var quat := r.floats(4)
	var child_count := r.u32()
	bones[name] = {"name": name, "parent": parent, "position": Vector3(pos[0], pos[2], -pos[1])}
	var read_children := 0
	while r.remaining() >= 8 and read_children < child_count:
		var chunk = _read_chunk(r)
		if chunk["id"] != "BONE":
			continue
		read_children += 1
		_parse_bone(chunk["reader"], name, bones)


func _parse_influences(r: Reader, bones: Dictionary) -> void:
	r.u32()
	var count := r.u32()
	if count > 100000:
		return
	for _i in range(count):
		var name := r.jet_string()
		var parent := r.jet_string()
		var pos := r.floats(3)
		var orient := r.floats(9)
		var influence_chunks := r.u32()
		if influence_chunks > 100000:
			return
		for _j in range(influence_chunks):
			r.u32()
			var influence_count := r.u32()
			if influence_count > 1000000:
				return
			r.read(influence_count * 20)
		if not bones.has(name):
			bones[name] = {"name": name, "parent": parent, "position": Vector3(pos[0], pos[2], -pos[1])}
	if r.failed:
		return


func _str_at(data: PoolByteArray, offset: int, length: int) -> String:
	var s := ""
	for i in range(offset, offset + length):
		if i >= data.size():
			break
		s += char(data[i])
	return s


func _u32_at(data: PoolByteArray, offset: int) -> int:
	if offset + 4 > data.size():
		return 0
	return data[offset] | (data[offset + 1] << 8) | (data[offset + 2] << 16) | (data[offset + 3] << 24)


func _error_result(msg: String) -> Dictionary:
	error = msg
	return {
		"ok": false,
		"error": msg,
		"warnings": warnings,
		"resource": "",
		"info": {},
		"chunks": [],
		"attachments": [],
		"bones": {},
		"unknown_chunks": [],
		"vertices": 0,
		"triangles": 0
	}

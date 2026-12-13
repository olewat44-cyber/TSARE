# Builds Godot meshes and materials from parsed Trainz .im data.
#
# Orientation: the parser already rotates Z-up -> Y-up. Textures are cached by
# path so a consist of several cars shares its textures.
class_name TsaImMesh
extends Reference

const TextureTxt := preload("res://addons/trainz_content_importer/core/texture_txt.gd")
const TgaDecoder := preload("res://addons/trainz_content_importer/core/tga_decoder.gd")


# Returns {"ok", "error", "spatial", "triangles", "vertices", "warnings", "materials"}
static func build(im: Dictionary, files, base_dir: String, texture_cache: Dictionary) -> Dictionary:
	var warnings: Array = []
	var root := Spatial.new()
	root.name = "TrainzMesh"
	var triangles := 0
	var vertices := 0
	var materials: Array = []

	for chunk in im.get("chunks", []):
		var geom: Dictionary = chunk["geometry"]
		var mat_data: Dictionary = chunk["material"]
		var arrays := []
		arrays.resize(ArrayMesh.ARRAY_MAX)
		arrays[ArrayMesh.ARRAY_VERTEX] = geom["vertices"]
		arrays[ArrayMesh.ARRAY_NORMAL] = geom["normals"]
		arrays[ArrayMesh.ARRAY_TEX_UV] = geom["uvs"]
		arrays[ArrayMesh.ARRAY_INDEX] = geom["indices"]
		var prim := Mesh.PRIMITIVE_TRIANGLES
		if geom["primitive_flags"] == 2:
			prim = Mesh.PRIMITIVE_LINES
		elif geom["primitive_flags"] == 1:
			prim = Mesh.PRIMITIVE_POINTS

		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(prim, arrays)
		mesh.surface_set_name(0, String(mat_data.get("name", "surface")))
		var mi := MeshInstance.new()
		mi.name = "chunk_" + str(chunk["index"])
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_ON
		var mat = make_material(mat_data, files, base_dir, texture_cache, warnings)
		if mat == null:
			mat = SpatialMaterial.new()
		mi.material_override = mat
		root.add_child(mi)
		triangles += int(geom["indices"].size() / 3)
		vertices += geom["vertices"].size()
		var tex_path := ""
		if mat.has_meta("texture_path"):
			tex_path = String(mat.get_meta("texture_path"))
		materials.append({"name": mat_data.get("name", ""), "texture": tex_path})

	if root.get_child_count() == 0:
		root.free()
		return {"ok": false, "error": "No surfaces could be built", "spatial": null,
			"triangles": 0, "vertices": 0, "warnings": warnings, "materials": materials}

	return {"ok": true, "error": "", "spatial": root, "triangles": triangles,
		"vertices": vertices, "warnings": warnings, "materials": materials}


static func make_material(mat_data: Dictionary, files, base_dir: String, texture_cache: Dictionary, warnings: Array) -> SpatialMaterial:
	var mat := SpatialMaterial.new()
	mat.resource_name = String(mat_data.get("name", "material"))
	var diffuse = mat_data.get("diffuse", Color(1, 1, 1))
	if typeof(diffuse) != TYPE_COLOR:
		diffuse = Color(1, 1, 1)
	mat.albedo_color = diffuse
	var opacity: float = float(mat_data.get("opacity", 1.0))
	if opacity < 0.999:
		mat.flags_transparent = true
		mat.params_blend_mode = SpatialMaterial.BLEND_MODE_MIX
		mat.albedo_color = Color(diffuse.r, diffuse.g, diffuse.b, clamp(opacity, 0.0, 1.0))
	if bool(mat_data.get("two_sided", false)):
		mat.params_cull_mode = SpatialMaterial.CULL_DISABLED
	var specular = mat_data.get("specular", Color(0, 0, 0))
	if typeof(specular) == TYPE_COLOR:
		mat.metallic = 0.0
		mat.roughness = clamp(1.0 - float(mat_data.get("shininess", 0.0)), 0.15, 1.0)
	var emissive = mat_data.get("emissive", Color(0, 0, 0))
	if typeof(emissive) == TYPE_COLOR and (emissive.r > 0.01 or emissive.g > 0.01 or emissive.b > 0.01):
		mat.emission_enabled = true
		mat.emission = emissive
		mat.emission_energy = 1.0

	var tex_path := ""
	for tex in mat_data.get("textures", []):
		if int(tex.get("slot", -1)) == 1 or tex_path == "":
			var resolved = files.resolve_texture(String(tex.get("source", "")), base_dir)
			if resolved["path"] != "":
				tex_path = resolved["path"]
			elif resolved["error"] != "":
				warnings.append(resolved["error"])
			if int(tex.get("slot", -1)) == 1:
				break
	if tex_path != "":
		var tex = load_texture(tex_path, texture_cache)
		if tex != null:
			mat.albedo_texture = tex
			mat.set_meta("texture_path", tex_path)
		else:
			warnings.append("Could not decode texture: " + tex_path)
	return mat


static func load_texture(path: String, cache: Dictionary) -> Texture:
	if cache.has(path):
		return cache[path]
	var img = null
	var ext := path.get_extension().to_lower()
	if ext == "tga":
		var tga = TgaDecoder.decode_file(path)
		if tga["ok"]:
			img = tga["image"]
		else:
			push_warning("TGA decode failed for " + path + ": " + tga["error"])
	else:
		img = Image.new()
		var err = img.load(path)
		if err != OK:
			img = null
	if img == null:
		cache[path] = null
		return null
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var tex := ImageTexture.new()
	tex.create_from_image(img, Texture.FLAG_MIPMAPS | Texture.FLAG_FILTER)
	cache[path] = tex
	return tex

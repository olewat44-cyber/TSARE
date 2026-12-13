extends SceneTree
# Development probe: parse real Trainz fixtures and print the results.

const IMParser := preload("res://addons/trainz_content_importer/core/im_parser.gd")
const ConfigParser := preload("res://addons/trainz_content_importer/core/config_parser.gd")
const AssetFiles := preload("res://addons/trainz_content_importer/core/asset_files.gd")
const ImMesh := preload("res://addons/trainz_content_importer/core/im_mesh.gd")
const TgaDecoder := preload("res://addons/trainz_content_importer/core/tga_decoder.gd")

func _init():
	var f := File.new()
	f.open("res://tests/fixtures/track/rel1.im", File.READ)
	var head := f.get_buffer(8)
	f.close()
	print("subarray(0,3)=", head.subarray(0, 3).get_string_from_ascii(), " subarray(0,4)=", head.subarray(0, 4).get_string_from_ascii())

	var files = AssetFiles.new()
	files.scan("res://tests/fixtures/track")

	var paths := [
		"res://tests/fixtures/track/rel1.im",
		"res://tests/fixtures/loco_textures/attach_mesh.im"
	]
	for p in paths:
		var parser = IMParser.new()
		var r = parser.parse_file(p)
		print("--- ", p, " ok=", r["ok"], " err=", r["error"])
		if r["ok"]:
			print("  info v", r["info"].get("version", -1), " chunks=", r["chunks"].size(),
				" verts=", r["vertices"], " tris=", r["triangles"],
				" atts=", r["attachments"].size(), " warnings=", r["warnings"])
			var built = ImMesh.build(r, files, p.get_base_dir(), {})
			print("  mesh ok=", built["ok"], " tris=", built["triangles"], " materials=", built["materials"], " err=", built["error"])
			if built["spatial"] != null:
				var bounds := AABB()
				var first := true
				for child in built["spatial"].get_children():
					if child is MeshInstance:
						var aabb = child.mesh.get_aabb()
						if first:
							bounds = aabb
							first = false
						else:
							bounds = bounds.merge(aabb)
				print("  bounds=", bounds)
				built["spatial"].free()

	var cfg = ConfigParser.parse_file("res://tests/fixtures/track/config.txt")
	print("--- config ok=", cfg["ok"])
	var d = cfg["data"]
	print("  kind=", d.get("kind"), " kuid=", d.get("kuid"), " build=", d.get("trainz-build"))
	print("  meshes=", ConfigParser.mesh_entries(d, "res://tests/fixtures/track"))

	var tga = TgaDecoder.decode_file("res://tests/fixtures/loco_textures/mesin_alpha.tga")
	print("--- tga ok=", tga["ok"], " err=", tga["error"], " size=", tga["width"], "x", tga["height"],
		" bpp=", tga["bpp"], " rle=", tga["rle"])
	if tga["ok"]:
		var img: Image = tga["image"]
		print("  pixel(0,0)=", img.get_pixel(0, 0), " center=", img.get_pixel(tga["width"] / 2, tga["height"] / 2))
	quit(0)

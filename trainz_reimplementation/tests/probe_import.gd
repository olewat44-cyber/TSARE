extends SceneTree
# Development probe for the import pipeline against the real sample addons.

const ServiceScript := preload("res://addons/trainz_content_importer/core/tsa_service.gd")

func _init():
	var service = ServiceScript.new()
	service.content_root = "user://content"
	var samples := "/workspace/chats/8c767d02da57eafb30c3c096/samples"
	var dirs := [
		samples + "/OBJEK REL/NTD - Rel 1067 001",
		samples + "/OBJEK REL/IRC-INDO TR1+sub",
		samples + "/CC206/CC 206 13 61 YK (The Nusantara Explorer)"
	]
	for dir in dirs:
		var report = service.inspect(dir)
		print("=== INSPECT ", dir)
		print("  ok=", report["ok"], " name=", report["name"], " kind=", report["kind"], " kuid=", report["kuid"],
			" category=", report["category"], " status=", report["status"])
		print("  meshes=", report["files"]["meshes"].size(), " images=", report["files"]["images"].size(),
			" audio=", report["files"]["audio"].size(), " deps=", report["dependencies"].size(),
			" missing=", report["missing_dependencies"], " issues=", report["issues"].size())
		for m in report["meshes"]:
			print("   mesh ", m["rel"], " ok=", m["ok"], " v=", m["vertices"], " t=", m["triangles"], " err=", m["error"])
		for t in report["textures"]:
			print("   tex ", t["source"], " -> ", t["path"].get_file(), " resolved=", t["resolved"], " ", t["error"])
		var res = service.import_asset(dir, false)
		print("  IMPORT ok=", res["ok"], " err=", res["error"], " target=", res.get("target", ""),
			" meshes=", res.get("mesh_count", 0), " textures=", res.get("texture_count", 0),
			" needs_confirm=", res["needs_confirmation"])
		var again = service.import_asset(dir, false)
		print("  RE-IMPORT ok=", again["ok"], " needs_confirm=", again["needs_confirmation"])
	quit(0)

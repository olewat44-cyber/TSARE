# Trainz .texture.txt metadata parser.
#
# Real sample (OBJEK REL/IRC-INDO TR1+sub/track_low.texture.txt):
#   Primary=track_low.jpg
#   Tile=st
#   hint=dynamic
#
# Keys are case-insensitive. "Alpha" is optional.
class_name TsaTextureTxt
extends Reference

const IMAGE_EXTS := [".png", ".jpg", ".jpeg", ".tga", ".bmp", ".dds", ".webp", ".tif", ".tiff"]


static func parse_file(path: String) -> Dictionary:
	var f := File.new()
	if not f.file_exists(path):
		return {"ok": false, "error": "File not found: " + path, "primary": "", "alpha": "", "keys": {}}
	if f.open(path, File.READ) != OK:
		return {"ok": false, "error": "Cannot open: " + path, "primary": "", "alpha": "", "keys": {}}
	var text := f.get_as_text()
	f.close()
	return parse_text(text)


static func parse_text(text: String) -> Dictionary:
	if text.length() > 0 and text[0] == char(0xFEFF):
		text = text.substr(1)
	var keys := {}
	var primary := ""
	var alpha := ""
	for raw_line in text.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
		var line: String = String(raw_line).strip_edges()
		if line == "" or line.begins_with(";"):
			continue
		var eq := line.find("=")
		if eq < 0:
			continue
		var key := line.substr(0, eq).strip_edges().to_lower()
		var value := line.substr(eq + 1).strip_edges()
		keys[key] = value
		if key == "primary" or key == "diffuse":
			primary = value
		elif key == "alpha":
			alpha = value
	return {"ok": true, "error": "", "primary": primary, "alpha": alpha, "keys": keys}


static func is_image(path: String) -> bool:
	return IMAGE_EXTS.has("." + path.get_extension().to_lower())

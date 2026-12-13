# Minimal TGA (Truevision Targa) decoder for Trainz content.
#
# Trainz assets commonly ship .tga textures. Godot 3.5 runtime cannot be
# assumed to decode them, so this script decodes the common variants itself:
#   type 2  uncompressed true-colour   (24/32 bpp)
#   type 10 RLE true-colour            (24/32 bpp)
#   type 3  uncompressed greyscale     (8 bpp)
#   type 11 RLE greyscale              (8 bpp)
# Colormapped images (types 1/9) are reported as unsupported.
class_name TsaTgaDecoder
extends Reference


static func decode_file(path: String) -> Dictionary:
	var f := File.new()
	if not f.file_exists(path):
		return _fail("File not found: " + path)
	if f.open(path, File.READ) != OK:
		return _fail("Cannot open: " + path)
	var data := f.get_buffer(f.get_len())
	f.close()
	return decode(data)


static func decode(data: PoolByteArray) -> Dictionary:
	if data.size() < 18:
		return _fail("TGA header too small")
	var id_length := data[0]
	var colormap_type := data[1]
	var image_type := data[2]
	var width := data[12] | (data[13] << 8)
	var height := data[14] | (data[15] << 8)
	var bpp := data[16]
	var descriptor := data[17]
	var top_origin := (descriptor & 0x20) != 0
	var right_origin := (descriptor & 0x10) != 0

	if colormap_type != 0:
		return _fail("Colormapped TGA is not supported")
	if image_type != 2 and image_type != 10 and image_type != 3 and image_type != 11:
		return _fail("Unsupported TGA image type " + str(image_type))
	if width <= 0 or height <= 0 or width > 8192 or height > 8192:
		return _fail("Invalid TGA dimensions " + str(width) + "x" + str(height))
	var is_grey := image_type == 3 or image_type == 11
	var rle := image_type == 10 or image_type == 11
	var bytes_pp := 1 if is_grey else bpp / 8
	if (not is_grey and bytes_pp != 3 and bytes_pp != 4) or (is_grey and bpp != 8):
		return _fail("Unsupported TGA bit depth " + str(bpp))

	var pos := 18 + int(id_length)
	var pixel_count := width * height
	# File-order rows, top to bottom as stored.
	var raw := PoolByteArray()
	raw.resize(pixel_count * bytes_pp)

	if not rle:
		if pos + pixel_count * bytes_pp > data.size():
			return _fail("TGA pixel data truncated")
		for i in range(pixel_count * bytes_pp):
			raw[i] = data[pos + i]
	else:
		var out_pos := 0
		while out_pos < raw.size() and pos < data.size():
			var packet := data[pos]
			pos += 1
			var count := (packet & 0x7F) + 1
			if packet & 0x80:
				if pos + bytes_pp > data.size():
					break
				var px := data.subarray(pos, pos + bytes_pp - 1)
				pos += bytes_pp
				for _i in range(count):
					if out_pos + bytes_pp > raw.size():
						break
					for b in range(bytes_pp):
						raw[out_pos + b] = px[b]
					out_pos += bytes_pp
			else:
				var n := count * bytes_pp
				if pos + n > data.size():
					n = data.size() - pos
				for i in range(n):
					if out_pos >= raw.size():
						break
					raw[out_pos] = data[pos + i]
					out_pos += 1
				pos += n
		if out_pos != raw.size():
			return _fail("TGA RLE data incomplete")

	# Expand to RGBA, fixing row order.
	var rgba := PoolByteArray()
	rgba.resize(pixel_count * 4)
	for y in range(height):
		var src_row := height - 1 - y if not top_origin else y
		var row_start := src_row * width * bytes_pp
		for x in range(width):
			var sx := width - 1 - x if right_origin else x
			var s := row_start + sx * bytes_pp
			var d := (y * width + x) * 4
			if is_grey:
				var g := raw[s]
				rgba[d] = g
				rgba[d + 1] = g
				rgba[d + 2] = g
				rgba[d + 3] = 255
			elif bytes_pp == 4:
				rgba[d] = raw[s + 2]
				rgba[d + 1] = raw[s + 1]
				rgba[d + 2] = raw[s]
				rgba[d + 3] = raw[s + 3]
			else:
				rgba[d] = raw[s + 2]
				rgba[d + 1] = raw[s + 1]
				rgba[d + 2] = raw[s]
				rgba[d + 3] = 255

	var img := Image.new()
	img.create_from_data(width, height, false, Image.FORMAT_RGBA8, rgba)
	if img.is_empty() or img.get_width() != width:
		return _fail("Cannot create image from TGA data")
	return {
		"ok": true,
		"error": "",
		"image": img,
		"width": width,
		"height": height,
		"bpp": bpp,
		"rle": rle
	}


static func _fail(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "image": null, "width": 0, "height": 0, "bpp": 0, "rle": false}

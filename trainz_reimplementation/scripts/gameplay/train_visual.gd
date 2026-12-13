# Visual representation of a train consist.
#
# Imported Trainz meshes are used when available (the largest body mesh of the
# imported locomotive). Otherwise simple placeholder shapes are generated so the
# game is playable without addons.
class_name TrainVisual
extends Spatial

var sim
var cars: Array = []
var loco_entry: Dictionary = {}
var coach_entry: Dictionary = {}
var imported_yaw_deg := 90.0
var imported_scale := 1.0
var show_bogies := true
var _mesh_cache := {}


func setup(train_sim, locomotive_entry: Dictionary, coach_asset: Dictionary) -> void:
	sim = train_sim
	loco_entry = locomotive_entry
	coach_entry = coach_asset
	for child in get_children():
		child.queue_free()
	cars = []
	for i in range(sim.vehicles.size()):
		var vehicle = sim.vehicles[i]
		var car := Spatial.new()
		car.name = "Car_" + str(i)
		add_child(car)
		var entry := coach_entry
		if i == 0:
			entry = loco_entry
		var built := false
		if not entry.empty():
			built = _add_imported(car, entry, i == 0)
		if not built:
			_add_placeholder(car, vehicle, i == 0)
		cars.append({"node": car, "vehicle": vehicle})


func _process(_dt: float) -> void:
	if sim == null:
		return
	for i in range(cars.size()):
		var car: Dictionary = cars[i]
		var node: Spatial = car["node"]
		var t = sim.vehicle_transform(i)
		node.global_transform = Transform(t["basis"], t["origin"])


func _add_imported(parent: Spatial, entry: Dictionary, is_loco: bool) -> bool:
	var mesh_file := _pick_mesh(entry, is_loco)
	if mesh_file == "":
		return false
	var asset_dir: String = entry.get("path", "")
	var full_path: String = asset_dir.plus_file(mesh_file)
	if not _mesh_cache.has(full_path):
		var built = TsaService.build_mesh_scene(asset_dir, full_path)
		_mesh_cache[full_path] = built if built["ok"] else null
	var built = _mesh_cache[full_path]
	if built == null or built["spatial"] == null:
		return false
	var instance: Spatial = built["spatial"]
	instance = instance.duplicate()
	parent.add_child(instance)
	instance.rotation_degrees = Vector3(0, imported_yaw_deg, 0)
	instance.scale = Vector3(imported_scale, imported_scale, imported_scale)
	return true


func _pick_mesh(entry: Dictionary, is_loco: bool) -> String:
	var best := ""
	var best_score := -1.0
	var excluded := ["shadow", "undershadow", "int_day", "int_night", "mirror", "masinis",
		"rantai", "light_", "orang", "attach_mesh", "korona", "corona"]
	for mesh in entry.get("meshes", []):
		var source := String(mesh.get("source", "")).to_lower()
		var skip := false
		for word in excluded:
			if source.find(word) >= 0:
				skip = true
				break
		if skip:
			continue
		var tris := float(mesh.get("triangles", 0))
		var score := tris
		if source.find("body") >= 0:
			score += 100000.0
		if score > best_score:
			best_score = score
			best = String(mesh.get("file", ""))
	return best


func _add_placeholder(parent: Spatial, vehicle, is_loco: bool) -> void:
	var length: float = vehicle.length_m
	var height = 3.4 if is_loco else 3.2
	var width := 3.0
	var body := MeshInstance.new()
	var box := CubeMesh.new()
	box.size = Vector3(width, height, length * 0.96)
	body.mesh = box
	var mat := SpatialMaterial.new()
	if is_loco:
		mat.albedo_color = Color(0.95, 0.55, 0.08)
	else:
		mat.albedo_color = Color(0.15, 0.35, 0.6)
	mat.roughness = 0.5
	body.material_override = mat
	body.translation = Vector3(0, height * 0.5 + 0.55, 0)
	parent.add_child(body)

	var cab := MeshInstance.new()
	var cab_box := CubeMesh.new()
	cab_box.size = Vector3(width * 0.95, 0.9, length * 0.22)
	cab.mesh = cab_box
	var cab_mat := SpatialMaterial.new()
	cab_mat.albedo_color = Color(0.12, 0.12, 0.14)
	cab.material_override = cab_mat
	cab.translation = Vector3(0, height + 0.7, 0 if is_loco else length * 0.2)
	parent.add_child(cab)

	var window_mat := SpatialMaterial.new()
	window_mat.albedo_color = Color(0.65, 0.82, 0.9)
	window_mat.metallic = 0.4
	window_mat.roughness = 0.15

	var stripe := MeshInstance.new()
	var stripe_box := CubeMesh.new()
	stripe_box.size = Vector3(width + 0.02, 0.28, length * 0.8)
	stripe.mesh = stripe_box
	stripe.material_override = window_mat
	stripe.translation = Vector3(0, height * 0.72, 0)
	parent.add_child(stripe)

	if show_bogies:
		for side in [-1.0, 1.0]:
			var bogie := MeshInstance.new()
			var bogie_box := CubeMesh.new()
			bogie_box.size = Vector3(2.2, 0.7, 2.8)
			bogie.mesh = bogie_box
			var bmat := SpatialMaterial.new()
			bmat.albedo_color = Color(0.14, 0.14, 0.16)
			bogie.material_override = bmat
			bogie.translation = Vector3(0, 0.6, side * length * 0.32)
			bogie.name = "Bogie"
			parent.add_child(bogie)

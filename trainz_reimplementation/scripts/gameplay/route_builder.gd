# Builds the visible world for a route: terrain, ballast, rails, sleepers,
# platforms, station buildings, signals, trees. Imported Trainz track meshes are
# used when available, otherwise rails are generated as meshes.
#
# Kept deliberately cheap for low-end Android: MultiMesh for sleepers and trees,
# one material per type, and manual distance hiding for small props.
class_name RouteBuilder
extends Spatial

const SleeperSpacing := 0.65
const RailGauge := 1.067        # metre gauge, matches the trainz-build track content
const RailHeight := 0.16
const BallastWidth := 4.4

var route = null
var network = null
var station_stops: Array = []
var signal_nodes: Array = []
var imported_track_mesh = null
var imported_track_length := 30.0
var tree_multimeshes: Array = []
var _lod_nodes: Array = []


func build(path, track_network, stops: Array, imported_track: Dictionary = {}) -> void:
	route = path
	network = track_network
	station_stops = stops
	if not imported_track.empty():
		imported_track_mesh = imported_track.get("spatial", null)
		imported_track_length = float(imported_track.get("mesh_length", 30.0))
	_build_ground()
	_build_track_bed()
	if imported_track_mesh == null:
		_build_rails()
	_build_sleepers()
	_build_platforms()
	_build_signals()
	_build_scenery()
	_build_track_markers()


func _material(color: Color, roughness: float = 0.9) -> SpatialMaterial:
	var mat := SpatialMaterial.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


func _build_ground() -> void:
	var ground := MeshInstance.new()
	ground.name = "Terrain"
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	plane.subdivide_width = 0
	plane.subdivide_depth = 0
	ground.mesh = plane
	var mat := _material(Color(0.28, 0.42, 0.22))
	mat.uv1_scale = Vector3(400, 400, 1)
	ground.material_override = mat
	ground.translation = Vector3(0, 6.5, 0)
	ground.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	add_child(ground)

	# Cheap distant hills so the horizon is not empty.
	var hill_mat := _material(Color(0.22, 0.34, 0.2))
	for i in range(12):
		var hill := MeshInstance.new()
		var sphere := SphereMesh.new()
		sphere.radius = 90.0 + randf() * 120.0
		sphere.height = sphere.radius * 1.6
		hill.mesh = sphere
		hill.material_override = hill_mat
		var angle := TAU * float(i) / 12.0 + randf() * 0.3
		hill.translation = Vector3(cos(angle) * (900.0 + randf() * 300.0), 0.0, sin(angle) * (900.0 + randf() * 300.0))
		hill.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		add_child(hill)


func _build_track_bed() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 3.0
	var d := 0.0
	var prev: Dictionary = {}
	var total = route.total_length()
	while d <= total:
		var sample: Dictionary = route.sample_at(d)
		var pos: Vector3 = sample["position"]
		var right: Vector3 = sample["right"]
		var up: Vector3 = pos + Vector3.UP * 0.05
		var left_edge: Vector3 = up - right * (BallastWidth * 0.5)
		var right_edge: Vector3 = up + right * (BallastWidth * 0.5)
		if not prev.empty():
			var pl: Vector3 = prev["left"]
			var pr: Vector3 = prev["right"]
			_tri(st, pl, left_edge, pr)
			_tri(st, pr, left_edge, right_edge)
		prev = {"left": left_edge, "right": right_edge}
		d += step
	# End walls so the ballast does not look hollow.
	var mi := MeshInstance.new()
	mi.name = "Ballast"
	mi.mesh = st.commit()
	mi.material_override = _material(Color(0.32, 0.3, 0.27))
	add_child(mi)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (b - a).cross(c - a).normalized()
	st.add_normal(normal)
	st.add_vertex(a)
	st.add_normal(normal)
	st.add_vertex(b)
	st.add_normal(normal)
	st.add_vertex(c)


func _build_rails() -> void:
	for side in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var d := 0.0
		var total = route.total_length()
		var prev := {}
		while d <= total:
			var sample: Dictionary = route.sample_at(d)
			var pos: Vector3 = sample["position"]
			var right: Vector3 = sample["right"]
			var centre: Vector3 = pos + right * (RailGauge * 0.5 * side) + Vector3.UP * RailHeight
			var a: Vector3 = centre - right * 0.035
			var b: Vector3 = centre + right * 0.035
			var top_a: Vector3 = a + Vector3.UP * 0.16
			var top_b: Vector3 = b + Vector3.UP * 0.16
			if not prev.empty():
				_tri(st, prev["a"], a, prev["b"])
				_tri(st, prev["b"], a, b)
				_tri(st, prev["top_a"], top_a, prev["top_b"])
				_tri(st, prev["top_b"], top_a, top_b)
			prev = {"a": a, "b": b, "top_a": top_a, "top_b": top_b}
			d += 2.0
		var mi := MeshInstance.new()
		mi.name = "Rail"
		mi.mesh = st.commit()
		mi.material_override = _material(Color(0.45, 0.45, 0.48), 0.35)
		add_child(mi)


func _build_sleepers() -> void:
	var total = route.total_length()
	var count := int(total / SleeperSpacing)
	if count <= 0:
		return
	var box := CubeMesh.new()
	box.size = Vector3(RailGauge + 0.65, 0.12, 0.22)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = count
	var d := 0.0
	for i in range(count):
		var sample: Dictionary = route.sample_at(d)
		var basis := Basis(sample["right"], Vector3.UP, -sample["forward"]).orthonormalized()
		mm.set_instance_transform(i, Transform(basis, sample["position"] + Vector3.UP * 0.06))
		d += SleeperSpacing
	var mmi := MultiMeshInstance.new()
	mmi.name = "Sleepers"
	mmi.multimesh = mm
	mmi.material_override = _material(Color(0.24, 0.2, 0.16))
	add_child(mmi)


func _build_platforms() -> void:
	for stop in station_stops:
		var station = stop["station"]
		var distance: float = stop["distance"] + station.platform_length * 0.5
		if distance > route.total_length():
			continue
		var sample: Dictionary = route.sample_at(distance)
		var basis := Basis(sample["right"], Vector3.UP, -sample["forward"]).orthonormalized()
		var platform := MeshInstance.new()
		var box := CubeMesh.new()
		box.size = Vector3(station.platform_length, 0.9, 5.0)
		platform.mesh = box
		platform.material_override = _material(Color(0.62, 0.6, 0.56))
		platform.transform = Transform(basis, sample["position"] + sample["right"] * 3.6 + Vector3.UP * 0.45)
		platform.name = "Platform"
		add_child(platform)

		# Simple station building next to the platform.
		var building := MeshInstance.new()
		var bbox := CubeMesh.new()
		bbox.size = Vector3(14, 5.5, 8)
		building.mesh = bbox
		building.material_override = _material(Color(0.72, 0.68, 0.6))
		building.transform = Transform(basis, sample["position"] + sample["right"] * 9.5 + Vector3.UP * 2.75)
		add_child(building)

		var roof := MeshInstance.new()
		var rbox := CubeMesh.new()
		rbox.size = Vector3(15.5, 0.4, 9.5)
		roof.mesh = rbox
		roof.material_override = _material(Color(0.45, 0.2, 0.18))
		roof.transform = Transform(basis, sample["position"] + sample["right"] * 9.5 + Vector3.UP * 5.7)
		add_child(roof)

		var label := Label3D.new()
		label.text = station.name
		label.pixel_size = 0.02
		label.billboard = SpatialMaterial.BILLBOARD_ENABLED
		label.transform = Transform(basis, sample["position"] + sample["right"] * 5.5 + Vector3.UP * 4.2)
		add_child(label)


func _build_signals() -> void:
	var path_signals: Array = network.signals_for_path(route)
	for sig in path_signals:
		var sample: Dictionary = route.sample_at(sig.distance)
		var post := MeshInstance.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.09
		cyl.bottom_radius = 0.12
		cyl.height = 5.0
		post.mesh = cyl
		var basis := Basis(sample["right"], Vector3.UP, -sample["forward"]).orthonormalized()
		post.transform = Transform(basis, sample["position"] + sample["right"] * -2.6 + Vector3.UP * 2.5)
		post.material_override = _material(Color(0.2, 0.2, 0.22))
		add_child(post)
		var lamp := MeshInstance.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.22
		sphere.height = 0.44
		lamp.mesh = sphere
		var mat := SpatialMaterial.new()
		mat.albedo_color = sig.aspect_color()
		mat.emission_enabled = true
		mat.emission = sig.aspect_color()
		mat.emission_energy = 2.0
		lamp.material_override = mat
		lamp.transform = Transform(basis, sample["position"] + sample["right"] * -2.6 + Vector3.UP * 4.9)
		add_child(lamp)
		signal_nodes.append({"signal": sig, "lamp": lamp, "lamp_material": mat})


func _build_scenery() -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.3
	trunk.height = 3.0
	var leaves := SphereMesh.new()
	leaves.radius = 2.2
	leaves.height = 4.4
	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.mesh = trunk
	var leaf_mm := MultiMesh.new()
	leaf_mm.transform_format = MultiMesh.TRANSFORM_3D
	leaf_mm.mesh = leaves

	var placements: Array = []
	var total = route.total_length()
	var attempts := 0
	while placements.size() < 260 and attempts < 2000:
		attempts += 1
		var d = randf() * total
		var side = 1.0 if randf() > 0.5 else -1.0
		var offset = 14.0 + randf() * 70.0 * side
		var sample: Dictionary = route.sample_at(d)
		var pos: Vector3 = sample["position"] + sample["right"] * offset
		# Keep clear of stations.
		var clear := true
		for stop in station_stops:
			if abs(float(stop["distance"]) - d) < 170.0:
				clear = false
				break
		if clear:
			placements.append({"pos": pos, "scale": 0.7 + randf() * 0.9})

	trunk_mm.instance_count = placements.size()
	leaf_mm.instance_count = placements.size()
	for i in range(placements.size()):
		var p: Vector3 = placements[i]["pos"]
		var s: float = placements[i]["scale"]
		var rot := Basis(Vector3.UP, randf() * TAU).scaled(Vector3(s, s, s))
		trunk_mm.set_instance_transform(i, Transform(rot, p + Vector3.UP * 1.5 * s))
		leaf_mm.set_instance_transform(i, Transform(rot, p + Vector3.UP * 4.0 * s))
	var t1 := MultiMeshInstance.new()
	t1.name = "TreeTrunks"
	t1.multimesh = trunk_mm
	t1.material_override = _material(Color(0.3, 0.2, 0.12))
	add_child(t1)
	var t2 := MultiMeshInstance.new()
	t2.name = "TreeLeaves"
	t2.multimesh = leaf_mm
	t2.material_override = _material(Color(0.15, 0.35, 0.15))
	add_child(t2)
	tree_multimeshes = [t1, t2]


func _build_track_markers() -> void:
	# Kilometre posts: cheap and give the driver a sense of distance.
	var d := 200.0
	var total = route.total_length()
	while d < total:
		var sample: Dictionary = route.sample_at(d)
		var post := MeshInstance.new()
		var box := CubeMesh.new()
		box.size = Vector3(0.16, 1.4, 0.16)
		post.mesh = box
		post.material_override = _material(Color(0.85, 0.85, 0.85))
		post.translation = sample["position"] + sample["right"] * 3.2 + Vector3.UP * 0.7
		add_child(post)
		_lod_nodes.append(post)
		d += 500.0


func _process(_dt: float) -> void:
	if Engine.get_frames_drawn() % 20 != 0:
		return
	var cam := get_viewport().get_camera()
	if cam == null:
		return
	var cam_pos := cam.global_transform.origin
	for node in _lod_nodes:
		if is_instance_valid(node):
			node.visible = cam_pos.distance_to(node.global_transform.origin) < 450.0

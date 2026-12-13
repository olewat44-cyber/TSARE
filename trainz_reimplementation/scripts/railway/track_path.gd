# A route path: an ordered polyline of rail-centre points with helpers to
# sample position, direction, grade and curvature by distance.
class_name TrackPath
extends Reference

var points := PoolVector3Array()
var cumulative := PoolRealArray()
var curve_degrees := PoolRealArray()
var total := 0.0
var name := "route"


func build(new_points: PoolVector3Array) -> void:
	points = new_points
	cumulative = PoolRealArray()
	curve_degrees = PoolRealArray()
	total = 0.0
	if points.size() < 2:
		return
	cumulative.resize(points.size())
	cumulative[0] = 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
		cumulative[i] = total
	curve_degrees.resize(points.size())
	curve_degrees[0] = 0.0
	for i in range(1, points.size() - 1):
		var a := (points[i] - points[i - 1]).normalized()
		var b := (points[i + 1] - points[i]).normalized()
		var angle := rad2deg(a.angle_to(b))
		curve_degrees[i] = angle
	curve_degrees[points.size() - 1] = 0.0


func append_path(other) -> void:
	if other == null or other.points.size() == 0:
		return
	var merged := PoolVector3Array()
	for p in points:
		merged.append(p)
	for p in other.points:
		merged.append(p)
	build(merged)


func total_length() -> float:
	return total


func segment_index_at(distance: float) -> int:
	if cumulative.size() < 2:
		return 0
	distance = clamp(distance, 0.0, total)
	var lo := 0
	var hi := cumulative.size() - 1
	while lo < hi - 1:
		var mid := (lo + hi) / 2
		if cumulative[mid] <= distance:
			lo = mid
		else:
			hi = mid
	return lo


func sample_at(distance: float) -> Dictionary:
	if points.size() < 2:
		return {
			"position": Vector3.ZERO,
			"forward": Vector3(0, 0, -1),
			"right": Vector3(1, 0, 0),
			"grade": 0.0,
			"curve_deg": 0.0,
			"distance": 0.0
		}
	distance = clamp(distance, 0.0, total)
	var i := segment_index_at(distance)
	var a := points[i]
	var b := points[i + 1]
	var seg_len := max(0.001, cumulative[i + 1] - cumulative[i])
	var t := clamp((distance - cumulative[i]) / seg_len, 0.0, 1.0)
	var pos := a.linear_interpolate(b, t)
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	if flat.length() < 0.0001:
		flat = Vector3(0, 0, -1)
	var horizontal := flat.length()
	var grade := (b.y - a.y) / horizontal if horizontal > 0.0001 else 0.0
	var forward := (b - a).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	if right.length() < 0.01:
		right = Vector3(1, 0, 0)
	return {
		"position": pos,
		"forward": forward,
		"right": right,
		"grade": grade,
		"curve_deg": curve_degrees[i],
		"distance": distance,
		"segment_index": i
	}


func transform_at(distance: float) -> Dictionary:
	var s := sample_at(distance)
	var forward: Vector3 = s["forward"]
	var right: Vector3 = s["right"]
	var up := right.cross(forward).normalized()
	if up.y < 0.0:
		up = -up
	# Godot models face -Z, so the basis Z axis is backwards along the route.
	var basis := Basis(right, up, -forward).orthonormalized()
	return {"origin": s["position"], "basis": basis, "sample": s}


func point_at(distance: float) -> Vector3:
	return sample_at(distance)["position"]


func height_at(distance: float) -> float:
	return sample_at(distance)["position"].y


func nearest_distance(position: Vector3) -> float:
	var best := 0.0
	var best_dist := 1e20
	for i in range(points.size()):
		var d := points[i].distance_squared_to(position)
		if d < best_dist:
			best_dist = d
			best = cumulative[i]
	return best


func sub_path(from_distance: float, to_distance: float) -> PoolVector3Array:
	var out := PoolVector3Array()
	var step := 2.0
	var d := from_distance
	while d < to_distance:
		out.append(sample_at(d)["position"])
		d += step
	out.append(sample_at(to_distance)["position"])
	return out

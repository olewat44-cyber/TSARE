# Railway infrastructure: track segments connect at nodes, junctions switch
# between alternative segments, signals protect blocks and stations are stops
# on the route.
#
# The demo layout is generated in code, which keeps the game free of external
# level files and makes the graph easy to extend.
class_name TrackNetwork
extends Reference

const TrackPathScript := preload("res://scripts/railway/track_path.gd")
const SignalScript := preload("res://scripts/railway/track_signal.gd")
const StationScript := preload("res://scripts/railway/station.gd")

var name := "Nusantara Line"
var segments := {}          # id -> {id, from, to, points, length, max_speed_mps}
var nodes := {}             # node id -> Vector3
var junctions := {}         # node id -> {name, state, options: [segment ids]}
var stations: Array = []
var signals: Array = []
var route_id := "main"
var _route_cache := {}


# --------------------------------------------------------------- geometry

class LineBuilder:
	var points := PoolVector3Array()
	var position := Vector3(0, 0, 0)
	var heading := 0.0  # radians, 0 = +X

	func _init(start: Vector3, start_heading: float = 0.0):
		position = start
		heading = start_heading
		points.append(position)

	func straight(length: float, slope: float = 0.0, step: float = 10.0):
		var travelled := 0.0
		while travelled < length:
			var d: float = min(step, length - travelled)
			var dir := Vector3(cos(heading), 0, sin(heading))
			position += dir * d
			position.y += slope * d
			points.append(position)
			travelled += d

	func curve(radius: float, angle_deg: float, direction: int = 1, step_deg: float = 5.0):
		var remaining: float = abs(angle_deg)
		var sign_dir := 1.0 if direction >= 0 else -1.0
		while remaining > 0.001:
			var d_angle: float = min(step_deg, remaining)
			var arc: float = deg2rad(d_angle) * radius
			var turn: float = sign_dir * deg2rad(d_angle)
			# Move along the current heading, then turn.
			heading += turn * 0.5
			var dir := Vector3(cos(heading), 0, sin(heading))
			position += dir * arc
			points.append(position)
			heading += turn * 0.5
			remaining -= d_angle

	func gradient(grade: float, length: float, step: float = 10.0):
		straight(length, grade, step)


static func make_segment(id: String, from_node: String, to_node: String, builder: LineBuilder) -> Dictionary:
	return {
		"id": id,
		"from": from_node,
		"to": to_node,
		"points": builder.points,
		"length": _polyline_length(builder.points),
		"max_speed_mps": 27.0
	}


static func _polyline_length(points: PoolVector3Array) -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
	return total


func build_demo_layout() -> void:
	segments = {}
	nodes = {}
	junctions = {}
	stations = []
	signals = []
	_route_cache = {}

	nodes["ALPHA"] = Vector3(0, 8, 0)
	var b1 := LineBuilder.new(nodes["ALPHA"], 0.0)
	b1.straight(300)
	b1.curve(700, 12, -1)
	b1.straight(160, 0.004)
	b1.straight(120)
	var j1_pos := b1.position
	nodes["J1"] = j1_pos
	segments["S1"] = make_segment("S1", "ALPHA", "J1", b1)

	var b2 := LineBuilder.new(j1_pos, 0.0)
	b2.straight(480, 0.002)
	var j2_pos := b2.position
	nodes["J2"] = j2_pos
	segments["S2"] = make_segment("S2", "J1", "J2", b2)
	segments["S2"]["max_speed_mps"] = 30.0

	# Passing loop: a parallel path with a lateral bulge, same end points.
	var loop := _offset_path(b2.points, 24.0)
	segments["S3"] = {
		"id": "S3",
		"from": "J1",
		"to": "J2",
		"points": loop,
		"length": _polyline_length(loop),
		"max_speed_mps": 16.0
	}

	var b4 := LineBuilder.new(j2_pos, 0.0)
	b4.straight(220)
	b4.curve(900, 10, 1)
	b4.straight(140)
	var bravo_pos := b4.position
	nodes["BRAVO"] = bravo_pos
	segments["S4"] = make_segment("S4", "J2", "BRAVO", b4)

	var b5 := LineBuilder.new(bravo_pos, b4.heading)
	b5.straight(260, -0.004)
	b5.curve(800, 18, -1)
	b5.straight(200)
	var charlie_pos := b5.position
	nodes["CHARLIE"] = charlie_pos
	segments["S5"] = make_segment("S5", "BRAVO", "CHARLIE", b5)

	var b6 := LineBuilder.new(charlie_pos, b5.heading)
	b6.straight(300)
	b6.curve(600, 20, 1)
	b6.straight(100)
	var delta_pos := b6.position
	nodes["DELTA"] = delta_pos
	segments["S6"] = make_segment("S6", "CHARLIE", "DELTA", b6)

	junctions["J1"] = {"name": "Junction 1", "state": 0, "options": ["S2", "S3"], "node": "J1"}
	junctions["J2"] = {"name": "Junction 2", "state": 0, "options": ["S2", "S3"], "node": "J2"}

	var alpha := StationScript.new()
	alpha.name = "Alpha Central"
	alpha.distance = 90.0
	alpha.platform_length = 140.0
	stations.append(alpha)

	var bravo := StationScript.new()
	bravo.name = "Bravo Halt"
	bravo.platform_length = 120.0
	stations.append(bravo)

	var charlie := StationScript.new()
	charlie.name = "Charlie Junction"
	charlie.platform_length = 160.0
	stations.append(charlie)

	var delta := StationScript.new()
	delta.name = "Delta Terminus"
	delta.platform_length = 140.0
	stations.append(delta)

	_resolve_station_distances()


func _offset_path(base: PoolVector3Array, offset: float) -> PoolVector3Array:
	var out := PoolVector3Array()
	if base.size() < 2:
		return out
	var total := _polyline_length(base)
	var travelled := 0.0
	for i in range(base.size()):
		if i > 0:
			travelled += base[i].distance_to(base[i - 1])
		var t := travelled / max(1.0, total)
		var bulge: float = offset * sin(PI * t)
		var forward := Vector3(1, 0, 0)
		if i < base.size() - 1:
			forward = (base[i + 1] - base[i]).normalized()
		else:
			forward = (base[i] - base[i - 1]).normalized()
		var right := forward.cross(Vector3.UP).normalized()
		out.append(base[i] + right * bulge)
	return out


func _resolve_station_distances() -> void:
	# Station anchors are the node positions they belong to.
	var anchors := {
		"Alpha Central": nodes["ALPHA"] if nodes.has("ALPHA") else Vector3.ZERO,
		"Bravo Halt": nodes["BRAVO"],
		"Charlie Junction": nodes["CHARLIE"],
		"Delta Terminus": nodes["DELTA"]
	}
	for station in stations:
		if anchors.has(station.name):
			station.distance = station.distance if station.name == "Alpha Central" else _route_distance_of(station.name, station.platform_length)
	_build_signals()


func _route_distance_of(station_name: String, platform_length: float) -> float:
	# Walk the default route and place the stop at the platform centre.
	var route := build_route("main_to_charlie")
	var node_name := ""
	match station_name:
		"Bravo Halt":
			node_name = "BRAVO"
		"Charlie Junction":
			node_name = "CHARLIE"
		"Delta Terminus":
			node_name = "DELTA"
	if node_name == "" or not nodes.has(node_name):
		return 0.0
	var d: float = route.nearest_distance(nodes[node_name])
	return max(0.0, d - platform_length * 0.5)


func _build_signals() -> void:
	signals = []
	var route := build_route("main_to_charlie")
	if route.total_length() < 10.0:
		return
	var entry := SignalScript.new()
	entry.name = "J2 Home"
	entry.distance = route.nearest_distance(nodes["J2"]) - 20.0
	signals.append(entry)
	var bravo := SignalScript.new()
	bravo.name = "Bravo Home"
	bravo.distance = route.nearest_distance(nodes["BRAVO"]) - 25.0
	signals.append(bravo)
	var charlie := SignalScript.new()
	charlie.name = "Charlie Home"
	charlie.distance = route.nearest_distance(nodes["CHARLIE"]) - 25.0
	signals.append(charlie)
	for i in range(signals.size()):
		var sig = signals[i]
		sig.block_start = sig.distance
		sig.block_end = sig.distance + 400.0
		if i + 1 < signals.size():
			sig.block_end = signals[i + 1].distance
			sig.next_signal = signals[i + 1]
		sig.passed = false


# ----------------------------------------------------------------- routing

func build_route(route_id_wanted: String = "main_to_charlie") -> Reference:
	if _route_cache.has(route_id_wanted):
		return _route_cache[route_id_wanted]
	var ids: Array = []
	match route_id_wanted:
		"main_to_charlie":
			ids = ["S1", "S2", "S4", "S5"]
		"loop_to_charlie":
			ids = ["S1", "S3", "S4", "S5"]
		"full_line":
			ids = ["S1", "S2", "S4", "S5", "S6"]
		"loop_full_line":
			ids = ["S1", "S3", "S4", "S5", "S6"]
		_:
			ids = ["S1", "S2", "S4", "S5"]
	var path := concatenate(ids)
	path.name = route_id_wanted
	_route_cache[route_id_wanted] = path
	return path


func concatenate(segment_ids: Array) -> Reference:
	var merged := PoolVector3Array()
	for id in segment_ids:
		if not segments.has(id):
			continue
		var pts: PoolVector3Array = segments[id]["points"]
		for i in range(pts.size()):
			if i == 0 and merged.size() > 0:
				continue
			merged.append(pts[i])
	var path = TrackPathScript.new()
	path.build(merged)
	return path


func route_variants() -> Array:
	return [
		{"id": "main_to_charlie", "name": "Alpha - Charlie (main line)", "description": "Main line through Junction 1 and Bravo Halt."},
		{"id": "loop_to_charlie", "name": "Alpha - Charlie (passing loop)", "description": "Same run, routed through the passing loop at Junction 1."},
		{"id": "full_line", "name": "Alpha - Delta (full line)", "description": "The whole line to Delta Terminus."},
		{"id": "loop_full_line", "name": "Alpha - Delta (passing loop)", "description": "Full line with the loop route."}
	]


func station_distances(path) -> Array:
	var out: Array = []
	for station in stations:
		var anchor_name := ""
		match station.name:
			"Alpha Central":
				anchor_name = "ALPHA"
			"Bravo Halt":
				anchor_name = "BRAVO"
			"Charlie Junction":
				anchor_name = "CHARLIE"
			"Delta Terminus":
				anchor_name = "DELTA"
		var distance := 0.0
		if station.name == "Alpha Central":
			distance = 90.0
		elif nodes.has(anchor_name):
			distance = max(0.0, path.nearest_distance(nodes[anchor_name]) - station.platform_length * 0.5)
		if distance < path.total_length() - 5.0:
			out.append({"station": station, "distance": distance})
	return out


func signals_for_path(path) -> Array:
	var out: Array = []
	for i in range(signals.size()):
		var sig = signals[i]
		# Re-anchor signals on the requested path by their known nodes.
		var anchor := Vector3.ZERO
		match sig.name:
			"J2 Home":
				anchor = nodes["J2"]
			"Bravo Home":
				anchor = nodes["BRAVO"]
			"Charlie Home":
				anchor = nodes["CHARLIE"]
		var distance: float = max(0.0, path.nearest_distance(anchor) - 25.0)
		var copy = SignalScript.new()
		copy.name = sig.name
		copy.distance = distance
		copy.block_start = distance
		if i + 1 < signals.size():
			var next_anchor := Vector3.ZERO
			match signals[i + 1].name:
				"J2 Home":
					next_anchor = nodes["J2"]
				"Bravo Home":
					next_anchor = nodes["BRAVO"]
				"Charlie Home":
					next_anchor = nodes["CHARLIE"]
			copy.block_end = max(distance + 50.0, path.nearest_distance(next_anchor) - 25.0)
		else:
			copy.block_end = path.total_length()
		out.append(copy)
	# Link the chain so "next signal red" gives a caution aspect.
	for i in range(out.size() - 1):
		out[i].next_signal = out[i + 1]
	return out


# Dijkstra over the segment graph, used by AI routing and route checks.
func route_between(from_node: String, to_node: String, blocked_segments: Array = []) -> Array:
	var dist := {}
	var prev := {}
	var visited := {}
	for node in nodes.keys():
		dist[node] = 1e20
	dist[from_node] = 0.0
	var queue: Array = [from_node]
	while queue.size() > 0:
		var best_i := 0
		for i in range(queue.size()):
			if dist[queue[i]] < dist[queue[best_i]]:
				best_i = i
		var node: String = queue[best_i]
		queue.remove(best_i)
		if visited.has(node):
			continue
		visited[node] = true
		for seg_id in segments.keys():
			var seg: Dictionary = segments[seg_id]
			if blocked_segments.has(seg_id):
				continue
			var next := ""
			if seg["from"] == node and not visited.has(seg["to"]):
				next = seg["to"]
			elif seg["to"] == node and not visited.has(seg["from"]):
				next = seg["from"]
			if next == "":
				continue
			var cost: float = dist[node] + float(seg["length"])
			if cost < dist[next]:
				dist[next] = cost
				prev[next] = {"node": node, "segment": seg_id}
				queue.append(next)
	if not prev.has(to_node) and from_node != to_node:
		return []
	var ids: Array = []
	var cursor := to_node
	while prev.has(cursor):
		ids.push_front(prev[cursor]["segment"])
		cursor = prev[cursor]["node"]
	return ids


func junction_state(node_id: String) -> int:
	if junctions.has(node_id):
		return int(junctions[node_id]["state"])
	return 0


func set_junction(node_id: String, state: int) -> bool:
	if not junctions.has(node_id):
		return false
	var options: Array = junctions[node_id]["options"]
	junctions[node_id]["state"] = wrapi(state, 0, options.size())
	_route_cache = {}
	return true


func toggle_junction(node_id: String) -> int:
	if not junctions.has(node_id):
		return 0
	set_junction(node_id, int(junctions[node_id]["state"]) + 1)
	return int(junctions[node_id]["state"])


func active_segment_order() -> Array:
	var loop := int(junctions["J1"]["state"]) if junctions.has("J1") else 0
	if loop == 1:
		return ["S1", "S3", "S4", "S5", "S6"]
	return ["S1", "S2", "S4", "S5", "S6"]

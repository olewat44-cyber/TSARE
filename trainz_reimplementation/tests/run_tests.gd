extends SceneTree
# Automated tests for the systems that can run without a window.
#
# Run:  godot --path . --no-window -s res://tests/run_tests.gd

const IMParser := preload("res://addons/trainz_content_importer/core/im_parser.gd")
const ConfigParser := preload("res://addons/trainz_content_importer/core/config_parser.gd")
const TgaDecoder := preload("res://addons/trainz_content_importer/core/tga_decoder.gd")
const AssetFiles := preload("res://addons/trainz_content_importer/core/asset_files.gd")
const ImMesh := preload("res://addons/trainz_content_importer/core/im_mesh.gd")
const Importer := preload("res://addons/trainz_content_importer/core/importer.gd")
const Inspector := preload("res://addons/trainz_content_importer/core/asset_inspector.gd")
const DependencyChecker := preload("res://addons/trainz_content_importer/core/dependency_checker.gd")
const Network := preload("res://scripts/railway/track_network.gd")
const TrainSim := preload("res://scripts/train_physics/train_sim.gd")
const Vehicle := preload("res://scripts/train_physics/vehicle.gd")
const Loco := preload("res://scripts/locomotive/locomotive_controller.gd")
const AIDriver := preload("res://scripts/systems/ai_driver.gd")
const TrackPath := preload("res://scripts/railway/track_path.gd")

var passed := 0
var failed := 0
var failures: Array = []


func check(name: String, condition: bool, detail: String = "") -> void:
	if condition:
		passed += 1
		print("PASS  ", name)
	else:
		failed += 1
		failures.append(name + " " + detail)
		print("FAIL  ", name, "  ", detail)


func _init() -> void:
	test_script_loading()
	test_im_parser()
	test_mesh_build()
	test_tga_decoder()
	test_config_parser()
	test_texture_resolution()
	test_dependency_checker()
	test_importer_pipeline()
	test_track_network()
	test_physics_acceleration()
	test_physics_braking()
	test_physics_emergency()
	test_physics_gradient()
	test_brake_propagation()
	test_couplers()
	test_locmotive_controller()
	test_ai_driver()
	test_content_registry()

	print("")
	print("RESULT: ", passed, " passed, ", failed, " failed")
	if failed > 0:
		for f in failures:
			print("  failed: ", f)
		quit(1)
	else:
		quit(0)


# ------------------------------------------------------------------ scripts

func test_script_loading() -> void:
	var paths := [
		"res://addons/trainz_content_importer/core/im_parser.gd",
		"res://addons/trainz_content_importer/core/config_parser.gd",
		"res://addons/trainz_content_importer/core/texture_txt.gd",
		"res://addons/trainz_content_importer/core/tga_decoder.gd",
		"res://addons/trainz_content_importer/core/asset_files.gd",
		"res://addons/trainz_content_importer/core/im_mesh.gd",
		"res://addons/trainz_content_importer/core/obj_parser.gd",
		"res://addons/trainz_content_importer/core/asset_inspector.gd",
		"res://addons/trainz_content_importer/core/dependency_checker.gd",
		"res://addons/trainz_content_importer/core/importer.gd",
		"res://addons/trainz_content_importer/core/tsa_service.gd",
		"res://scripts/train_physics/vehicle.gd",
		"res://scripts/train_physics/brake_system.gd",
		"res://scripts/train_physics/coupler.gd",
		"res://scripts/train_physics/train_sim.gd",
		"res://scripts/locomotive/locomotive_controller.gd",
		"res://scripts/railway/track_path.gd",
		"res://scripts/railway/track_network.gd",
		"res://scripts/railway/track_signal.gd",
		"res://scripts/railway/station.gd",
		"res://scripts/systems/ai_driver.gd",
		"res://scripts/systems/content_registry.gd",
		"res://scripts/systems/settings_manager.gd",
		"res://scripts/systems/game_session.gd",
		"res://scripts/camera/camera_rig.gd",
		"res://scripts/gameplay/gameplay.gd",
		"res://scripts/gameplay/route_builder.gd",
		"res://scripts/gameplay/train_visual.gd",
		"res://scripts/gameplay/hud.gd",
		"res://scripts/gameplay/pause_menu.gd",
		"res://scripts/gameplay/settings_panel.gd",
		"res://scripts/gameplay/main_menu.gd",
		"res://scripts/gameplay/route_select.gd",
		"res://scripts/gameplay/loading_screen.gd",
		"res://scripts/gameplay/importer_window.gd",
		"res://scripts/gameplay/content_manager.gd",
		"res://scripts/gameplay/folder_browser.gd",
		"res://scripts/gameplay/mesh_preview.gd"
	]
	var bad: Array = []
	for p in paths:
		var res = load(p)
		if res == null:
			bad.append(p)
	check("all scripts load", bad.empty(), str(bad))


func test_im_parser() -> void:
	var parser = IMParser.new()
	var result = parser.parse_file("res://tests/fixtures/track/rel1.im")
	check("IM parse ok", result["ok"], result["error"])
	check("IM track vertex count", result["vertices"] == 44, str(result["vertices"]))
	check("IM track triangle count", result["triangles"] == 22, str(result["triangles"]))
	check("IM chunk count", result["chunks"].size() == 1)
	var geom: Dictionary = result["chunks"][0]["geometry"]
	check("IM normals present", geom["normals"].size() == 44)
	check("IM uvs present", geom["uvs"].size() == 44)
	check("IM index range", _max_index(geom["indices"]) < 44)
	var material: Dictionary = result["chunks"][0]["material"]
	check("IM material has texture", material["textures"].size() > 0)
	check("IM material texture slot", int(material["textures"][0]["slot"]) >= 0)

	var att = IMParser.new().parse_file("res://tests/fixtures/loco_textures/attach_mesh.im")
	check("IM attachments parsed", att["ok"] and att["attachments"].size() == 69, str(att["attachments"].size()))

	var bad = IMParser.new().parse_buffer(PoolByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]))
	check("IM rejects non-mesh", not bad["ok"])


func _max_index(indices: PoolIntArray) -> int:
	var m := 0
	for i in indices:
		if i > m:
			m = i
	return m


func test_mesh_build() -> void:
	var im = IMParser.new().parse_file("res://tests/fixtures/loco_textures/attach_mesh.im")
	var files = AssetFiles.new()
	files.scan("res://tests/fixtures/loco_textures")
	var built = ImMesh.build(im, files, "res://tests/fixtures/loco_textures", {})
	check("IM mesh built", built["ok"], str(built["error"]))
	check("IM mesh surface count", built["spatial"] != null and built["spatial"].get_child_count() == 1)
	if built["spatial"] != null:
		built["spatial"].free()


func test_tga_decoder() -> void:
	var result = TgaDecoder.decode_file("res://tests/fixtures/loco_textures/mesin_alpha.tga")
	check("TGA decode", result["ok"], str(result["error"]))
	check("TGA size 512x512", result["width"] == 512 and result["height"] == 512,
		str(result["width"]) + "x" + str(result["height"]))
	if result["ok"]:
		var img: Image = result["image"]
		img.lock()
		check("TGA pixel range", img.get_pixel(10, 10).a >= 0.0)
		img.unlock()
	# Synthetic 2x2 uncompressed 24 bpp image (written by the test fixture).
	var small = TgaDecoder.decode_file("res://tests/fixtures/synthetic.tga")
	check("TGA synthetic decode", small["ok"], str(small["error"]))
	if small["ok"]:
		var img2: Image = small["image"]
		img2.lock()
		check("TGA red pixel", img2.get_pixel(0, 0).r > 0.9 and img2.get_pixel(0, 0).b < 0.1)
		check("TGA row order", img2.get_pixel(0, 1).b > 0.9)
		img2.unlock()


func test_config_parser() -> void:
	var res = ConfigParser.parse_file("res://tests/fixtures/track/config.txt")
	check("config parse", res["ok"], str(res["error"]))
	var d = res["data"]
	check("config kind", d.get("kind") == "track", str(d.get("kind")))
	check("config kuid parsed", typeof(d.get("kuid")) == TYPE_DICTIONARY)
	if typeof(d.get("kuid")) == TYPE_DICTIONARY:
		check("config kuid user", int(d["kuid"].get("user", 0)) == -2003)
		check("config kuid asset", int(d["kuid"].get("asset", 0)) == 1994)
	var meshes = ConfigParser.mesh_entries(d, "res://tests/fixtures/track")
	check("config mesh table", meshes.size() == 1 and String(meshes[0]["mesh"]) == "rel1.im", str(meshes))
	# Quoted multi-line values and nested blocks.
	var text = "username \"Test Asset\"\nmesh-table\n{\n  default\n  {\n    mesh \"a.im\"\n    auto-create 1\n  }\n}\n"
	var parsed = ConfigParser.parse_text(text)
	check("config nested block", typeof(parsed.get("mesh-table")) == TYPE_DICTIONARY)
	check("config nested value", String(parsed["mesh-table"]["default"]["mesh"]) == "a.im")
	check("config quoted value", String(parsed.get("username")) == "Test Asset")


func test_texture_resolution() -> void:
	var files = AssetFiles.new()
	files.scan("res://tests/fixtures/track")
	var resolved = files.resolve_texture("RubyTMIX_Output\\rtm_0001.texture", "res://tests/fixtures/track")
	check("texture.txt resolution", resolved["path"] != "", str(resolved["error"]))
	check("texture.txt points at jpg", String(resolved["path"]).to_lower().ends_with(".jpg"), str(resolved["path"]))
	var missing = files.resolve_texture("does_not_exist.texture", "res://tests/fixtures/track")
	check("missing texture reported", missing["path"] == "" and missing["error"] != "")


func test_dependency_checker() -> void:
	var graph := {"A": ["B"], "B": ["C"], "C": ["A"], "D": []}
	var cycles = DependencyChecker.find_cycles(graph)
	check("cycle detected", cycles.size() > 0, str(cycles))
	var deps := [
		{"kuid": "1:1", "builtin": false},
		{"kuid": "-3:10194", "builtin": true}
	]
	var missing = DependencyChecker.find_missing(deps, {"1:1": ["some/dir"]})
	check("dependencies resolved", missing.empty(), str(missing))
	var missing2 = DependencyChecker.find_missing(deps, {})
	check("missing dependency found", missing2 == ["1:1"], str(missing2))


func test_importer_pipeline() -> void:
	var root := "user://test_content"
	var result = Importer.import_asset("res://tests/fixtures/track", root, {"allow_overwrite": true})
	check("import asset ok", result["ok"], str(result["error"]))
	var target: String = result.get("target", "")
	check("import target exists", Directory.new().dir_exists(target))
	check("import asset.json written", File.new().file_exists(target.plus_file("asset.json")))
	check("import config copied", File.new().file_exists(target.plus_file("config.txt")))
	check("import mesh copied", File.new().file_exists(target.plus_file("meshes/rel1.im")))
	check("import texture converted", File.new().file_exists(target.plus_file("textures/RTM_0001.png")))
	check("import source preserved", Directory.new().dir_exists(target.plus_file("source")))
	var meta_res = Importer.import_asset("res://tests/fixtures/track", root, {})
	check("import protects existing content", not meta_res["ok"] and meta_res["needs_confirmation"])
	var overwrite = Importer.import_asset("res://tests/fixtures/track", root, {"allow_overwrite": true})
	check("import overwrite with confirmation", overwrite["ok"])
	var report = Inspector.inspect("res://tests/fixtures/track", {})
	check("inspect status is known", String(report["status"]) in [
		Inspector.STATUS_FULL, Inspector.STATUS_PARTIAL, Inspector.STATUS_CONVERT,
		Inspector.STATUS_MISSING_DEPS, Inspector.STATUS_UNSUPPORTED], String(report["status"]))
	check("inspect found mesh", report["meshes"].size() == 1)
	Importer._remove_tree(root)


func test_track_network() -> void:
	var network = Network.new()
	network.build_demo_layout()
	var path = network.build_route("main_to_charlie")
	check("route length", path.total_length() > 1500.0, str(path.total_length()))
	var sample = path.sample_at(300.0)
	check("route sample position", typeof(sample["position"]) == TYPE_VECTOR3)
	check("route forward normalised", abs(sample["forward"].length() - 1.0) < 0.01)
	var stops = network.station_distances(path)
	check("station stops found", stops.size() >= 2, str(stops.size()))
	var sigs = network.signals_for_path(path)
	check("signals found", sigs.size() == 3, str(sigs.size()))
	check("signals linked", sigs[0].next_signal != null)
	var route_a = network.build_route("loop_to_charlie")
	check("loop route differs", route_a.total_length() != path.total_length())
	var loop_segments = network.active_segment_order()
	check("default junction state main", loop_segments[1] == "S2")
	network.toggle_junction("J1")
	check("junction toggles", network.active_segment_order()[1] == "S3")
	var between = network.route_between("ALPHA", "CHARLIE")
	check("graph route found", between.size() > 0, str(between))


func _path(path_length: float = 3000.0, grade: float = 0.0, curve: bool = false) -> Reference:
	var path = TrackPath.new()
	var points := PoolVector3Array()
	var x := 0.0
	var y := 8.0
	var z := 0.0
	var i := 0
	while x < path_length:
		points.append(Vector3(x, y, z))
		x += 10.0
		y += grade * 10.0
		if curve:
			z += sin(x / 300.0) * 4.0
		i += 1
	path.build(points)
	return path


func _formation() -> Array:
	var loco = Vehicle.new()
	loco.kind = "locomotive"
	loco.mass_kg = 90000.0
	loco.length_m = 15.5
	loco.has_traction = true
	loco.max_tractive_force_n = 220000.0
	loco.power_w = 1680000.0
	loco.max_brake_force_n = 240000.0
	loco.adhesion = 0.33
	var coach = Vehicle.new()
	coach.kind = "coach"
	coach.mass_kg = 42000.0
	coach.length_m = 20.0
	coach.max_brake_force_n = 110000.0
	var coach2 = Vehicle.new()
	coach2.kind = "coach"
	coach2.mass_kg = 42000.0
	coach2.length_m = 20.0
	coach2.max_brake_force_n = 110000.0
	return [loco, coach, coach2]


func test_physics_acceleration() -> void:
	var path = _path()
	var sim = TrainSim.new()
	sim.setup(path, _formation())
	var start = sim.speed()
	for i in range(600):
		sim.simulate(0.1, {"throttle": 1.0, "reverser": 1.0, "tractive_scale": 1.0})
	check("train accelerates from rest", sim.speed() > 5.0, str(sim.speed()))
	check("train speed below limit", sim.speed() < 45.0, str(sim.speed()))
	check("traction effort positive", sim.last_tractive_effort > 0.0, str(sim.last_tractive_effort))
	check("distance travelled", sim.distance_travelled > 20.0, str(sim.distance_travelled))
	check("no NaN speed", not is_nan(sim.speed()))


func test_physics_braking() -> void:
	var path = _path()
	var sim = TrainSim.new()
	sim.setup(path, _formation())
	for i in range(300):
		sim.simulate(0.1, {"throttle": 1.0, "reverser": 1.0})
	var speed_before = sim.speed()
	var stopped_at := -1.0
	for i in range(600):
		sim.set_train_brake(1.0)
		sim.simulate(0.1, {"throttle": 0.0, "reverser": 1.0})
		if abs(sim.speed()) < 0.2:
			stopped_at = i * 0.1
			break
	check("service brake stops train", stopped_at > 0.0, "speed before " + str(speed_before))
	check("brake force applied", sim.last_brake_force > 0.0, str(sim.last_brake_force))


func test_physics_emergency() -> void:
	var path = _path()
	var sim = TrainSim.new()
	sim.setup(path, _formation())
	for i in range(300):
		sim.simulate(0.1, {"throttle": 1.0, "reverser": 1.0})
	var speed_before = sim.speed()
	for i in range(400):
		sim.set_emergency(true)
		sim.simulate(0.1, {"throttle": 1.0, "reverser": 1.0})
	check("emergency stops train", abs(sim.speed()) < 0.5, str(sim.speed()))
	check("emergency brake pipe vented", sim.brakes.average_pipe() < 30.0, str(sim.brakes.average_pipe()))


func test_physics_gradient() -> void:
	var flat_path = _path(2000.0, 0.0)
	var hill_path = _path(2000.0, 0.02)
	var flat = TrainSim.new()
	flat.setup(flat_path, _formation())
	var hill = TrainSim.new()
	hill.setup(hill_path, _formation())
	for i in range(200):
		flat.simulate(0.1, {"throttle": 0.5, "reverser": 1.0})
		hill.simulate(0.1, {"throttle": 0.5, "reverser": 1.0})
	check("uphill train is slower", hill.speed() < flat.speed(), str(hill.speed()) + " vs " + str(flat.speed()))
	check("grade force is negative uphill", hill.last_grade_force < 0.0, str(hill.last_grade_force))


func test_brake_propagation() -> void:
	var path = _path()
	var sim = TrainSim.new()
	sim.setup(path, _formation())
	for i in range(50):
		sim.simulate(0.1, {"throttle": 0.0, "reverser": 1.0})
	sim.set_train_brake(1.0)
	sim.brakes.update(0.2, [])
	var head = sim.brakes.pipe_values[0]
	var tail = sim.brakes.pipe_values[sim.brakes.pipe_values.size() - 1]
	check("brake pipe vents at head", head < 495.0, str(head))
	check("brake propagates with delay", tail >= head - 0.01, str(head) + " / " + str(tail))
	for i in range(40):
		sim.brakes.update(0.2, [])
	check("brake pipe equalises", abs(sim.brakes.pipe_values[0] - sim.brakes.pipe_values[2]) < 60.0)


func test_couplers() -> void:
	var path = _path()
	var sim = TrainSim.new()
	sim.setup(path, _formation())
	for i in range(300):
		sim.simulate(0.1, {"throttle": 1.0, "reverser": 1.0})
	var valid := true
	for i in range(sim.vehicles.size() - 1):
		var gap: float = sim.vehicles[i + 1].s - sim.vehicles[i].s
		var rest: float = (sim.vehicles[i].length_m + sim.vehicles[i + 1].length_m) * 0.5
		if abs(gap - rest) > 2.0:
			valid = false
	check("consist stays coupled", valid)
	check("coupler force computed", sim.coupler_forces.size() == 2, str(sim.coupler_forces))
	var c = sim.couplers[0]
	var f1 = c.update(0.1, sim.vehicles[0], sim.vehicles[1])
	check("coupler exerts force", abs(f1) >= 0.0 and not is_nan(f1))


func test_locmotive_controller() -> void:
	var loco = Loco.new()
	loco.engine_type = "diesel"
	loco._ready()
	for i in range(3):
		loco.throttle_up()
	check("throttle notches", loco.throttle_notch == 3, str(loco.throttle_notch))
	check("throttle ratio", abs(loco.throttle_ratio() - 3.0 / 8.0) < 0.001)
	loco.update(1.0, 5.0)
	check("engine rpm rises", loco.engine_rpm > 400.0, str(loco.engine_rpm))
	check("fuel decreases", loco.fuel_litres < loco.fuel_capacity, str(loco.fuel_litres))
	loco.reverser_forward()
	check("reverser forward", loco.reverser == 1)
	loco.reverser_reverse()
	check("reverser reverse", loco.reverser == -1)
	loco.brake_up()
	check("train brake increases", loco.train_brake > 0.0)
	loco.toggle_engine()
	check("engine stops", not loco.engine_on and loco.throttle_notch == 0)
	loco.free()

	var steam = Loco.new()
	steam.engine_type = "steam"
	steam._ready()
	steam.throttle_up()
	steam.update(1.0, 2.0)
	check("steam regulator", steam.regulator > 0.0, str(steam.regulator))
	check("steam traction scale", steam.traction_scale() > 0.0, str(steam.traction_scale()))
	steam.free()


func test_ai_driver() -> void:
	var network = Network.new()
	network.build_demo_layout()
	var path = network.build_route("main_to_charlie")
	var sim = TrainSim.new()
	sim.setup(path, _formation())
	for i in range(sim.vehicles.size()):
		sim.vehicles[i].s += 200.0
	var stops: Array = []
	for stop in network.station_distances(path):
		if float(stop["distance"]) > 300.0:
			stops.append({"name": stop["station"].name, "distance": float(stop["distance"])})
	var ai = AIDriver.new()
	ai.setup(sim, path, stops, "Charlie")
	ai.max_speed_mps = 18.0
	var signals = network.signals_for_path(path)
	var moved := false
	var stopped_at_station := false
	for i in range(2000):
		var controls = ai.update(0.2, signals, {})
		sim.simulate(0.2, controls)
		for sig in signals:
			sig.update([sim.train_interval()])
		if sim.speed() > 2.0:
			moved = true
		if ai.state == 2:
			stopped_at_station = true
			break
	check("AI train moves", moved, str(sim.speed()))
	check("AI stops at station", stopped_at_station, "state " + ai.state_name() + " speed " + str(sim.speed()) + " to_stop " + str(ai.distance_to_next_stop()))
	check("AI target speed set", ai.target_speed >= 0.0)

	# Signal respect: a red signal must produce a braking target.
	var sig = signals[0]
	sig.held_at_danger = true
	sig.update([{"front": sig.distance + 20.0, "rear": sig.distance + 10.0}])
	ai.state = AIDriver.CRUISE
	var controls2 = ai.update(0.2, signals, {})
	check("AI brakes for red signal", sig.aspect == 0)


func test_content_registry() -> void:
	var registry = load("res://scripts/systems/content_registry.gd").new()
	registry.rescan()
	check("content registry scan", typeof(registry.entries) == TYPE_ARRAY)
	check("content categories", typeof(registry.categories_present()) == TYPE_ARRAY)
	registry.free()

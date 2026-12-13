# Gameplay scene: builds the route, drives the player train and one AI service.
extends Spatial

const NetworkScript := preload("res://scripts/railway/track_network.gd")
const RouteBuilderScript := preload("res://scripts/gameplay/route_builder.gd")
const TrainSimScript := preload("res://scripts/train_physics/train_sim.gd")
const VehicleScript := preload("res://scripts/train_physics/vehicle.gd")
const LocoScript := preload("res://scripts/locomotive/locomotive_controller.gd")
const TrainVisualScript := preload("res://scripts/gameplay/train_visual.gd")
const CameraRigScript := preload("res://scripts/camera/camera_rig.gd")
const HUDScript := preload("res://scripts/gameplay/hud.gd")
const AIDriverScript := preload("res://scripts/systems/ai_driver.gd")
const PauseMenuScript := preload("res://scripts/gameplay/pause_menu.gd")

var network = null
var route = null
var stops: Array = []
var player = null
var player_loco = null
var ai_train = null
var ai_driver = null
var ai_visual = null
var player_visual = null
var camera_rig = null
var hud = null
var route_builder = null
var signals: Array = []
var pause_menu = null
var time_accum := 0.0
var ai_timer := 0.0
var started := false
var collision_guard := 0.0
var fps_timer := 0.0
var fps_value := 0.0


func _ready() -> void:
	randomize()
	_build_environment()
	_build_route()
	_build_trains()
	_build_camera()
	_build_hud()
	_setup_pause_menu()
	started = true
	if GameSession.last_message != "":
		hud.show_message(GameSession.last_message, 4.0)
		GameSession.last_message = ""


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := ProceduralSky.new()
	sky.sky_top_color = Color(0.35, 0.52, 0.78)
	sky.sky_horizon_color = Color(0.75, 0.82, 0.9)
	sky.ground_bottom_color = Color(0.2, 0.24, 0.2)
	sky.ground_horizon_color = Color(0.55, 0.62, 0.55)
	sky.sun_angle_max = 8.0
	sky.sun_curve = 0.15
	env.background_sky = sky
	env.ambient_light_color = Color(0.65, 0.7, 0.78)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_color = Color(0.72, 0.8, 0.88)
	env.fog_sun_amount = 0.1
	env.fog_depth_begin = 250.0
	env.fog_depth_end = 1200.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.97, 0.9)
	sun.shadow_enabled = SettingsManager.shadows_enabled
	sun.directional_shadow_mode = DirectionalLight.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 260.0
	add_child(sun)


func _build_route() -> void:
	network = NetworkScript.new()
	network.build_demo_layout()
	route = network.build_route(GameSession.route_id)
	stops = network.station_distances(route)
	route_builder = RouteBuilderScript.new()
	route_builder.name = "Route"
	route_builder.build(route, network, stops)
	add_child(route_builder)
	signals = []
	for entry in route_builder.signal_nodes:
		signals.append(entry["signal"])


func _loco_vehicle() -> Reference:
	var v = VehicleScript.new()
	v.name = "GE CM20EMP"
	v.kind = "locomotive"
	v.mass_kg = 90000.0
	v.length_m = 15.5
	v.has_traction = true
	v.max_tractive_force_n = 220000.0
	v.power_w = 1680000.0
	v.max_speed_mps = 32.0
	v.adhesion = 0.32
	v.max_brake_force_n = 240000.0
	v.dynamic_brake_force_n = 90000.0
	v.rolling_a = 1200.0
	v.rolling_b = 12.0
	v.rolling_c = 2.2
	v.bogie_spacing_m = 9.0
	v.wheel_radius_m = 0.5
	return v


func _coach_vehicle(index: int) -> Reference:
	var v = VehicleScript.new()
	v.name = "Passenger coach " + str(index)
	v.kind = "coach"
	v.mass_kg = 42000.0
	v.length_m = 20.0
	v.max_brake_force_n = 110000.0
	v.rolling_a = 700.0
	v.rolling_b = 9.0
	v.rolling_c = 1.6
	v.bogie_spacing_m = 14.0
	v.wheel_radius_m = 0.45
	return v


func _build_trains() -> void:
	# Imported locomotive or placeholder.
	var loco_entry := ContentRegistry.first_of("locomotives")
	var coach_entry := ContentRegistry.first_of("rolling_stock")
	GameSession.player_loco_entry = loco_entry

	var player_formation: Array = []
	player_formation.append(_loco_vehicle())
	for i in range(3):
		player_formation.append(_coach_vehicle(i + 1))
	player = TrainSimScript.new()
	player.setup(route, player_formation)
	for i in range(player.vehicles.size()):
		player.vehicles[i].s += 210.0
	player.vehicles[0].handbrake = false

	player_loco = LocoScript.new()
	player_loco.loco_name = "PlayerLoco"
	player_loco.engine_type = "diesel"
	add_child(player_loco)
	player_loco.apply_config({"engine_type": "diesel", "name": "GE CM20EMP"})

	player_visual = TrainVisualScript.new()
	player_visual.name = "PlayerTrain"
	player_visual.setup(player, loco_entry, coach_entry)
	add_child(player_visual)

	# AI service ahead of the player, stopping at Bravo and Charlie.
	var ai_formation: Array = []
	ai_formation.append(_loco_vehicle())
	ai_formation.append(_coach_vehicle(1))
	ai_formation.append(_coach_vehicle(2))
	ai_train = TrainSimScript.new()
	ai_train.setup(route, ai_formation)
	for i in range(ai_train.vehicles.size()):
		ai_train.vehicles[i].s += 420.0
	ai_driver = AIDriverScript.new()
	var ai_stops: Array = []
	for stop in stops:
		if float(stop["distance"]) > 260.0:
			ai_stops.append({"name": stop["station"].name, "distance": float(stop["distance"])})
	ai_driver.setup(ai_train, route, ai_stops, "Charlie Junction")
	ai_driver.max_speed_mps = 18.0

	ai_visual = TrainVisualScript.new()
	ai_visual.name = "AITrain"
	ai_visual.setup(ai_train, loco_entry, coach_entry)
	add_child(ai_visual)


func _build_camera() -> void:
	camera_rig = CameraRigScript.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.setup(player)
	camera_rig.mouse_sensitivity = SettingsManager.mouse_sensitivity


func _build_hud() -> void:
	hud = HUDScript.new()
	hud.name = "HUD"
	add_child(hud)
	hud.connect("throttle_step", self, "_on_throttle_step")
	hud.connect("brake_step", self, "_on_brake_step")
	hud.connect("emergency_pressed", self, "_on_emergency")
	hud.connect("reverser_pressed", self, "_on_reverser")
	hud.connect("horn_changed", self, "_on_horn")
	hud.connect("camera_pressed", self, "_on_camera")
	hud.connect("pause_pressed", self, "_on_pause")


func _setup_pause_menu() -> void:
	pause_menu = PauseMenuScript.new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	pause_menu.connect("resume_requested", self, "_resume")
	pause_menu.connect("quit_requested", self, "_quit_to_menu")
	pause_menu.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_menu"):
		_on_pause()
	elif event.is_action_pressed("camera_next"):
		_on_camera()
	elif event.is_action_pressed("toggle_ai"):
		if ai_driver != null:
			ai_driver.enabled = not ai_driver.enabled
			hud.show_message("AI driver " + ("enabled" if ai_driver.enabled else "disabled"))
	elif event.is_action_pressed("toggle_hud"):
		hud.root.visible = not hud.root.visible


func _on_throttle_step(delta: int) -> void:
	if delta > 0:
		player_loco.throttle_up()
	else:
		player_loco.throttle_down()
	hud_force_update()


func _on_brake_step(delta: int) -> void:
	if delta > 0:
		player_loco.brake_up()
	else:
		player_loco.brake_down()
	hud_force_update()


func _on_emergency() -> void:
	if player.emergency:
		player.set_emergency(false)
		player_loco.train_brake = 0.0
		hud.show_message("Emergency brake released")
	else:
		player.set_emergency(true)
		hud.show_message("EMERGENCY BRAKE APPLIED")


func _on_reverser() -> void:
	var next := 1
	if player_loco.reverser == 1:
		next = 0
	elif player_loco.reverser == 0:
		next = -1
	player_loco.set_reverser(next)


func _on_horn(active: bool) -> void:
	player_loco.horn_press(active)


func _on_camera() -> void:
	var mode = camera_rig.cycle_mode()
	hud.show_message("Camera: " + mode, 1.5)


func _on_pause() -> void:
	if pause_menu.visible:
		_resume()
		return
	pause_menu.show_menu()
	get_tree().paused = true


func _resume() -> void:
	get_tree().paused = false
	pause_menu.visible = false


func _quit_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene("res://scenes/main_menu/MainMenu.tscn")


func _process(dt: float) -> void:
	if not started:
		return
	if Input.is_action_just_pressed("camera_free"):
		camera_rig.set_mode(3)  # CameraRig.Mode.FREE
	camera_rig.move_free(dt)


func _physics_process(dt: float) -> void:
	if not started:
		return
	_handle_keyboard()
	time_accum += dt
	var steps := 0
	while time_accum >= 0.016 and steps < 5:
		var step := 0.016
		time_accum -= step
		steps += 1
		player_loco.update(step, player.speed())
		var controls: Dictionary = player_loco.controls()
		controls["tractive_scale"] = player_loco.traction_scale() * 1.0
		# Feed the train brake handle into the brake system.
		player.set_train_brake(player_loco.train_brake)
		player.simulate(step, controls)

		ai_timer += step
		if ai_timer >= 0.25:
			ai_timer = 0.0
			var gap := _gap_to_player()
			var ai_controls: Dictionary = ai_driver.update(0.25, signals, gap)
			ai_train.simulate(0.25, ai_controls)
		_update_signals()
		_collision_guard(step)
	_update_hud()


func _handle_keyboard() -> void:
	if Input.is_action_just_pressed("throttle_up"):
		player_loco.throttle_up()
	if Input.is_action_just_pressed("throttle_down"):
		player_loco.throttle_down()
	if Input.is_action_just_pressed("brake_up"):
		player_loco.brake_up()
	if Input.is_action_just_pressed("brake_down"):
		player_loco.brake_down()
	if Input.is_action_just_pressed("reverser_forward"):
		player_loco.reverser_forward()
	if Input.is_action_just_pressed("reverser_reverse"):
		player_loco.reverser_reverse()
	if Input.is_action_just_pressed("emergency_brake"):
		_on_emergency()
	if Input.is_action_just_pressed("horn"):
		player_loco.horn_press(true)
	if Input.is_action_just_released("horn"):
		player_loco.horn_press(false)


func _gap_to_player() -> Dictionary:
	var ai_rear: float = ai_train.train_interval()["rear"]
	var player_front: float = player.train_interval()["front"]
	var gap: float = ai_rear - player_front
	if gap > 0.0 and gap < 1200.0:
		return {"distance": gap, "speed": ai_train.speed()}
	return {}


func _update_signals() -> void:
	var intervals: Array = [player.train_interval(), ai_train.train_interval()]
	for sig in signals:
		sig.update(intervals)
	for entry in route_builder.signal_nodes:
		var sig = entry["signal"]
		var mat: SpatialMaterial = entry["lamp_material"]
		mat.albedo_color = sig.aspect_color()
		mat.emission = sig.aspect_color()


func _collision_guard(dt: float) -> void:
	if collision_guard > 0.0:
		collision_guard -= dt
		return
	var ai_interval: Dictionary = ai_train.train_interval()
	var player_interval: Dictionary = player.train_interval()
	var gap: float = float(ai_interval["rear"]) - float(player_interval["front"])
	if gap < 2.0 and abs(player.speed()) > 0.5:
		player.set_emergency(true)
		ai_train.set_emergency(true)
		hud.show_message("COLLISION PREVENTION: emergency stop", 4.0)
		collision_guard = 6.0


func _nearest_signal() -> Reference:
	var front: float = player.train_interval()["front"]
	var best = null
	var best_d := 1e9
	for sig in signals:
		var d: float = float(sig.distance) - front
		if d > -5.0 and d < best_d:
			best_d = d
			best = sig
	return best


func _next_station_text() -> String:
	var front: float = player.train_interval()["front"]
	for stop in stops:
		var d: float = float(stop["distance"]) - front
		if d > -8.0:
			return "Next stop: " + stop["station"].name + " in " + str(int(max(0.0, d))) + " m"
	return "Next stop: end of line"


func _update_hud() -> void:
	var speed = player.speed()
	var sig := _nearest_signal()
	var sig_text := "NONE AHEAD"
	var sig_color := Color(0.8, 0.8, 0.8)
	if sig != null:
		var d: float = float(sig.distance) - float(player.train_interval()["front"])
		sig_text = sig.aspect_text() + "  (" + str(int(max(0.0, d))) + " m)"
		sig_color = sig.aspect_color()
	var throttle_text := "Throttle " + str(player_loco.throttle_notch) + "/8"
	if player_loco.engine_type == "steam":
		throttle_text = "Regulator " + str(int(player_loco.regulator * 100)) + "%"
	var brake_kpa = int(player.brakes.average_pipe())
	fps_timer += 1.0
	var fps_text := ""
	if SettingsManager.show_fps:
		fps_value = Engine.get_frames_per_second()
		fps_text = "FPS " + str(fps_value)
	var ai_text := ""
	if ai_driver != null:
		ai_text = "AI train: " + ai_driver.state_name() + " - " + ai_driver.last_action
	var data := {
		"speed_display": speed * 3.6 if SettingsManager.units_kmh else speed * 2.23694,
		"speed_unit": "km/h" if SettingsManager.units_kmh else "mph",
		"throttle": player_loco.throttle_ratio() * 100.0,
		"throttle_text": throttle_text,
		"brake_text": "Brake pipe " + str(brake_kpa) + " kPa",
		"brake_percent": player.brakes.average_pipe() / 500.0 * 100.0,
		"brake_state": player.brakes.status_text(),
		"reverser": "Reverser: " + ("FWD" if player_loco.reverser > 0 else ("REV" if player_loco.reverser < 0 else "NEUTRAL")),
		"signal_text": "NEXT SIGNAL: " + sig_text,
		"signal_color": sig_color,
		"station_text": _next_station_text(),
		"ai_text": ai_text,
		"fps_text": fps_text,
		"camera_mode": camera_rig.current_mode_name()
	}
	hud.update_state(data)


func hud_force_update() -> void:
	if hud != null:
		_update_hud()

# Locomotive controls and machine model.
#
# Diesel-electric: notched throttle, engine rpm, fuel, dynamic brake.
# Steam: regulator, cutoff, boiler pressure, water and fire.
#
# The controller does not move the train. It only produces the control values
# that TrainSimulation uses, plus status data for the HUD and audio.
class_name LocomotiveController
extends Node

const THROTTLE_NOTCHES := 8

var engine_type := "diesel"     # diesel | steam
var loco_name := "Locomotive"

var throttle_notch := 0
var reverser := 0               # -1 reverse, 0 neutral, 1 forward
var train_brake := 0.0          # 0..1 automatic air brake
var independent_brake := 0.0    # 0..1 locomotive brake
var dynamic_brake := 0.0
var horn_active := false

# Diesel state.
var engine_on := true
var engine_rpm := 400.0
var idle_rpm := 400.0
var max_rpm := 1800.0
var fuel_litres := 3000.0
var fuel_capacity := 3000.0
var fuel_use_lph := 0.0

# Steam state.
var boiler_pressure_bar := 14.0
var max_boiler_pressure_bar := 16.0
var water_level := 0.8
var fire_intensity := 0.7
var regulator := 0.0
var cutoff := 0.35
var steam_tractive_force_n := 180000.0
var safety_valve_open := false

var engine_sound: AudioStreamPlayer
var horn_sound: AudioStreamPlayer
var _sound_ready := false
var _steam_volume := 0.0


func _ready() -> void:
	_setup_audio()


func _setup_audio() -> void:
	if _sound_ready:
		return
	_sound_ready = true
	var loop := _make_loop_sample()
	if loop != null:
		engine_sound = AudioStreamPlayer.new()
		engine_sound.stream = loop
		engine_sound.volume_db = -14.0
		engine_sound.pitch_scale = 0.8
		add_child(engine_sound)
		engine_sound.play()
	var horn := _make_horn_sample()
	if horn != null:
		horn_sound = AudioStreamPlayer.new()
		horn_sound.stream = horn
		horn_sound.volume_db = -6.0
		add_child(horn_sound)


func apply_config(config: Dictionary) -> void:
	if config.has("engine_type"):
		engine_type = String(config["engine_type"])
	if config.has("name"):
		loco_name = String(config["name"])
	if config.has("max_rpm"):
		max_rpm = float(config["max_rpm"])
	if config.has("fuel_capacity"):
		fuel_capacity = float(config["fuel_capacity"])
		fuel_litres = fuel_capacity
	if config.has("steam_tractive_force_n"):
		steam_tractive_force_n = float(config["steam_tractive_force_n"])
	_setup_audio()


# ------------------------------------------------------------- controls

func throttle_up() -> void:
	if engine_type == "steam":
		regulator = clamp(regulator + 0.125, 0.0, 1.0)
	else:
		if not engine_on:
			return
		throttle_notch = min(THROTTLE_NOTCHES, throttle_notch + 1)


func throttle_down() -> void:
	if engine_type == "steam":
		regulator = clamp(regulator - 0.125, 0.0, 1.0)
	else:
		throttle_notch = max(0, throttle_notch - 1)


func brake_up() -> void:
	train_brake = clamp(train_brake + 0.1, 0.0, 1.0)


func brake_down() -> void:
	train_brake = clamp(train_brake - 0.1, 0.0, 1.0)


func independent_brake_up() -> void:
	independent_brake = clamp(independent_brake + 0.1, 0.0, 1.0)


func independent_brake_down() -> void:
	independent_brake = clamp(independent_brake - 0.1, 0.0, 1.0)


func set_reverser(value: int) -> void:
	reverser = int(clamp(value, -1, 1))
	if abs(reverser) > 0 and abs(reverser) < 1:
		reverser = 1 if reverser > 0 else -1


func reverser_forward() -> void:
	set_reverser(1)


func reverser_reverse() -> void:
	set_reverser(-1)


func toggle_engine() -> void:
	if engine_type == "diesel":
		engine_on = not engine_on
		if not engine_on:
			throttle_notch = 0


func toggles_dynamic_brake(level: float) -> void:
	dynamic_brake = clamp(level, 0.0, 1.0)


func horn_press(active: bool) -> void:
	horn_active = active
	if horn_sound != null:
		if active and not horn_sound.playing:
			horn_sound.play()
		elif not active:
			horn_sound.stop()


# ------------------------------------------------------------------ model

func update(dt: float, speed_mps: float) -> void:
	if engine_type == "diesel":
		_update_diesel(dt, speed_mps)
	else:
		_update_steam(dt, speed_mps)
	_update_audio(speed_mps)


func _update_diesel(dt: float, speed_mps: float) -> void:
	var target_rpm := idle_rpm
	if engine_on:
		var notch_ratio := float(throttle_notch) / float(THROTTLE_NOTCHES)
		target_rpm = idle_rpm + (max_rpm - idle_rpm) * notch_ratio
		var engine_load := notch_ratio
		if abs(speed_mps) > 0.5:
			target_rpm += 120.0 * (abs(speed_mps) / 22.0)
		engine_rpm = lerp(engine_rpm, target_rpm, clamp(dt * 0.9, 0.0, 1.0))
		fuel_use_lph = 25.0 + 220.0 * engine_load
		fuel_litres = max(0.0, fuel_litres - fuel_use_lph * dt / 3600.0)
		if fuel_litres <= 0.0:
			engine_on = false
			throttle_notch = 0
	else:
		engine_rpm = lerp(engine_rpm, 0.0, clamp(dt * 1.5, 0.0, 1.0))
		fuel_use_lph = 0.0
	# Dynamic brake fades in with speed.
	dynamic_brake = clamp(dynamic_brake, 0.0, 1.0)


func _update_steam(dt: float, speed_mps: float) -> void:
	var demand := regulator * (0.35 + cutoff)
	var heat := fire_intensity * 1.1
	boiler_pressure_bar += (heat - demand * 0.9 - 0.05) * dt * 0.08
	if boiler_pressure_bar > max_boiler_pressure_bar:
		boiler_pressure_bar = max_boiler_pressure_bar
		safety_valve_open = true
	else:
		safety_valve_open = false
	boiler_pressure_bar = max(0.2, boiler_pressure_bar)
	water_level = clamp(water_level - demand * dt * 0.006 + 0.0004, 0.0, 1.0)
	throttle_notch = int(round(regulator * THROTTLE_NOTCHES))
	engine_rpm = 150.0 + regulator * 450.0
	if water_level <= 0.02:
		regulator = 0.0


func traction_scale() -> float:
	if engine_type == "steam":
		var pressure_factor: float = clamp(boiler_pressure_bar / max_boiler_pressure_bar, 0.0, 1.0)
		return clamp(pressure_factor * (0.4 + cutoff * 1.6), 0.0, 1.0)
	if not engine_on:
		return 0.0
	return 1.0


func throttle_ratio() -> float:
	if engine_type == "steam":
		return regulator
	return float(throttle_notch) / float(THROTTLE_NOTCHES)


func controls() -> Dictionary:
	var cutoff_ratio := throttle_ratio()
	return {
		"throttle": cutoff_ratio,
		"reverser": float(reverser),
		"tractive_scale": traction_scale(),
		"dynamic_brake": dynamic_brake if engine_type == "diesel" else 0.0,
		"independent_brake": independent_brake
	}


func status_lines() -> Array:
	var lines: Array = []
	if engine_type == "diesel":
		lines.append("Engine: " + ("RUNNING" if engine_on else "STOPPED"))
		lines.append("RPM: " + str(int(engine_rpm)))
		lines.append("Fuel: " + str(int(fuel_litres)) + " L")
	else:
		lines.append("Boiler: " + str(stepify(boiler_pressure_bar, 0.1)) + " bar")
		lines.append("Water: " + str(int(water_level * 100.0)) + " %")
		lines.append("Cutoff: " + str(int(cutoff * 100.0)) + " %")
	lines.append("Reverser: " + ("FWD" if reverser > 0 else ("REV" if reverser < 0 else "NEUTRAL")))
	return lines


# ------------------------------------------------------------------ audio

func _update_audio(speed_mps: float) -> void:
	if engine_sound == null:
		return
	var pitch := 0.6
	if engine_type == "diesel":
		pitch = clamp(engine_rpm / 900.0, 0.45, 1.9)
		engine_sound.volume_db = -26.0 + 12.0 * throttle_ratio() + (3.0 if engine_on else -20.0)
		if not engine_on:
			pitch = 0.2
	else:
		pitch = clamp(0.7 + regulator * 0.9 + abs(speed_mps) * 0.01, 0.6, 2.2)
		engine_sound.volume_db = -22.0 + 10.0 * regulator
	engine_sound.pitch_scale = lerp(engine_sound.pitch_scale, pitch, 0.1)


func _make_loop_sample() -> AudioStreamSample:
	# A loopable diesel rumble: a low saw plus filtered noise.
	var rate := 22050
	var seconds := 1.0
	var frames := int(rate * seconds)
	var data := PoolByteArray()
	data.resize(frames * 2)
	var phase := 0.0
	var noise_state := 0.0
	for i in range(frames):
		phase += TAU * 42.0 / rate
		noise_state = noise_state * 0.96 + rand_range(-1.0, 1.0) * 0.04
		var s := sin(phase) * 0.35 + sin(phase * 2.0) * 0.18 + noise_state * 1.6
		# Fade the ends so the loop does not click.
		var env := 1.0
		var edge := 400
		if i < edge:
			env = float(i) / float(edge)
		elif i > frames - edge:
			env = float(frames - i) / float(edge)
		var sample := int(clamp(s * env * 0.5, -1.0, 1.0) * 32767.0)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	var stream := AudioStreamSample.new()
	stream.format = AudioStreamSample.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamSample.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream


func _make_horn_sample() -> AudioStreamSample:
	var rate := 22050
	var frames := int(rate * 1.2)
	var data := PoolByteArray()
	data.resize(frames * 2)
	for i in range(frames):
		var t := float(i) / rate
		var env := clamp(t * 12.0, 0.0, 1.0) * clamp((1.2 - t) * 8.0, 0.0, 1.0)
		var s := sin(TAU * 311.0 * t) * 0.5 + sin(TAU * 415.0 * t) * 0.35
		var sample := int(clamp(s * env, -1.0, 1.0) * 20000.0)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	var stream := AudioStreamSample.new()
	stream.format = AudioStreamSample.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream

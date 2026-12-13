# SettingsManager (autoload): persisted settings and input bindings.
# Input actions are created at runtime so the project does not depend on a
# large [input] block in project.godot.
extends Node

const SETTINGS_PATH := "user://settings.cfg"

var master_volume := 0.8
var engine_volume := 0.8
var shadows_enabled := true
var quality_level := 0  # 0 = low (mobile), 1 = medium, 2 = high
var mouse_sensitivity := 0.25
var invert_pan := false
var show_fps := false
var units_kmh := true
var camera_fov := 70.0
var fullscreen := false


func _ready() -> void:
	_register_actions()
	load_settings()


func _register_actions() -> void:
	_add_action("throttle_up", [KEY_W, KEY_UP], []) # 0 = joypad A
	_add_action("throttle_down", [KEY_S, KEY_DOWN], []) # 1 = joypad B
	_add_action("brake_up", [KEY_B, KEY_LEFT], [])
	_add_action("brake_down", [KEY_N, KEY_RIGHT], [])
	_add_action("reverser_forward", [KEY_R], [])
	_add_action("reverser_reverse", [KEY_F], [])
	_add_action("emergency_brake", [KEY_X], [])
	_add_action("horn", [KEY_H], [])
	_add_action("camera_next", [KEY_C], [])
	_add_action("camera_free", [KEY_V], [])
	_add_action("toggle_ai", [KEY_T], [])
	_add_action("pause_menu", [KEY_ESCAPE, KEY_P], [])
	_add_action("toggle_hud", [KEY_F1], [])
	_add_action("look_left", [KEY_Q], [])
	_add_action("look_right", [KEY_E], [])


func _add_action(action: String, keys: Array, buttons: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.scancode = k
		InputMap.action_add_event(action, ev)
	for b in buttons:
		var jb := InputEventJoypadButton.new()
		jb.button_index = b
		InputMap.action_add_event(action, jb)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	master_volume = cfg.get_value("audio", "master", master_volume)
	engine_volume = cfg.get_value("audio", "engine", engine_volume)
	shadows_enabled = cfg.get_value("video", "shadows", shadows_enabled)
	quality_level = cfg.get_value("video", "quality", quality_level)
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	camera_fov = cfg.get_value("video", "fov", camera_fov)
	show_fps = cfg.get_value("video", "show_fps", show_fps)
	units_kmh = cfg.get_value("gameplay", "units_kmh", units_kmh)
	mouse_sensitivity = cfg.get_value("gameplay", "mouse_sensitivity", mouse_sensitivity)
	invert_pan = cfg.get_value("gameplay", "invert_pan", invert_pan)
	apply_audio()
	apply_video()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "engine", engine_volume)
	cfg.set_value("video", "shadows", shadows_enabled)
	cfg.set_value("video", "quality", quality_level)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "fov", camera_fov)
	cfg.set_value("video", "show_fps", show_fps)
	cfg.set_value("gameplay", "units_kmh", units_kmh)
	cfg.set_value("gameplay", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("gameplay", "invert_pan", invert_pan)
	cfg.save(SETTINGS_PATH)
	apply_audio()
	apply_video()


func apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear2db(clamp(master_volume, 0.0, 1.0)))


func apply_video() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	match quality_level:
		0:
			vp.msaa = Viewport.MSAA_DISABLED
			vp.shadow_atlas_size = 1024
			vp.usage = Viewport.USAGE_3D
		1:
			vp.msaa = Viewport.MSAA_2X
			vp.shadow_atlas_size = 2048
		2:
			vp.msaa = Viewport.MSAA_4X
			vp.shadow_atlas_size = 4096
	OS.window_fullscreen = fullscreen


func speed_text(meters_per_second: float) -> String:
	if units_kmh:
		return str(int(round(abs(meters_per_second) * 3.6))) + " km/h"
	return str(int(round(abs(meters_per_second) * 2.23694))) + " mph"

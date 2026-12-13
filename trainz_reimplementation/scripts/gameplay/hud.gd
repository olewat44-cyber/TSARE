# In-game HUD: speedometer, throttle/brake state, signal aspect, station info,
# camera mode and touch controls for Android.
class_name TrainHUD
extends CanvasLayer

signal throttle_step(delta)
signal brake_step(delta)
signal emergency_pressed
signal reverser_pressed
signal horn_changed(active)
signal camera_pressed
signal pause_pressed
signal hud_toggle

var speed_label: Label
var unit_label: Label
var throttle_bar: ProgressBar
var throttle_label: Label
var brake_bar: ProgressBar
var brake_label: Label
var brake_state: Label
var reverser_label: Label
var signal_label: Label
var station_label: Label
var message_label: Label
var ai_label: Label
var fps_label: Label
var camera_button: Button
var root: Control
var toast_time := 0.0


func _ready() -> void:
	layer = 10
	_build()


func _build() -> void:
	root = Control.new()
	root.name = "HUDRoot"
	root.set_anchors_preset(Control.PRESET_WIDE)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var speed_panel := Panel.new()
	speed_panel.rect_position = Vector2(24, 24)
	speed_panel.rect_size = Vector2(240, 128)
	speed_panel.self_modulate = Color(0, 0, 0, 0.35)
	root.add_child(speed_panel)
	speed_label = Label.new()
	speed_label.rect_position = Vector2(16, 4)
	speed_label.rect_size = Vector2(200, 70)
	speed_label.text = "0"
	speed_panel.add_child(speed_label)
	unit_label = Label.new()
	unit_label.rect_position = Vector2(16, 84)
	unit_label.text = "km/h"
	unit_label.add_color_override("font_color", Color(0.8, 0.85, 0.9))
	speed_panel.add_child(unit_label)

	var info := Panel.new()
	info.rect_position = Vector2(24, 164)
	info.rect_size = Vector2(310, 196)
	info.self_modulate = Color(0, 0, 0, 0.32)
	root.add_child(info)
	var vbox := VBoxContainer.new()
	vbox.rect_position = Vector2(12, 8)
	vbox.rect_size = Vector2(286, 180)
	info.add_child(vbox)

	throttle_label = Label.new()
	throttle_label.text = "Throttle 0/8"
	vbox.add_child(throttle_label)
	throttle_bar = ProgressBar.new()
	throttle_bar.max_value = 100
	throttle_bar.percent_visible = false
	throttle_bar.rect_min_size = Vector2(270, 14)
	vbox.add_child(throttle_bar)

	brake_label = Label.new()
	brake_label.text = "Brake pipe 500 kPa"
	vbox.add_child(brake_label)
	brake_bar = ProgressBar.new()
	brake_bar.max_value = 100
	brake_bar.percent_visible = false
	brake_bar.rect_min_size = Vector2(270, 14)
	vbox.add_child(brake_bar)

	brake_state = Label.new()
	brake_state.text = "RELEASED"
	vbox.add_child(brake_state)
	reverser_label = Label.new()
	reverser_label.text = "Reverser: NEUTRAL"
	vbox.add_child(reverser_label)

	var signal_panel := Panel.new()
	signal_panel.rect_position = Vector2(24, 372)
	signal_panel.rect_size = Vector2(310, 82)
	signal_panel.self_modulate = Color(0.1, 0.1, 0.1, 0.55)
	root.add_child(signal_panel)
	signal_label = Label.new()
	signal_label.rect_position = Vector2(14, 8)
	signal_label.rect_size = Vector2(280, 60)
	signal_label.text = "NEXT SIGNAL: CLEAR"
	signal_panel.add_child(signal_label)

	station_label = Label.new()
	station_label.rect_position = Vector2(24, 468)
	station_label.text = "Next stop: -"
	root.add_child(station_label)

	ai_label = Label.new()
	ai_label.rect_position = Vector2(24, 498)
	ai_label.add_color_override("font_color", Color(0.7, 0.85, 1.0))
	ai_label.text = ""
	root.add_child(ai_label)

	fps_label = Label.new()
	fps_label.rect_position = Vector2(24, 528)
	fps_label.add_color_override("font_color", Color(0.75, 0.75, 0.75))
	fps_label.text = ""
	root.add_child(fps_label)

	message_label = Label.new()
	message_label.anchor_left = 0.2
	message_label.anchor_right = 0.8
	message_label.rect_position = Vector2(0, 110)
	message_label.align = Label.ALIGN_CENTER
	message_label.add_color_override("font_color", Color(1, 0.95, 0.6))
	root.add_child(message_label)

	var top := HBoxContainer.new()
	top.anchor_left = 1.0
	top.anchor_right = 1.0
	top.anchor_top = 0.0
	top.margin_left = -360
	top.margin_right = -24
	top.margin_top = 24
	top.rect_size = Vector2(336, 48)
	top.alignment = BoxContainer.ALIGN_END
	root.add_child(top)

	camera_button = Button.new()
	camera_button.text = "Camera: External"
	camera_button.rect_min_size = Vector2(180, 44)
	camera_button.connect("pressed", self, "emit_signal", ["camera_pressed"])
	top.add_child(camera_button)

	var pause_button := Button.new()
	pause_button.text = "Pause"
	pause_button.rect_min_size = Vector2(100, 44)
	pause_button.connect("pressed", self, "emit_signal", ["pause_pressed"])
	top.add_child(pause_button)

	_build_touch_controls()


func _build_touch_controls() -> void:
	var right := VBoxContainer.new()
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.anchor_top = 1.0
	right.anchor_bottom = 1.0
	right.margin_left = -230
	right.margin_right = -24
	right.margin_top = -290
	right.margin_bottom = -24
	right.alignment = BoxContainer.ALIGN_END
	root.add_child(right)

	right.add_child(_step_button("Throttle +", 1, false))
	right.add_child(_step_button("Throttle -", -1, false))
	right.add_child(_step_button("Brake +", 1, true))
	right.add_child(_step_button("Brake -", -1, true))

	var emergency := Button.new()
	emergency.text = "EMERGENCY"
	emergency.rect_min_size = Vector2(200, 54)
	emergency.connect("pressed", self, "emit_signal", ["emergency_pressed"])
	right.add_child(emergency)

	var left := VBoxContainer.new()
	left.anchor_top = 1.0
	left.anchor_bottom = 1.0
	left.margin_top = -220
	left.margin_bottom = -24
	left.rect_position = Vector2(24, 0)
	left.alignment = BoxContainer.ALIGN_END
	root.add_child(left)

	var rev := Button.new()
	rev.text = "Reverser"
	rev.rect_min_size = Vector2(170, 54)
	rev.connect("pressed", self, "emit_signal", ["reverser_pressed"])
	left.add_child(rev)

	var horn := Button.new()
	horn.text = "Horn"
	horn.rect_min_size = Vector2(170, 54)
	horn.connect("button_down", self, "emit_signal", ["horn_changed", true])
	horn.connect("button_up", self, "emit_signal", ["horn_changed", false])
	left.add_child(horn)


func _step_button(text: String, delta: int, is_brake: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.rect_min_size = Vector2(200, 54)
	if is_brake:
		b.connect("pressed", self, "emit_signal", ["brake_step", delta])
	else:
		b.connect("pressed", self, "emit_signal", ["throttle_step", delta])
	return b


func update_state(data: Dictionary) -> void:
	speed_label.text = str(int(round(float(data.get("speed_display", 0.0)))))
	unit_label.text = String(data.get("speed_unit", "km/h"))
	throttle_label.text = String(data.get("throttle_text", "Throttle"))
	throttle_bar.value = float(data.get("throttle", 0.0))
	brake_label.text = String(data.get("brake_text", ""))
	brake_bar.value = float(data.get("brake_percent", 0.0))
	brake_state.text = String(data.get("brake_state", ""))
	reverser_label.text = String(data.get("reverser", "Reverser: NEUTRAL"))
	signal_label.text = String(data.get("signal_text", "NEXT SIGNAL: -"))
	signal_label.add_color_override("font_color", data.get("signal_color", Color(1, 1, 1)))
	station_label.text = String(data.get("station_text", ""))
	ai_label.text = String(data.get("ai_text", ""))
	fps_label.text = String(data.get("fps_text", ""))
	if camera_button != null:
		camera_button.text = "Camera: " + String(data.get("camera_mode", "External"))


func show_message(text: String, seconds: float = 3.0) -> void:
	message_label.text = text
	toast_time = seconds


func _process(dt: float) -> void:
	if toast_time > 0.0:
		toast_time -= dt
		if toast_time <= 0.0:
			message_label.text = ""

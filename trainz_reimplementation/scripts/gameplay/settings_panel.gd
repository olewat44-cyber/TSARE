# Settings overlay shared by the main menu and the pause menu.
class_name SettingsPanel
extends CanvasLayer

var root: Control
var volume_slider: HSlider
var shadows_check: CheckBox
var units_check: CheckBox
var fps_check: CheckBox
var quality_option: OptionButton


func _ready() -> void:
	layer = 30
	pause_mode = Node.PAUSE_MODE_PROCESS
	_build()
	visible = false


func _build() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_WIDE)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_WIDE)
	root.add_child(dim)

	var panel := Panel.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.margin_left = -260
	panel.margin_top = -230
	panel.margin_right = 260
	panel.margin_bottom = 230
	root.add_child(panel)

	var title := Label.new()
	title.text = "SETTINGS"
	title.rect_position = Vector2(20, 16)
	title.rect_size = Vector2(480, 34)
	title.align = Label.ALIGN_CENTER
	panel.add_child(title)

	var vbox := VBoxContainer.new()
	vbox.rect_position = Vector2(30, 70)
	vbox.rect_size = Vector2(460, 340)
	vbox.add_constant_override("separation", 10)
	panel.add_child(vbox)

	vbox.add_child(_label("Master volume"))
	volume_slider = HSlider.new()
	volume_slider.min_value = 0
	volume_slider.max_value = 100
	volume_slider.step = 1
	volume_slider.value = SettingsManager.master_volume * 100.0
	volume_slider.rect_min_size = Vector2(440, 24)
	vbox.add_child(volume_slider)

	vbox.add_child(_label("Graphics quality"))
	quality_option = OptionButton.new()
	quality_option.add_item("Low (mobile)", 0)
	quality_option.add_item("Medium", 1)
	quality_option.add_item("High", 2)
	quality_option.selected = SettingsManager.quality_level
	vbox.add_child(quality_option)

	shadows_check = CheckBox.new()
	shadows_check.text = "Shadows"
	shadows_check.pressed = SettingsManager.shadows_enabled
	vbox.add_child(shadows_check)

	units_check = CheckBox.new()
	units_check.text = "Use km/h (else mph)"
	units_check.pressed = SettingsManager.units_kmh
	vbox.add_child(units_check)

	fps_check = CheckBox.new()
	fps_check.text = "Show FPS counter"
	fps_check.pressed = SettingsManager.show_fps
	vbox.add_child(fps_check)

	var buttons := HBoxContainer.new()
	buttons.rect_min_size = Vector2(460, 50)
	buttons.alignment = BoxContainer.ALIGN_CENTER
	vbox.add_child(buttons)
	var save := Button.new()
	save.text = "Apply"
	save.rect_min_size = Vector2(140, 44)
	save.connect("pressed", self, "_on_apply")
	buttons.add_child(save)
	var close := Button.new()
	close.text = "Close"
	close.rect_min_size = Vector2(140, 44)
	close.connect("pressed", self, "_on_close")
	buttons.add_child(close)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func open() -> void:
	visible = true
	volume_slider.value = SettingsManager.master_volume * 100.0
	quality_option.selected = SettingsManager.quality_level
	shadows_check.pressed = SettingsManager.shadows_enabled
	units_check.pressed = SettingsManager.units_kmh
	fps_check.pressed = SettingsManager.show_fps


func _on_apply() -> void:
	SettingsManager.master_volume = volume_slider.value / 100.0
	SettingsManager.quality_level = quality_option.selected
	SettingsManager.shadows_enabled = shadows_check.pressed
	SettingsManager.units_kmh = units_check.pressed
	SettingsManager.show_fps = fps_check.pressed
	SettingsManager.save_settings()
	var sun := get_tree().get_root().find_node("Sun", true, false)
	if sun != null and sun is DirectionalLight:
		sun.shadow_enabled = SettingsManager.shadows_enabled


func _on_close() -> void:
	visible = false

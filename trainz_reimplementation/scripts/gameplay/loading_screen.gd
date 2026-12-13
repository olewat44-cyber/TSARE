# Loading screen shown between menu and gameplay.
extends Control

var bar: ProgressBar
var label: Label
var elapsed := 0.0
var done := false


func _ready() -> void:
	_build()
	ContentRegistry.rescan()


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.08, 0.1)
	bg.set_anchors_preset(Control.PRESET_WIDE)
	add_child(bg)

	var title := Label.new()
	title.text = GameSession.route_name
	title.rect_position = Vector2(0, 300)
	title.anchor_right = 1.0
	title.align = Label.ALIGN_CENTER
	title.add_color_override("font_color", Color(1.0, 0.82, 0.35))
	add_child(title)

	label = Label.new()
	label.text = "Preparing route, track and trains..."
	label.rect_position = Vector2(0, 350)
	label.anchor_right = 1.0
	label.align = Label.ALIGN_CENTER
	add_child(label)

	bar = ProgressBar.new()
	bar.rect_position = Vector2(0, 400)
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.margin_left = -240
	bar.margin_right = 240
	bar.rect_size = Vector2(480, 18)
	bar.max_value = 100
	add_child(bar)


func _process(dt: float) -> void:
	elapsed += dt
	bar.value = min(100.0, elapsed * 160.0)
	if elapsed > 0.75 and not done:
		done = true
		label.text = "Starting..."
		get_tree().change_scene("res://scenes/gameplay/Gameplay.tscn")

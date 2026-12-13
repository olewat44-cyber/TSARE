# Route selection screen. The list comes from TrackNetwork.route_variants().
extends Control

const NetworkScript := preload("res://scripts/railway/track_network.gd")

var routes: Array = []
var list: ItemList
var detail: Label
var start_button: Button


func _ready() -> void:
	var network = NetworkScript.new()
	routes = network.route_variants()
	_build()


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.09, 0.11)
	bg.set_anchors_preset(Control.PRESET_WIDE)
	add_child(bg)

	var title := Label.new()
	title.text = "SELECT A ROUTE"
	title.rect_position = Vector2(64, 40)
	title.add_color_override("font_color", Color(1.0, 0.82, 0.35))
	add_child(title)

	list = ItemList.new()
	list.rect_position = Vector2(64, 100)
	list.rect_size = Vector2(520, 380)
	for r in routes:
		list.add_item(String(r["name"]))
	list.connect("item_selected", self, "_on_select")
	add_child(list)

	detail = Label.new()
	detail.rect_position = Vector2(620, 100)
	detail.rect_size = Vector2(560, 300)
	detail.autowrap = true
	detail.text = "Select a route to see the details."
	add_child(detail)

	start_button = Button.new()
	start_button.text = "Start driving"
	start_button.rect_position = Vector2(620, 420)
	start_button.rect_size = Vector2(260, 52)
	start_button.disabled = true
	start_button.connect("pressed", self, "_on_start")
	add_child(start_button)

	var back := Button.new()
	back.text = "Back"
	back.rect_position = Vector2(64, 520)
	back.rect_size = Vector2(200, 48)
	back.connect("pressed", self, "_on_back")
	add_child(back)

	var hint := Label.new()
	hint.text = "Controls: W/S throttle, B/N train brake, R/F reverser, X emergency, H horn, C camera, Esc pause"
	hint.rect_position = Vector2(64, 600)
	hint.add_color_override("font_color", Color(0.6, 0.65, 0.7))
	add_child(hint)


func _on_select(index: int) -> void:
	var r: Dictionary = routes[index]
	detail.text = String(r["name"]) + "\n\n" + String(r["description"]) + \
		"\n\nThe line has 4 stations, 2 junctions, a passing loop and 3 signals. " + \
		"An AI service runs ahead of you; signals protect the blocks."
	start_button.disabled = false


func _on_start() -> void:
	var selected := list.get_selected_items()
	if selected.size() == 0:
		return
	var r: Dictionary = routes[selected[0]]
	GameSession.set_route(String(r["id"]), String(r["name"]))
	get_tree().change_scene("res://scenes/gameplay/LoadingScreen.tscn")


func _on_back() -> void:
	get_tree().change_scene("res://scenes/main_menu/MainMenu.tscn")

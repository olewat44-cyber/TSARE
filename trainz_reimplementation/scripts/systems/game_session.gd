# GameSession (autoload): small state shared between menus and gameplay.
extends Node

var route_id := "main_to_charlie"
var route_name := "Alpha - Charlie (main line)"
var player_loco_entry: Dictionary = {}
var last_message := ""
var show_loading := true
var difficulty := 0


func set_route(id: String, display_name: String) -> void:
	route_id = id
	route_name = display_name


func clear() -> void:
	route_id = "main_to_charlie"
	route_name = "Alpha - Charlie (main line)"
	last_message = ""

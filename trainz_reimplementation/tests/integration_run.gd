extends SceneTree
# Scene smoke test: instantiates the real scenes, runs frames and reports how
# long each scene survived. Run headless; 3D rendering is a dummy driver, so
# this checks script/runtime errors, not pixels.
#
# Run: godot --path . --no-window -s res://tests/integration_run.gd

var phase := 0
var frames := 0
var current_node: Node = null
var report: Array = []


func _init() -> void:
	print("integration: starting")
	_load_next()


func _load_next() -> void:
	if current_node != null:
		current_node.queue_free()
		current_node = null
	match phase:
		0:
			_instantiate("res://scenes/main_menu/MainMenu.tscn", "MainMenu")
		1:
			_instantiate("res://scenes/main_menu/RouteSelect.tscn", "RouteSelect")
		2:
			_instantiate("res://scenes/gameplay/LoadingScreen.tscn", "LoadingScreen")
		3:
			_instantiate("res://scenes/gameplay/Gameplay.tscn", "Gameplay")
		4:
			_instantiate("res://scripts/gameplay/importer_window.gd", "ImporterWindow")
		5:
			_instantiate("res://scripts/gameplay/content_manager.gd", "ContentManager")
		6:
			_instantiate("res://scripts/gameplay/pause_menu.gd", "PauseMenu")
		7:
			print("integration: done")
			for line in report:
				print("  ", line)
			quit(0)
			return
	phase += 1
	frames = 0


func _instantiate(path: String, label: String) -> void:
	var res = load(path)
	if res == null:
		report.append(label + ": FAILED TO LOAD")
		_load_next()
		return
	var node: Node
	if res is PackedScene:
		node = res.instance()
	else:
		node = res.new()
	get_root().add_child(node)
	current_node = node
	report.append(label + ": loaded and added to tree")
	# Gameplay gets extra frames so the physics loop runs several hundred steps.
	frames = -300 if label == "Gameplay" else -30


func _idle(_delta: float) -> bool:
	frames += 1
	if frames >= 0:
		_load_next()
	return false

# Small 3D preview viewport used by the importer and the content manager.
class_name MeshPreview
extends Control

var container: ViewportContainer
var viewport: Viewport
var camera: Camera
var pivot: Spatial
var placeholder: Label
var mesh_root: Spatial
var _rotating := true
var _yaw := 0.6
var _distance := 30.0
var _dragging := false


func _ready() -> void:
	_build()


func _build() -> void:
	container = ViewportContainer.new()
	container.set_anchors_preset(Control.PRESET_WIDE)
	container.stretch = true
	add_child(container)

	viewport = Viewport.new()
	viewport.own_world = true
	viewport.usage = Viewport.USAGE_3D
	viewport.size = Vector2(480, 320)
	viewport.render_target_update_mode = Viewport.UPDATE_ALWAYS
	container.add_child(viewport)

	camera = Camera.new()
	camera.current = true
	camera.fov = 45.0
	viewport.add_child(camera)

	var light := DirectionalLight.new()
	light.rotation_degrees = Vector3(-40, -30, 0)
	light.light_energy = 1.2
	viewport.add_child(light)
	var fill := DirectionalLight.new()
	fill.rotation_degrees = Vector3(25, 150, 0)
	fill.light_energy = 0.35
	viewport.add_child(fill)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.14, 0.16)
	env.ambient_light_color = Color(0.6, 0.65, 0.7)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	viewport.add_child(we)

	pivot = Spatial.new()
	viewport.add_child(pivot)

	placeholder = Label.new()
	placeholder.text = "No preview"
	placeholder.set_anchors_preset(Control.PRESET_WIDE)
	placeholder.align = Label.ALIGN_CENTER
	placeholder.valign = Label.VALIGN_CENTER
	add_child(placeholder)


func show_spatial(spatial: Spatial, info: String = "") -> void:
	clear()
	if spatial == null:
		placeholder.text = "Preview not available"
		placeholder.visible = true
		return
	placeholder.visible = false
	mesh_root = spatial
	pivot.add_child(mesh_root)
	var aabb := _world_aabb(mesh_root)
	var extent: float = max(1.0, max(aabb.size.x, max(aabb.size.y, aabb.size.z)))
	_distance = extent * 1.6 + 4.0
	_yaw = 0.6
	_update_camera()
	if info != "":
		placeholder.text = info


func show_message(text: String) -> void:
	clear()
	placeholder.text = text
	placeholder.visible = true


func clear() -> void:
	if mesh_root != null and is_instance_valid(mesh_root):
		pivot.remove_child(mesh_root)
		mesh_root.free()
	mesh_root = null


func _world_aabb(node: Node) -> AABB:
	var result := AABB()
	var first := true
	for child in node.get_children():
		if child is MeshInstance:
			var mesh_instance := child as MeshInstance
			var box: AABB = mesh_instance.mesh.get_aabb()
			var xform := mesh_instance.transform
			box = xform.xform(box)
			if first:
				result = box
				first = false
			else:
				result = result.merge(box)
		elif child is Spatial:
			var sub := _world_aabb(child)
			if sub.size != Vector3.ZERO:
				if first:
					result = sub
					first = false
				else:
					result = result.merge(sub)
	if first:
		return AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
	return result


func _update_camera() -> void:
	var aabb := _world_aabb(pivot)
	var centre: Vector3 = aabb.position + aabb.size * 0.5
	var pos := centre + Vector3(sin(_yaw) * _distance, _distance * 0.35, cos(_yaw) * _distance)
	camera.look_at_from_position(pos, centre, Vector3.UP)
	var near: float = max(0.05, _distance * 0.01)
	camera.near = near
	camera.far = _distance * 8.0


func _process(dt: float) -> void:
	if mesh_root == null:
		return
	if _rotating and not _dragging:
		_yaw += dt * 0.35
	pivot.rotation.y = _yaw
	_distance = clamp(_distance, 1.0, 500.0)
	_update_camera()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == BUTTON_WHEEL_UP and mb.pressed:
			_distance = max(1.0, _distance * 0.9)
		elif mb.button_index == BUTTON_WHEEL_DOWN and mb.pressed:
			_distance *= 1.1
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.01

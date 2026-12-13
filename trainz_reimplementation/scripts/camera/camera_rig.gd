# Camera rig with driver, external, orbit and free modes.
# All modes move smoothly: the camera interpolates towards the mode's desired
# transform instead of snapping.
class_name CameraRig
extends Spatial

enum Mode { DRIVER, EXTERNAL, ORBIT, FREE }

const MODE_NAMES := ["Driver", "External", "Orbit", "Free"]

var camera: Camera
var train
var mode: int = Mode.EXTERNAL
var zoom := 1.0
var orbit_yaw := 0.0
var orbit_pitch := -0.28
var free_position := Vector3.ZERO
var free_yaw := 0.0
var free_pitch := 0.0
var transition_speed := 4.0
var mouse_sensitivity := 0.25
var _initialised := false
var _look_target := Vector3.ZERO


func _ready() -> void:
	if camera == null:
		camera = Camera.new()
		camera.name = "Camera"
		camera.current = true
		camera.fov = 70.0
		add_child(camera)


func setup(sim) -> void:
	train = sim
	_initialised = false
	if camera == null:
		_ready()
	_snap_to_mode()


func current_mode_name() -> String:
	return MODE_NAMES[mode]


func cycle_mode() -> String:
	mode = (mode + 1) % 4
	if mode == Mode.FREE:
		free_position = camera.global_transform.origin
		var basis := camera.global_transform.basis
		var forward := -basis.z
		free_yaw = atan2(-forward.x, -forward.z)
		free_pitch = asin(clamp(forward.y, -1.0, 1.0))
	return current_mode_name()


func set_mode(new_mode: int) -> void:
	if new_mode < 0 or new_mode > 3:
		return
	mode = new_mode
	if mode == Mode.FREE:
		free_position = camera.global_transform.origin


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == BUTTON_WHEEL_UP and mb.pressed:
			zoom = clamp(zoom - 0.1, 0.35, 4.0)
		elif mb.button_index == BUTTON_WHEEL_DOWN and mb.pressed:
			zoom = clamp(zoom + 0.1, 0.35, 4.0)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mode == Mode.ORBIT and (mm.button_mask & BUTTON_MASK_LEFT) != 0:
			orbit_yaw -= mm.relative.x * mouse_sensitivity * 0.02
			orbit_pitch = clamp(orbit_pitch - mm.relative.y * mouse_sensitivity * 0.02, -1.4, 0.5)
		elif mode == Mode.FREE and (mm.button_mask & BUTTON_MASK_LEFT) != 0:
			free_yaw -= mm.relative.x * mouse_sensitivity * 0.002
			free_pitch = clamp(free_pitch - mm.relative.y * mouse_sensitivity * 0.002, -1.4, 1.4)


func _process(dt: float) -> void:
	if camera == null:
		return
	if not _initialised and train != null:
		_snap_to_mode()
		_initialised = true
	var desired := _desired_transform()
	if mode == Mode.FREE:
		var basis := Basis(Vector3.UP, free_yaw) * Basis(Vector3.RIGHT, free_pitch)
		camera.global_transform = Transform(basis, free_position)
		return
	var weight: float = clamp(dt * transition_speed, 0.0, 1.0)
	var current := camera.global_transform
	var new_origin: Vector3 = current.origin.linear_interpolate(desired.origin, weight)
	var new_basis: Basis = _slerp_basis(current.basis, desired.basis, weight)
	camera.global_transform = Transform(new_basis, new_origin)


func _snap_to_mode() -> void:
	if train == null:
		return
	camera.global_transform = _desired_transform()


func _desired_transform() -> Transform:
	if train == null or train.vehicles.size() == 0:
		return Transform(Basis(), Vector3(0, 10, 20))
	if mode == Mode.DRIVER:
		return _driver_transform()
	elif mode == Mode.EXTERNAL:
		return _external_transform()
	elif mode == Mode.ORBIT:
		return _orbit_transform()
	return camera.global_transform


func _driver_transform() -> Transform:
	var t = train.vehicle_transform(0)
	var basis: Basis = t["basis"]
	var origin: Vector3 = t["origin"]
	# Cab position: a little behind the leading cab, above the frame.
	var local := Vector3(0.0, 3.6, 1.2)
	return Transform(basis, origin + basis.xform(local))


func _external_transform() -> Transform:
	var front = train.vehicle_transform(0)
	var front_basis: Basis = front["basis"]
	var front_origin: Vector3 = front["origin"]
	var back = train.vehicle_transform(train.vehicles.size() - 1)
	var back_origin: Vector3 = back["origin"]
	var forward: Vector3 = -front_basis.z
	var up: Vector3 = front_basis.y
	var distance = (22.0 + train.consist_length() * 0.15) * zoom
	var pos: Vector3 = front_origin - forward * distance + up * (7.0 * zoom)
	_look_target = (front_origin + back_origin) * 0.5 + up * 2.0
	var basis := _look_at_basis(pos, _look_target, up)
	return Transform(basis, pos)


func _orbit_transform() -> Transform:
	var front = train.vehicle_transform(0)
	var back = train.vehicle_transform(train.vehicles.size() - 1)
	var centre: Vector3 = (front["origin"] + back["origin"]) * 0.5
	var radius = (24.0 + train.consist_length() * 0.2) * zoom
	var offset = Vector3(cos(orbit_yaw) * cos(orbit_pitch), -sin(orbit_pitch) + 0.35, sin(orbit_yaw) * cos(orbit_pitch)) * radius
	var pos: Vector3 = centre + offset
	var basis := _look_at_basis(pos, centre + Vector3.UP * 2.0, Vector3.UP)
	return Transform(basis, pos)


func _look_at_basis(from: Vector3, to: Vector3, up: Vector3) -> Basis:
	var forward := (from - to).normalized()
	var right := up.cross(forward).normalized()
	if right.length() < 0.01:
		right = Vector3.RIGHT
	var real_up := forward.cross(right).normalized()
	return Basis(right, real_up, forward)


func _slerp_basis(from: Basis, to: Basis, weight: float) -> Basis:
	var q_from := Quat(from)
	var q_to := Quat(to)
	return Basis(q_from.slerp(q_to, weight))


func move_free(dt: float) -> void:
	if mode != Mode.FREE:
		return
	var speed := 30.0 * dt
	var basis := Basis(Vector3.UP, free_yaw)
	var move := Vector3.ZERO
	if Input.is_action_pressed("throttle_up"):
		move += -basis.z
	if Input.is_action_pressed("throttle_down"):
		move += basis.z
	if Input.is_action_pressed("look_left"):
		move += -basis.x
	if Input.is_action_pressed("look_right"):
		move += basis.x
	free_position += move * speed

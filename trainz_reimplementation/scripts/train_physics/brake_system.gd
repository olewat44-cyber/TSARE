# Pneumatic (Westinghouse-style) brake pipeline model.
#
# The driver handle sets a target brake pipe pressure. The pipe pressure moves
# towards it with a limited rate, and each vehicle reduces its own pipe by a
# small propagation delay. Brake cylinders apply in proportion to the drop of
# pipe pressure below the release pressure. Emergency braking vents the pipe
# quickly and applies full cylinder pressure.
class_name BrakeSystem
extends Reference

const RELEASE_KPA := 500.0
const MAIN_RESERVOIR_KPA := 800.0
const FULL_SERVICE_DROP_KPA := 420.0
const EMERGENCY_DROP_KPA := 500.0

var train_brake := 0.0        # 0 = release, 1 = full service
var emergency := false
var pipe_propagation_mps := 260.0
var pipe_fill_rate_kpa_s := 45.0
var pipe_vent_rate_kpa_s := 90.0
var emergency_vent_rate_kpa_s := 400.0
var propagation_enabled := true

var vehicles: Array = []
var pipe_values := PoolRealArray()
var cylinders := PoolRealArray()


func setup(train_vehicles: Array) -> void:
	vehicles = train_vehicles
	pipe_values.resize(vehicles.size())
	cylinders.resize(vehicles.size())
	reset()


func reset() -> void:
	train_brake = 0.0
	emergency = false
	for i in range(pipe_values.size()):
		pipe_values[i] = RELEASE_KPA
		cylinders[i] = 0.0


func set_train_brake(value: float) -> void:
	train_brake = clamp(value, 0.0, 1.0)
	if train_brake < 0.999:
		emergency = false


func set_emergency(active: bool) -> void:
	emergency = active


func target_pipe() -> float:
	if emergency:
		return RELEASE_KPA - EMERGENCY_DROP_KPA
	return RELEASE_KPA - FULL_SERVICE_DROP_KPA * train_brake


# dt in seconds. Returns the per-vehicle brake cylinder fill (0..1).
func update(dt: float, metre_along: Array) -> void:
	var target := target_pipe()
	var rate := pipe_fill_rate_kpa_s
	if target < RELEASE_KPA - 1.0:
		rate = pipe_vent_rate_kpa_s
	if emergency:
		rate = emergency_vent_rate_kpa_s
	# The pipe at the locomotive follows the handle first.
	var head := pipe_values[0]
	var step := rate * dt
	if head < target:
		head = min(target, head + step)
	else:
		head = max(target, head - step)
	pipe_values[0] = head

	# Propagation to the rest of the train: a drop travels backwards.
	for i in range(1, pipe_values.size()):
		var upstream := pipe_values[i - 1]
		var current := pipe_values[i]
		if propagation_enabled and vehicles.size() > 1:
			var spacing: float = max(3.0, float(vehicles[i - 1].length_m) * 0.5 + float(vehicles[i].length_m) * 0.5)
			var travel := max(0.01, pipe_propagation_mps * dt / spacing)   # fraction of gap
			var new_value := current + (upstream - current) * clamp(travel, 0.0, 1.0)
			# A venting pipe must fall at least at the vehicle's own rate.
			if upstream < current:
				new_value = min(new_value, current)
			pipe_values[i] = new_value
		else:
			pipe_values[i] = upstream

	for i in range(vehicles.size()):
		var vehicle = vehicles[i]
		var drop: float = RELEASE_KPA - pipe_values[i]
		var fill: float = clamp(drop / (RELEASE_KPA - 0.0), 0.0, 1.0)
		if emergency and pipe_values[i] < 120.0:
			fill = 1.0
		cylinders[i] = fill
		vehicle.brake_pipe_kpa = pipe_values[i]
		vehicle.brake_cylinder = fill


func average_pipe() -> float:
	if pipe_values.size() == 0:
		return RELEASE_KPA
	var sum := 0.0
	for p in pipe_values:
		sum += p
	return sum / pipe_values.size()


func status_text() -> String:
	var state := "RELEASED"
	if emergency:
		state = "EMERGENCY"
	elif train_brake > 0.99:
		state = "FULL SERVICE"
	elif train_brake > 0.02:
		state = "SERVICE"
	return state

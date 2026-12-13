# Longitudinal train simulation.
#
# Each vehicle is a point mass on the route with its own velocity. Couplers
# apply spring-damper forces, traction acts on driven vehicles, brakes act per
# vehicle through the pneumatic pipeline, and gradient/curve resistance come
# from the route geometry. No animation is used to move the train.
class_name TrainSimulation
extends Reference

const GRAVITY := 9.81
const BrakeSystemScript := preload("res://scripts/train_physics/brake_system.gd")
const CouplerScript := preload("res://scripts/train_physics/coupler.gd")

var vehicles: Array = []
var couplers: Array = []
var brakes = null
var route = null                    # TrackPath
var time := 0.0
var distance_travelled := 0.0
var emergency := false
var wheelslip := 0.0
var last_acceleration := 0.0
var last_tractive_effort := 0.0
var last_brake_force := 0.0
var last_resistance := 0.0
var last_grade_force := 0.0
var coupler_forces := PoolRealArray()


func setup(path, formation: Array) -> void:
	route = path
	vehicles = formation
	brakes = BrakeSystemScript.new()
	brakes.setup(vehicles)
	couplers = []
	for i in range(vehicles.size() - 1):
		couplers.append(CouplerScript.new())
	place_at_start()
	reset_state()


func place_at_start() -> void:
	# The first vehicle is the front of the train.
	var centre := float(vehicles[0].length_m) * 0.5
	for i in range(vehicles.size()):
		if i > 0:
			centre += float(vehicles[i - 1].length_m) * 0.5 + float(vehicles[i].length_m) * 0.5
		vehicles[i].s = centre
		vehicles[i].v = 0.0


func reset_state() -> void:
	time = 0.0
	distance_travelled = 0.0
	emergency = false
	wheelslip = 0.0
	if brakes != null:
		brakes.reset()
	for v in vehicles:
		v.v = 0.0
		v.wheel_slip = 0.0


func set_train_brake(value: float) -> void:
	if brakes != null:
		brakes.set_train_brake(value)
		if value < 0.99:
			emergency = false


func set_emergency(active: bool) -> void:
	emergency = active
	if brakes != null:
		brakes.set_emergency(active)


func speed() -> float:
	if vehicles.size() == 0:
		return 0.0
	return float(vehicles[0].v)


func consist_length() -> float:
	var total := 0.0
	for v in vehicles:
		total += v.length_m
	return total


func total_mass_kg() -> float:
	var m := 0.0
	for v in vehicles:
		m += v.mass_kg
	return m


func total_mass_tonnes() -> float:
	return total_mass_kg() / 1000.0


# controls: {throttle 0..1, reverser -1..1, tractive_scale 0..1,
#            dynamic_brake 0..1, independent_brake 0..1}
func simulate(dt: float, controls: Dictionary) -> void:
	if route == null or vehicles.size() == 0:
		return
	var throttle: float = clamp(float(controls.get("throttle", 0.0)), 0.0, 1.0)
	var reverser: float = clamp(float(controls.get("reverser", 0.0)), -1.0, 1.0)
	var tractive_scale: float = clamp(float(controls.get("tractive_scale", 1.0)), 0.0, 1.0)
	var dynamic_brake: float = clamp(float(controls.get("dynamic_brake", 0.0)), 0.0, 1.0)
	var independent: float = clamp(float(controls.get("independent_brake", 0.0)), 0.0, 1.0)

	brakes.update(dt, [])

	var total_traction := 0.0
	var total_brake := 0.0
	var total_resistance := 0.0
	var total_grade := 0.0
	var dt_steps := 1
	if dt > 0.05:
		dt_steps = int(ceil(dt / 0.05))
	var step := dt / dt_steps
	for _step in range(dt_steps):
		time += step
		_substep(step, throttle, reverser, tractive_scale, dynamic_brake, independent)
		total_traction += last_tractive_effort
		total_brake += last_brake_force
		total_resistance += last_resistance
		total_grade += last_grade_force

	var count := float(max(1, dt_steps))
	last_tractive_effort = total_traction / count
	last_brake_force = total_brake / count
	last_resistance = total_resistance / count
	last_grade_force = total_grade / count


func _substep(dt: float, throttle: float, reverser: float, tractive_scale: float,
		dynamic_brake: float, independent: float) -> void:
	var n := vehicles.size()
	var accel := PoolRealArray()
	accel.resize(n)
	var traction_total := 0.0
	var brake_total := 0.0
	var resist_total := 0.0
	var grade_total := 0.0
	wheelslip = 0.0

	for i in range(n):
		var vh = vehicles[i]
		var sample = route.sample_at(vh.s)
		var grade: float = sample["grade"]
		var curve: float = sample["curve_deg"]
		var res: float = vh.running_resistance(vh.v) + vh.curve_resistance(curve, vh.v)
		var grade_f: float = vh.grade_force(grade)
		var force := -res + grade_f
		resist_total += res
		grade_total += grade_f

		if vh.has_traction:
			var direction: float = sign(reverser)
			var effort := 0.0
			if direction != 0.0:
				var speed := abs(vh.v)
				var max_force: float = vh.max_tractive_force_n * tractive_scale
				var power_force: float = vh.power_w * 0.85 / max(speed, 1.2)
				effort = min(max_force, power_force * (1.0 if speed > 0.5 else 1.0))
				effort *= throttle
				var limit: float = vh.max_adhesive_force()
				if effort > limit:
					wheelslip = max(wheelslip, (effort - limit) / max(1.0, limit))
					effort = limit
				effort *= direction
			force += effort
			traction_total += effort

			# Independent (locomotive) brake and dynamic brake.
			var indep_force: float = independent * vh.max_brake_force_n
			var dyn_force: float = dynamic_brake * vh.dynamic_brake_force_n
			if abs(vh.v) < 0.05:
				dyn_force = 0.0
			var loco_brake: float = indep_force + dyn_force
			if loco_brake > 0.0:
				force -= loco_brake * sign(vh.v if abs(vh.v) > 0.001 else 1.0)
				brake_total += loco_brake

		var cylinder: float = vh.brake_cylinder
		var brake_force: float = cylinder * vh.max_brake_force_n
		if emergency:
			brake_force = vh.max_brake_force_n
		if vh.handbrake:
			brake_force = max(brake_force, vh.max_brake_force_n * 0.6)
		if brake_force > 0.0:
			var direction_v: float = sign(vh.v)
			if abs(vh.v) < 0.03:
				direction_v = 0.0
			force -= brake_force * direction_v
			brake_total += brake_force
		accel[i] = force / vh.mass_kg

	coupler_forces.resize(couplers.size())
	for i in range(couplers.size()):
		var f: float = couplers[i].update(dt, vehicles[i], vehicles[i + 1])
		coupler_forces[i] = f
		accel[i] += f / vehicles[i].mass_kg
		accel[i + 1] -= f / vehicles[i + 1].mass_kg

	last_tractive_effort = traction_total
	last_brake_force = brake_total
	last_resistance = resist_total
	last_grade_force = grade_total

	# Semi-implicit Euler, with static friction stopping creep.
	for i in range(n):
		var vh = vehicles[i]
		var a: float = accel[i]
		var old_speed: float = vh.v
		vh.v += a * dt
		if abs(vh.v) < 0.02 and abs(a) < 0.25 and not vh.has_traction:
			vh.v = 0.0
		if abs(vh.v) < 0.02 and abs(a) < 0.06:
			vh.v = 0.0
		var ds: float = vh.v * dt
		vh.s = clamp(vh.s + ds, 0.5, route.total_length() - 0.5)
		vh.update_wheels(dt, ds)
		if abs(vh.v) > 0.05:
			distance_travelled += abs(ds) / n
		last_acceleration = (vh.v - old_speed) / dt

	if n > 0:
		vehicles[0].coupler_force_n = coupler_forces[0] if coupler_forces.size() > 0 else 0.0


func train_interval() -> Dictionary:
	if vehicles.size() == 0:
		return {"front": 0.0, "rear": 0.0}
	var front := -1e9
	var rear := 1e9
	for i in range(vehicles.size()):
		var centre: float = vehicles[i].s
		var half: float = vehicles[i].length_m * 0.5
		front = max(front, centre + half)
		rear = min(rear, centre - half)
	return {"front": front, "rear": rear}


func vehicle_transform(i: int) -> Dictionary:
	if route == null or i < 0 or i >= vehicles.size():
		return {"origin": Vector3.ZERO, "basis": Basis()}
	var vh = vehicles[i]
	return route.transform_at(vh.s)

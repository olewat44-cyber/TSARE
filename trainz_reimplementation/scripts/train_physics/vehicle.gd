# One vehicle in a train consist (locomotive, coach or wagon).
# All units are SI: metres, kilograms, newtons, watts.
class_name TrainVehicle
extends Reference

var name := "vehicle"
var kind := "wagon"           # locomotive | coach | wagon
var mass_kg := 40000.0
var length_m := 20.0

# Traction (locomotives only).
var has_traction := false
var max_tractive_force_n := 200000.0
var power_w := 1250000.0
var max_speed_mps := 33.0
var adhesion := 0.30
var driven_axle_ratio := 1.0
var dynamic_brake_force_n := 0.0

# Braking and running resistance.
var max_brake_force_n := 120000.0
var rolling_a := 800.0        # constant resistance, N
var rolling_b := 15.0         # per m/s, N/(m/s)
var rolling_c := 1.8          # per (m/s)^2, N/(m/s)^2
var curve_resistance_factor := 0.0004
var handbrake := false

# Wheel/bogie representation.
var wheel_radius_m := 0.5
var bogie_spacing_m := 12.0
var bogie_count := 2
var wheel_rotation_rad := 0.0
var wheel_slip := 0.0

# State.
var s := 0.0                 # distance of the vehicle centre along the route
var v := 0.0                 # m/s, positive in the route direction
var brake_pipe_kpa := 500.0
var brake_cylinder := 0.0
var coupler_force_n := 0.0


func configure(data: Dictionary) -> void:
	for key in data.keys():
		if key in self:
			set(key, data[key])


func grade_force(grade: float) -> float:
	# grade = rise / run (0.01 = 1%). Downhill returns a positive force.
	if grade == 0.0:
		return 0.0
	return -mass_kg * 9.81 * sin(atan(grade))


func running_resistance(velocity: float) -> float:
	var speed := abs(velocity)
	return rolling_a + rolling_b * speed + rolling_c * speed * speed


func curve_resistance(degree: float, velocity: float) -> float:
	if degree <= 0.0:
		return 0.0
	return curve_resistance_factor * mass_kg * 9.81 * degree * (abs(velocity) / 10.0)


func max_adhesive_force() -> float:
	return adhesion * mass_kg * 9.81 * clamp(driven_axle_ratio, 0.0, 1.0)


func update_wheels(dt: float, distance_delta: float) -> void:
	if is_zero_approx(wheel_radius_m):
		return
	wheel_rotation_rad = fmod(wheel_rotation_rad + distance_delta / wheel_radius_m, TAU)


func mass_tonnes() -> float:
	return mass_kg / 1000.0

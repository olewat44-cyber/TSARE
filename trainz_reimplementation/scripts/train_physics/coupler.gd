# Spring-damper coupler with a little slack between two vehicles.
# This gives the classic "slack run-in" feel and keeps the consist together
# without hard-linking every car.
class_name Coupler
extends Reference

var stiffness_n_per_m := 2.4e6
var damping_ns_per_m := 9.0e4
var slack_m := 0.035
var max_force_n := 2.5e6
var broken := false

var force := 0.0
var stretch := 0.0


func update(dt: float, front, rear) -> float:
	var rest: float = (float(front.length_m) + float(rear.length_m)) * 0.5
	var gap: float = (rear.s - front.s) - rest
	stretch = gap
	var relative_velocity: float = rear.v - front.v
	if abs(gap) <= slack_m:
		# Free slack: only damping acts inside the dead band.
		force = -damping_ns_per_m * relative_velocity * 0.25
	else:
		var spring: float = stiffness_n_per_m * (gap - sign(gap) * slack_m)
		if gap < 0.0:
			# Buffers: hard compression.
			spring = stiffness_n_per_m * (gap + slack_m)
		force = spring + damping_ns_per_m * relative_velocity
	force = clamp(force, -max_force_n, max_force_n)
	return force

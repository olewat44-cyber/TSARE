# Modular AI train driver.
#
# States: CRUISE, BRAKE_FOR_STOP, DWELL, BRAKE_FOR_SIGNAL, HOLD, FINISHED.
# The driver obeys speed restrictions, stops at stations, respects signals and
# keeps a safe distance behind an occupied block.
class_name AIDriver
extends Reference

const CRUISE := 0
const BRAKE_FOR_STOP := 1
const DWELL := 2
const BRAKE_FOR_SIGNAL := 3
const HOLD := 4
const FINISHED := 5

var train
var route = null
var stops: Array = []             # [{name, distance}]
var stop_index := 0
var max_speed_mps := 22.0
var service_decel := 0.40         # m/s^2 used for the braking curve
var station_accel := 0.4
var state := CRUISE
var dwell_remaining := 0.0
var target_speed := 0.0
var last_action := "Ready"
var destination := ""
var enabled := true
var stop_tolerance := 4.0
var lookahead_signals: Array = []


func setup(sim, path, station_stops: Array, destination_name: String) -> void:
	train = sim
	route = path
	stops = station_stops
	destination = destination_name
	stop_index = 0
	state = CRUISE
	target_speed = 0.0
	last_action = "Departing"


func distance_to_next_stop() -> float:
	if stop_index >= stops.size():
		return 1e9
	var stop: Dictionary = stops[stop_index]
	return float(stop["distance"]) - _front_distance()


func _front_distance() -> float:
	return train.vehicle_transform(0)["sample"]["distance"] if train.vehicles.size() > 0 else 0.0


func next_stop_name() -> String:
	if stop_index < stops.size():
		return String(stops[stop_index]["name"])
	return destination


# signals: array of TrackSignal, sorted by distance.
# occupancy_ahead: {"distance": float, "speed": float} for the train in front, or {}
func update(dt: float, signals: Array, occupancy_ahead: Dictionary) -> Dictionary:
	var controls := {
		"throttle": 0.0,
		"reverser": 1.0,
		"tractive_scale": 1.0,
		"dynamic_brake": 0.0,
		"independent_brake": 0.0
	}
	if train == null or not enabled:
		controls["independent_brake"] = 1.0
		return controls

	var front := _front_distance()
	var speed = abs(train.speed())
	var to_stop := distance_to_next_stop()

	# Station dwell handling.
	if state == DWELL:
		dwell_remaining -= dt
		train.set_train_brake(1.0)
		last_action = "At " + next_stop_name()
		controls["independent_brake"] = 1.0
		if dwell_remaining <= 0.0:
			stop_index += 1
			state = CRUISE
			last_action = "Departing"
		return controls

	# Stop when the route ends.
	if front >= route.total_length() - 12.0 and speed < 0.3:
		state = FINISHED
		last_action = "Service complete"
		train.set_train_brake(1.0)
		controls["independent_brake"] = 1.0
		return controls

	# What limits us now?
	var limit := max_speed_mps
	var reason := "cruise"
	var brake_for_stop := -1.0
	var near_stop := false

	# Signals: brake before a red aspect.
	for sig in signals:
		var distance_to_signal: float = float(sig.distance) - front
		if distance_to_signal > 0.0 and distance_to_signal < 500.0:
			if sig.aspect == 0:  # TrackSignal.RED
				limit = min(limit, _speed_for_stop(distance_to_signal - 10.0))
				reason = "signal " + String(sig.name)
			elif sig.aspect == 1:  # TrackSignal.YELLOW
				limit = min(limit, 12.0)
				if reason == "cruise":
					reason = "caution"

	# Station stop.
	if to_stop > -1.0 and to_stop < 900.0:
		var stop_speed := _speed_for_stop(max(0.0, to_stop - complexity_margin()))
		near_stop = true
		limit = min(limit, stop_speed)
		if to_stop < 260.0:
			reason = "station " + next_stop_name()
			brake_for_stop = to_stop

	# Train ahead: never close the gap.
	if not occupancy_ahead.empty():
		var gap: float = float(occupancy_ahead.get("distance", 1e9))
		if gap < 400.0:
			limit = min(limit, _speed_for_stop(max(0.0, gap - 60.0)))
			reason = "train ahead"

	target_speed = max(0.0, limit)

	# Overshot the stop board by a long way: continue to the next stop.
	if near_stop and brake_for_stop < -25.0:
		stop_index += 1
		state = CRUISE
		last_action = "Departing"
		return controls

	# Final approach: brake hard and stop at the board.
	if near_stop and to_stop < 12.0 and to_stop >= -25.0:
		train.set_train_brake(0.35)
		controls["throttle"] = 0.0
		controls["dynamic_brake"] = 0.5
		controls["independent_brake"] = 0.4
		last_action = "Stopping at " + next_stop_name()
		if speed <= 0.5:
			state = DWELL
			dwell_remaining = 14.0
			train.set_train_brake(1.0)
			controls["independent_brake"] = 1.0
			last_action = "Stopped at " + next_stop_name()
		return controls

	# Creep the final metres so the train stops at the board.
	if near_stop and brake_for_stop >= 0.0 and speed < 0.9 and to_stop > 12.0:
		train.set_train_brake(0.0)
		controls["throttle"] = 0.14
		controls["dynamic_brake"] = 0.0
		controls["independent_brake"] = 0.0
		last_action = "Creeping to " + next_stop_name()
		return controls

	# Station stop condition (a small overshoot still counts as stopped).
	if near_stop and brake_for_stop >= -25.0 and brake_for_stop <= stop_tolerance and speed <= 0.5:
		state = DWELL
		dwell_remaining = 14.0
		train.set_train_brake(1.0)
		controls["independent_brake"] = 1.0
		last_action = "Stopped at " + next_stop_name()
		return controls

	# Speed controller.
	var speed_error = target_speed - speed
	if speed < 0.15 and target_speed < 0.3:
		train.set_train_brake(1.0)
		controls["independent_brake"] = 0.3
		last_action = "Holding (" + reason + ")"
		state = HOLD
		return controls

	if speed_error > 0.6:
		var throttle: float = clamp(speed_error / 6.0, 0.15, 1.0)
		train.set_train_brake(0.0)
		controls["throttle"] = throttle
		controls["dynamic_brake"] = 0.0
		last_action = "Accelerating (" + reason + ")"
		state = CRUISE if reason == "cruise" else state
	elif speed_error > -0.4:
		train.set_train_brake(0.0)
		controls["throttle"] = clamp(0.15 + speed_error * 0.05, 0.0, 0.3)
		last_action = "Cruising at " + str(int(target_speed * 3.6)) + " km/h"
	else:
		var brake_amount: float = clamp(-speed_error / 4.0, 0.15, 1.0)
		var dynamic: float = clamp(brake_amount * 0.7, 0.0, 1.0)
		controls["throttle"] = 0.0
		controls["dynamic_brake"] = dynamic
		train.set_train_brake(clamp(brake_amount * 0.55, 0.0, 0.9))
		last_action = "Braking (" + reason + ")"
		state = BRAKE_FOR_STOP if brake_for_stop >= 0.0 else BRAKE_FOR_SIGNAL
	return controls


func complexity_margin() -> float:
	return 12.0


func _speed_for_stop(distance: float) -> float:
	if distance <= 0.0:
		return 0.0
	return sqrt(2.0 * service_decel * distance)


func state_name() -> String:
	match state:
		CRUISE:
			return "CRUISE"
		BRAKE_FOR_STOP:
			return "STOPPING"
		DWELL:
			return "DWELL"
		BRAKE_FOR_SIGNAL:
			return "SIGNAL"
		HOLD:
			return "HOLD"
		FINISHED:
			return "FINISHED"
		_:
			return "?"

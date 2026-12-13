# A station stop on the route.
class_name Station
extends Reference

var name := "Station"
var distance := 0.0        # distance of the stop board along the route
var platform_length := 120.0
var stop_tolerance := 6.0
var served := false
var dwell_time := 20.0


func contains(distance_along: float) -> bool:
	return abs(distance_along - distance) <= platform_length * 0.5


func at_stop(distance_along: float) -> bool:
	return abs(distance_along - distance) <= stop_tolerance

# Three-aspect railway signal driven by block occupancy.
#   green  = block ahead clear
#   yellow = next signal is at danger (caution)
#   red    = block ahead occupied
# A route (path) can also hold the signal at danger while points are moved.
class_name TrackSignal
extends Reference

const RED := 0
const YELLOW := 1
const GREEN := 2
const DARK := 3

var name := "Signal"
var distance := 0.0
var block_start := 0.0
var block_end := 0.0
var next_signal = null
var held_at_danger := false
var aspect := GREEN
var occupied := false
var passed := false


func update(train_intervals: Array) -> int:
	occupied = false
	for interval in train_intervals:
		var rear: float = interval["rear"]
		var front: float = interval["front"]
		if front >= block_start and rear <= block_end:
			occupied = true
			break
	if held_at_danger or occupied:
		aspect = RED
	elif next_signal != null and next_signal.aspect == RED:
		aspect = YELLOW
	else:
		aspect = GREEN
	return aspect


func aspect_text() -> String:
	match aspect:
		RED:
			return "STOP"
		YELLOW:
			return "CAUTION"
		GREEN:
			return "CLEAR"
		_:
			return "DARK"


func aspect_color() -> Color:
	match aspect:
		RED:
			return Color(0.9, 0.1, 0.1)
		YELLOW:
			return Color(0.95, 0.75, 0.1)
		GREEN:
			return Color(0.2, 0.9, 0.3)
		_:
			return Color(0.2, 0.2, 0.2)

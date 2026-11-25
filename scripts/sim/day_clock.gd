class_name DayClock
extends Node
## A session clock driven by the caller's simulation delta.

signal day_changed(day: int)
## Emitted once the current day and its elapsed fraction have both been updated.
signal time_changed()
## Delivers each slice before the next day begins so listeners can finish that day.
signal time_advanced(seconds: float, seconds_per_day: float)

const DEFAULT_DAY_LENGTH: float = 300.0

@export_range(0.01, 600.0, 0.01, "or_greater", "suffix:s") var day_length: float = DEFAULT_DAY_LENGTH:
	set(seconds):
		if seconds > 0.0 and is_finite(seconds):
			day_length = seconds

var current_day: int = 1
var day_time: float:
	get:
		return _elapsed / day_length

var _elapsed: float = 0.0


func advance(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	var remaining: float = _elapsed + delta
	while remaining >= day_length:
		time_advanced.emit(maxf(0.0, day_length - _elapsed), day_length)
		remaining -= day_length
		_elapsed = 0.0
		current_day += 1
		day_changed.emit(current_day)
	if remaining > _elapsed:
		time_advanced.emit(remaining - _elapsed, day_length)
	_elapsed = remaining
	time_changed.emit()

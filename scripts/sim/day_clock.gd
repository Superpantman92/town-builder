class_name DayClock
extends Node
## A session clock driven by the caller's simulation delta.

signal day_changed(day: int)

@export_range(0.01, 600.0, 0.01, "or_greater", "suffix:s") var day_length: float = 300.0:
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
		remaining -= day_length
		_elapsed = 0.0
		current_day += 1
		day_changed.emit(current_day)
	_elapsed = remaining

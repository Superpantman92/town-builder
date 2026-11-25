class_name RaidDirector
extends RefCounted
## Schedules one raid per eligible day from the session clock.

signal warning_started(day: int)
signal raid_started(day: int, size: int, spawn_index: int)

const FIRST_RAID_DAY: int = 3
const WARNING_SECONDS: float = 15.0
const DEFAULT_SIZE_CAP: int = 6
const SPAWN_POINT_COUNT: int = 3

var size_cap: int = DEFAULT_SIZE_CAP
var raid_second: float = 0.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _enabled: bool
var _first_day: int = FIRST_RAID_DAY
var _first_warning_second: float = 0.0
var _scheduled_day: int = FIRST_RAID_DAY - 1
var _spawn_index: int
var _warned: bool
var _started: bool


func _init(enabled: bool = true) -> void:
	_enabled = enabled


func enable(day: int, day_seconds: float, day_length: float) -> void:
	if _enabled:
		return
	_enabled = true
	_first_day = maxi(day, FIRST_RAID_DAY)
	if day >= FIRST_RAID_DAY:
		var warning_length: float = minf(WARNING_SECONDS, 0.8 * day_length)
		if day_seconds + warning_length > 0.8 * day_length:
			_first_day += 1
		else:
			_first_warning_second = day_seconds
	_scheduled_day = _first_day - 1


func set_seed(value: int) -> void:
	_rng.seed = value


## day_seconds is elapsed time in the current day. A long tick can cross
## either threshold or a day boundary, so process each crossed day in order.
func advance(day: int, day_seconds: float, day_length: float) -> void:
	if not _enabled or day < _first_day or day < _scheduled_day:
		return
	while _scheduled_day < day:
		if _scheduled_day >= _first_day:
			_emit_due_events(day_length)
		_scheduled_day += 1
		# Leave time for the full warning whenever the configured day allows it.
		var earliest: float = minf(maxf(0.2 * day_length, WARNING_SECONDS), 0.8 * day_length)
		if _scheduled_day == _first_day:
			earliest = minf(maxf(earliest, _first_warning_second + WARNING_SECONDS), 0.8 * day_length)
		raid_second = _rng.randf_range(earliest, 0.8 * day_length)
		_spawn_index = _rng.randi_range(0, SPAWN_POINT_COUNT - 1)
		_warned = false
		_started = false
	_emit_due_events(day_seconds)


func _emit_due_events(day_seconds: float) -> void:
	if not _warned and day_seconds >= maxf(0.0, raid_second - WARNING_SECONDS):
		_warned = true
		warning_started.emit(_scheduled_day)
	if not _started and day_seconds >= raid_second:
		_started = true
		var size: int = mini(2 + _scheduled_day - FIRST_RAID_DAY, size_cap)
		raid_started.emit(_scheduled_day, size, _spawn_index)

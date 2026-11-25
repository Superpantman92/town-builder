extends GutTest

const DAY_SECONDS: float = 300.0
const SEED: int = 1980

var director: RaidDirector


func before_each() -> void:
	director = RaidDirector.new()
	director.set_seed(SEED)
	watch_signals(director)


func test_days_one_and_two_are_peaceful_then_one_raid_per_day_at_the_capped_size() -> void:
	for day: int in [1, 2]:
		director.advance(day, DAY_SECONDS, DAY_SECONDS)
	assert_signal_not_emitted(director, "warning_started")
	assert_signal_not_emitted(director, "raid_started")

	var sizes: Array[int] = [2, 3, 4, 5, 6, 6, 6]
	for i: int in range(sizes.size()):
		var day: int = i + 3
		director.advance(day, DAY_SECONDS, DAY_SECONDS)
		director.advance(day, DAY_SECONDS, DAY_SECONDS)
		assert_signal_emit_count(director, "warning_started", i + 1)
		assert_signal_emit_count(director, "raid_started", i + 1)
		var raid: Array = get_signal_parameters(director, "raid_started", i)
		assert_eq(raid[0], day)
		assert_eq(raid[1], sizes[i])
		assert_between(int(raid[2]), 0, 2)
		assert_between(director.raid_second, 0.2 * DAY_SECONDS, 0.8 * DAY_SECONDS)


func test_seed_repeats_and_warning_precedes_the_raid_by_fifteen_seconds() -> void:
	var other: RaidDirector = RaidDirector.new()
	other.set_seed(SEED)
	watch_signals(other)
	director.advance(3, 0.0, DAY_SECONDS)
	other.advance(3, DAY_SECONDS, DAY_SECONDS)
	assert_eq(director.raid_second, other.raid_second)

	var warning_second: float = director.raid_second - 15.0
	director.advance(3, warning_second - 0.01, DAY_SECONDS)
	assert_signal_not_emitted(director, "warning_started")
	director.advance(3, warning_second, DAY_SECONDS)
	assert_signal_emitted_with_parameters(director, "warning_started", [3])
	director.advance(3, director.raid_second - 0.01, DAY_SECONDS)
	assert_signal_not_emitted(director, "raid_started")
	director.advance(3, director.raid_second, DAY_SECONDS)
	assert_signal_emitted_with_parameters(director, "raid_started",
		get_signal_parameters(other, "raid_started"))


func test_a_tick_crossing_days_keeps_each_warning_and_raid() -> void:
	var events: Array[String] = []
	director.warning_started.connect(func(day: int) -> void: events.append("warning %d" % day))
	director.raid_started.connect(func(day: int, _size: int, _point: int) -> void:
		events.append("raid %d" % day))
	director.advance(6, 0.0, DAY_SECONDS)
	assert_eq(events, ["warning 3", "raid 3", "warning 4", "raid 4", "warning 5", "raid 5"])


func test_defence_unlock_after_the_raid_window_starts_the_next_days_schedule() -> void:
	var locked: RaidDirector = RaidDirector.new(false)
	locked.set_seed(SEED)
	watch_signals(locked)
	locked.advance(6, DAY_SECONDS * 0.9, DAY_SECONDS)
	assert_eq(locked.raid_second, 0.0)
	locked.enable(6, DAY_SECONDS * 0.9, DAY_SECONDS)
	locked.advance(6, DAY_SECONDS, DAY_SECONDS)
	assert_signal_not_emitted(locked, "warning_started")
	assert_signal_not_emitted(locked, "raid_started")
	locked.advance(7, DAY_SECONDS, DAY_SECONDS)
	assert_signal_emitted_with_parameters(locked, "warning_started", [7])
	assert_signal_emit_count(locked, "raid_started", 1)

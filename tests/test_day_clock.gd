extends GutTest

var clock: DayClock


func before_each() -> void:
	clock = DayClock.new()
	autofree(clock)
	watch_signals(clock)


func test_starts_at_the_beginning_of_day_one() -> void:
	assert_eq(clock.current_day, 1)
	assert_eq(clock.day_length, 300.0)
	assert_eq(clock.day_time, 0.0)
	assert_signal_not_emitted(clock, "day_changed")


func test_advancing_past_one_day_keeps_the_remainder_and_emits_day_two() -> void:
	clock.advance(150.0)
	assert_eq(clock.current_day, 1)
	assert_almost_eq(clock.day_time, 0.5, 0.0001)
	assert_signal_not_emitted(clock, "day_changed")

	clock.advance(165.0)
	assert_eq(clock.current_day, 2)
	assert_almost_eq(clock.day_time, 0.05, 0.0001)
	assert_signal_emitted_with_parameters(clock, "day_changed", [2])


func test_custom_length_emits_each_crossed_day_in_order() -> void:
	clock.day_length = 10.0
	var boundary_times: Array[float] = []
	clock.day_changed.connect(func(_day: int) -> void: boundary_times.append(clock.day_time))
	clock.advance(30.0)
	assert_eq(clock.current_day, 4)
	assert_eq(clock.day_time, 0.0)
	assert_eq(boundary_times, [0.0, 0.0, 0.0])
	assert_signal_emitted_with_parameters(clock, "day_changed", [2], 0)
	assert_signal_emitted_with_parameters(clock, "day_changed", [3], 1)
	assert_signal_emitted_with_parameters(clock, "day_changed", [4], 2)

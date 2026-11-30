extends GutTest
## Issue #217: "Watch replay" on the end screen and the spectator ReplayBar.

const EndScreen := preload("res://scripts/ui/end_screen.gd")


func after_each() -> void:
	Game.stop_replay()
	Game.speed = 1.0
	Game.paused = false


func test_end_screen_offers_watch_replay_after_a_recorded_match() -> void:
	Game.new_game(9917, "normal", 3)
	Game.paused = true
	Game.advance_ticks(20)
	Game.save_replay()
	var end: PanelContainer = EndScreen.new()
	add_child_autofree(end)
	end.show_result(false)
	var b: Button = end.find_child("WatchReplay", true, false)
	assert_not_null(b)
	assert_true(b.visible, "replay file exists -> Watch replay shown")


func test_replay_bar_speeds_and_spectator_mode() -> void:
	Game.new_game(9918, "normal", 3)
	Game.paused = true
	Game.advance_ticks(20)
	Game.save_replay()
	Game.start_replay(Replay.load_file(Replay.path_for(9918)))
	Game.paused = true
	assert_true(Game.is_spectating())
	var bar := ReplayBar.new()
	add_child_autofree(bar)
	assert_eq(bar.speed_buttons.size(), 3)
	bar.set_speed(16.0)
	assert_eq(Game.speed, 16.0)
	assert_true(bar.speed_buttons[2].button_pressed)
	assert_false(bar.speed_buttons[0].button_pressed)
	# Player calls during a replay are not recorded.
	assert_null(Game.recorder)

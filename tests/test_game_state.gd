extends GutTest


func before_each() -> void:
	Game.new_game(1)
	Game.paused = true


func after_all() -> void:
	Game.paused = false


func test_four_towns_with_owners() -> void:
	assert_eq(Game.town_order.size(), 4)
	var owners: Array[String] = []
	for id: String in Game.town_order:
		owners.append(Game.town(id).owner)
	owners.sort()
	assert_eq(owners, ["baron", "merchant", "player", "warlord"] as Array[String])
	assert_eq(Game.player_town().owner, "player")


func test_step_ticks_clock_and_economy() -> void:
	watch_signals(Game)
	Game.step(30.0)
	assert_almost_eq(Game.clock, 30.0, 0.001)
	assert_almost_eq(float(Game.player_town().stock["wood"]), 50.0, 0.001, "nothing produces before it is built")
	assert_signal_emitted(Game, "resources_changed")


func test_request_upgrade_finishes_with_signal() -> void:
	watch_signals(Game)
	var plot: int = Game.player_town().outside_plots()[0]
	assert_true(Game.request_build("player", plot, "woodcutter"))
	assert_signal_emitted(Game, "build_started")
	Game.step(60.0)
	assert_signal_emitted_with_parameters(Game, "build_finished", ["player", Town.plot_target(plot), 1])
	assert_almost_eq(float(Economy.production(Game.player_town())["wood"]), 12.5, 0.001)
	assert_string_contains(str(Game.events), "Woodcutter L1 complete")


func test_desertion_is_written_to_the_event_log() -> void:
	Game.allow_loose_units = true  # legacy garrison test (issue #191)
	Game.ai_enabled = false
	var t: Town = Game.player_town()
	t.units = {"footman": 2}
	t.stock["grain"] = 0.0
	Game.events.clear()
	Game.step(11.0)
	assert_string_contains(str(Game.events), "deserted")
	assert_eq(t.unit_count(), 1, "one unit leaves after the 10 s grain interval")

extends GutTest
## Raids v3 (owner 22:07/22:22, docs/REDESIGN_ECONOMY_SLOTS.md section 12):
## per-tile gold payouts, one continuous raid until the fields run out,
## recall, bank-on-return, labels, smoulder/repair downtime and sim signals.

const ArmyVisual := preload("res://scripts/world/army_visual.gd")


func before_each() -> void:
	Game.new_game(3103)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		t.units = {}
		t.stock = {"wood": 200.0, "stone": 200.0, "iron": 200.0, "grain": 200.0, "gold": 100, "silver": 0}
	Game.player_town().units = {"footman": 80}


func after_each() -> void:
	Game.paused = false


func _send_at_door(from_town: String, targets: Array, units: Dictionary) -> Army:
	var a: Army = Game.send_raid(from_town, targets, units)
	assert_not_null(a)
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	return a


func _step_until(cond: Callable, max_seconds: float, dt: float = 0.1) -> float:
	var t: float = 0.0
	while not bool(cond.call()) and t < max_seconds:
		Game.step(dt)
		t += dt
	return t


func _field(town_id: String, building: String) -> int:
	var t: Town = Game.town(town_id)
	t.set_level(building, 1)
	return t.plots_of(building)[0]


func test_per_tile_payout_is_base_plus_eight_percent_of_the_treasury() -> void:
	var baron: Town = Game.town("baron")
	var plot: int = _field("baron", "woodcutter")
	var preview: Dictionary = Game.raid_preview("player", "baron", {"footman": 10}, [plot])
	assert_eq(int((preview["expected_loot"] as Dictionary).get("gold", 0)), 120)
	var a: Army = _send_at_door("player", [{"town_id": "baron", "plot": plot}], {"footman": 10})
	_step_until(func() -> bool: return bool(baron.plots[plot]["burned"]), 300.0)
	# 40s created base + 8% of 1000s = 120s; the defender pays 80 and keeps 920.
	assert_eq(int(a.loot.get("gold", 0)), 120, "the tile pays 40s + 8% of the treasury")
	assert_eq(Treasury.total_silver(baron), 920, "the defender share is taken from the defender")


func test_payout_scales_with_the_reward_and_never_goes_below_the_floor() -> void:
	var warlord: Town = Game.town("warlord")
	var plot: int = _field("warlord", "farm")
	for i: int in 4:
		Game._note_raid_suffered("warlord")
	assert_eq(Game.raid_reward_pct("warlord"), 20)
	var a: Army = _send_at_door("player", [{"town_id": "warlord", "plot": plot}], {"footman": 10})
	_step_until(func() -> bool: return bool(warlord.plots[plot]["burned"]), 300.0)
	# floor((40 + floor(1000 x 0.08)) x 0.20) = floor(120 x 0.2) = 24.
	assert_eq(int(a.loot.get("gold", 0)), 24, "the whole payout is scaled by the reward")
	assert_eq(Treasury.total_silver(warlord), 984, "the defender share is reward-scaled too")


func test_continuous_raid_burns_every_unburned_tile_then_goes_home() -> void:
	var baron: Town = Game.town("baron")
	for b: String in ["woodcutter", "quarry", "farm", "iron_mine"]:
		_field("baron", b)
	var first: int = baron.plots_of("woodcutter")[0]
	watch_signals(Game)
	var a: Army = _send_at_door("player", [{"town_id": "baron", "plot": first}], {"footman": 20})
	_step_until(func() -> bool: return a.order == Army.Order.RETURN, 900.0)
	var burned: int = 0
	for plot: Dictionary in baron.plots:
		if bool(plot["burned"]):
			burned += 1
	assert_eq(burned, 4, "one raid burns every available unburned outer tile")
	assert_eq(a.order, Army.Order.RETURN, "then it goes home")
	assert_eq(get_signal_emit_count(Game, "tile_raided"), 4, "one tile_raided signal per tile")


func test_armies_arriving_with_no_unburned_tiles_do_not_raid() -> void:
	var baron: Town = Game.town("baron")
	var plot: int = _field("baron", "woodcutter")
	baron.burn_plot(plot)
	var a: Army = _send_at_door("player", [{"town_id": "baron", "plot": plot}], {"footman": 10})
	Game.step(2.0)
	assert_ne(a.state, Army.State.RAIDING, "nothing to raid: the army does not start looting")
	assert_eq(a.order, Army.Order.RETURN, "it turns around")
	assert_eq(Game.raid_progress(a), 0.0)


func test_recall_mid_raid_returns_and_banks_the_captured_gold() -> void:
	var baron: Town = Game.town("baron")
	for b: String in ["woodcutter", "quarry", "farm"]:
		_field("baron", b)
	var first: int = baron.plots_of("woodcutter")[0]
	var a: Army = _send_at_door("player", [{"town_id": "baron", "plot": first}], {"footman": 10})
	_step_until(func() -> bool: return int(a.loot.get("gold", 0)) > 0, 300.0)
	assert_true(a.state == Army.State.RAIDING, "still out in the outskirts")
	var carried: int = int(a.loot.get("gold", 0))
	var at_recall: int = Treasury.total_silver(Game.player_town())
	assert_true(Game.recall_army(a.id), "a raiding army is always recallable")
	assert_eq(a.order, Army.Order.RETURN)
	assert_eq(Treasury.total_silver(Game.player_town()), at_recall, "loot is not banked on recall")
	_step_until(func() -> bool: return not Game.armies.has(a), 400.0)
	assert_false(Game.armies.has(a), "the recalled army got home")
	assert_eq(Treasury.total_silver(Game.player_town()), at_recall + carried, "the loot is banked on arrival")


func test_gold_is_lost_when_the_army_is_destroyed_not_banked() -> void:
	var player: Town = Game.player_town()
	var before: int = Treasury.total_silver(player)
	var a: Army = Game.create_army("player", {"footman": 4})
	a.loot = {"gold": 125}
	Game._remove_army(a)
	assert_eq(Treasury.total_silver(player), before, "destroyed armies never bank their loot")
	assert_false(Game.armies.has(a))


func test_army_label_shows_captured_gold() -> void:
	var a: Army = Game.create_army("player", {"footman": 5})
	a.loot = {"gold": 125}
	var text: String = ArmyVisual.label_text(a)
	assert_string_contains(text, "+12g 5s", "the label shows the captured gold")
	a.loot = {}
	assert_false(ArmyVisual.label_text(a).contains("+"), "no gold, no suffix")


func test_smoulder_blocks_repair_for_108s_then_the_72s_repair_runs() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.set_level("iron_mine", 3)
	var plot: int = t.plots_of("iron_mine")[0]
	t.stock["wood"] = 500.0
	t.stock["stone"] = 500.0
	t.stock["iron"] = 500.0
	Game.clock = 100.0
	assert_true(t.burn_plot(plot))
	assert_almost_eq(t.tile_downtime_left(plot), 180.0, 0.001, "TH1: 108s smoulder + 72s repair")
	assert_string_contains(t.repair_block_reason(plot), "Still smouldering")
	Game.clock = 207.9
	assert_string_contains(t.repair_block_reason(plot), "Still smouldering")
	assert_false(t.repair_plot(plot), "repair cannot start while smouldering")
	Game.clock = 208.1
	assert_eq(t.repair_block_reason(plot), "", "108s later repair may start")
	assert_almost_eq(t.repair_time(plot), 72.0, 0.001, "the rest of the 180s TH1 downtime")
	assert_true(t.repair_plot(plot))
	assert_almost_eq(t.tile_downtime_left(plot), 72.0, 0.001, "then the 72s repair runs")
	t.advance_queue(71.9)
	assert_true(bool(t.plots[plot]["burned"]))
	t.advance_queue(0.2)
	assert_false(bool(t.plots[plot]["burned"]), "back online after the full downtime")
	assert_eq(t.tile_downtime_left(plot), 0.0)


func test_total_downtime_follows_the_next_town_hall_build_time() -> void:
	for case: Array in [[1, 180.0], [2, 360.0], [3, 360.0]]:
		var t: Town = Town.create_start("x", "X", "baron", Color.RED)
		t.set_level("town_hall", int(case[0]))
		t.set_level("farm", 1)
		var plot: int = t.plots_of("farm")[0]
		var total: float = float(case[1])
		assert_almost_eq(Economy.raid_downtime_s(t), total, 0.001, "TH%d next level build time" % int(case[0]))
		assert_almost_eq(Economy.raid_smoulder_s(t), total * 0.6, 0.001, "smoulder share at TH%d" % int(case[0]))
		assert_almost_eq(Economy.raid_repair_s(t), total * 0.4, 0.001, "repair share at TH%d" % int(case[0]))
		assert_true(t.burn_plot(plot, 1000.0))
		assert_almost_eq(t.tile_downtime_left(plot, 1000.0), total, 0.001,
			"tile downtime matches at TH%d" % int(case[0]))


func test_downtime_follows_an_edited_town_hall_time() -> void:
	var levels: Array = Defs.building("town_hall")["levels"]
	var th2_time: float = float(levels[1]["time"])
	var th3_time: float = float(levels[2]["time"])
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.set_level("town_hall", 1)
	levels[1]["time"] = 123.0
	assert_almost_eq(Economy.raid_downtime_s(t), 123.0, 0.001, "TH1 follows the edited TH2 build time")
	t.set_level("town_hall", 2)
	levels[2]["time"] = 246.0
	assert_almost_eq(Economy.raid_downtime_s(t), 246.0, 0.001, "TH2 follows the edited TH3 build time")
	t.set_level("town_hall", 3)
	assert_almost_eq(Economy.raid_downtime_s(t), 246.0, 0.001, "max Town Hall uses the max level's time")
	levels[1]["time"] = th2_time
	levels[2]["time"] = th3_time


func test_reburn_resets_the_smoulder_timer_using_the_current_value() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.set_level("town_hall", 2)
	t.set_level("farm", 1)
	var plot: int = t.plots_of("farm")[0]
	Game.clock = 50.0
	t.burn_plot(plot)
	Game.clock = 100.0
	assert_almost_eq(t.smoulder_left(plot), 166.0, 0.001, "TH2 smoulders 216s from the burn at 50s")
	t.burn_plot(plot)
	assert_almost_eq(t.smoulder_left(plot), 216.0, 0.001, "re-burning resets the full current smoulder")


func test_raid_and_capture_signals_fire_once_on_launch() -> void:
	var baron: Town = Game.town("baron")
	var plot: int = _field("baron", "woodcutter")
	watch_signals(Game)
	var a: Army = Game.send_raid("player", [{"town_id": "baron", "plot": plot}], {"footman": 10})
	assert_not_null(a)
	assert_signal_emit_count(Game, "raid_launched", 1)
	assert_signal_emitted_with_parameters(Game, "raid_incoming", ["baron", a.id])
	var targets: Array = get_signal_parameters(Game, "raid_launched", 0)[1]
	assert_eq(targets.size(), 1, "the launch signal carries the target list")
	assert_eq(String(targets[0]["town_id"]), "baron")
	# Re-issuing the same raid is not a new send: no duplicate incoming signal.
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	assert_signal_emit_count(Game, "raid_incoming", 1, "only once per send")

	var b: Army = Game.send_army("player", "baron", {"footman": 5}, Army.Mode.CAPTURE)
	assert_not_null(b)
	assert_signal_emit_count(Game, "capture_launched", 1)
	assert_signal_emitted_with_parameters(Game, "capture_incoming", ["baron", b.id])


func test_tile_raided_signal_carries_the_town_plot_and_gold() -> void:
	var baron: Town = Game.town("baron")
	var plot: int = _field("baron", "woodcutter")
	watch_signals(Game)
	var a: Army = _send_at_door("player", [{"town_id": "baron", "plot": plot}], {"footman": 10})
	_step_until(func() -> bool: return bool(baron.plots[plot]["burned"]), 300.0)
	assert_signal_emit_count(Game, "tile_raided", 1)
	var params: Array = get_signal_parameters(Game, "tile_raided", 0)
	assert_eq(String(params[0]), "baron")
	assert_eq(int(params[1]), plot)
	assert_eq(int(params[2]), int(a.loot.get("gold", 0)), "the signal carries the tile's silver payout")

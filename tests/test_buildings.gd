extends GutTest
## Plots, Town Hall caps, build / upgrade / demolish costs and times
## (docs/REDESIGN_ECONOMY_SLOTS.md sections 1-3).

var town: Town


func before_each() -> void:
	town = Town.create_start("t", "Test", "player", Color.BLUE)


func _rich() -> void:
	for r: String in Defs.RESOURCE_IDS:
		town.stock[r] = 100000.0


func _finish_queue() -> void:
	town.advance_queue(10000.0)


## Index of the n-th outside plot.
func _out(n: int) -> int:
	return town.outside_plots()[n]


func test_start_state() -> void:
	assert_eq(town.level("town_hall"), 1)
	assert_eq(town.level("wall"), 0)
	assert_eq(town.plots.size(), 20)
	var inside: int = 0
	for p: Dictionary in town.plots:
		assert_eq(p["building"], "")
		assert_eq(int(p["level"]), 0)
		if bool(p["inside"]):
			inside += 1
	assert_eq(inside, 8)
	assert_eq(town.outside_plots().size(), 12)
	assert_eq(town.plots_used(), 0)
	assert_eq(town.plot_cap(), 8)
	for r: String in ["wood", "stone", "iron", "grain"]:
		assert_eq(float(town.stock[r]), 50.0, r)
	assert_eq(Treasury.gold(town), 30, "the opening treasury is 30g")
	assert_eq(town.gold(), 30)
	assert_eq(town.units, {"footman": 4})


func test_plot_caps_by_town_hall_level() -> void:
	for pair: Array in [[1, 8], [2, 12], [3, 16]]:
		town.set_level("town_hall", pair[0])
		assert_eq(town.plot_cap(), int(pair[1]), "TH%d" % pair[0])


func test_build_costs_time_and_holds_the_plot() -> void:
	var p: int = _out(0)
	assert_eq(Town.level_cost("woodcutter", 1), {"wood": 15.0, "stone": 10.0})
	assert_eq(Town.level_time("woodcutter", 1), 20.0)
	assert_true(town.start_build(p, "woodcutter"))
	assert_eq(float(town.stock["wood"]), 35.0)
	assert_eq(float(town.stock["stone"]), 40.0)
	assert_eq(town.plots[p]["building"], "woodcutter")
	assert_eq(int(town.plots[p]["level"]), 0, "under construction")
	assert_eq(town.plots_used(), 1)
	assert_eq(town.level("woodcutter"), 0)
	assert_eq(town.advance_queue(19.5).size(), 0)
	assert_eq(town.advance_queue(1.0).size(), 1)
	assert_eq(town.level("woodcutter"), 1)
	assert_eq(town.build_block_reason(p, "quarry"), "Plot taken")


func test_level_costs_and_times_match_spec() -> void:
	assert_eq(Town.level_cost("quarry", 1), {"wood": 20.0, "stone": 5.0})
	assert_eq(Town.level_cost("farm", 1), {"wood": 15.0, "stone": 10.0})
	assert_eq(Town.level_cost("iron_mine", 1), {"wood": 20.0, "stone": 15.0})
	for b: String in ["woodcutter", "quarry", "iron_mine", "farm"]:
		assert_eq(Town.level_cost(b, 2), {"wood": 135.0, "stone": 90.0, "iron": 23.0, "gold": 5.0}, b)
		assert_eq(Town.level_cost(b, 3), {"wood": 384.0, "stone": 307.0, "iron": 128.0, "gold": 15.0}, b)
		assert_eq([Town.level_time(b, 1), Town.level_time(b, 2), Town.level_time(b, 3)], [20.0, 67.5, 153.0], b)
	for b: String in ["sawmill", "stonemason", "foundry", "mill"]:
		assert_eq(Town.level_cost(b, 1), {"wood": 30.0, "stone": 25.0, "iron": 5.0}, b)
		assert_eq(Town.level_cost(b, 2), {"wood": 180.0, "stone": 135.0, "iron": 45.0, "gold": 5.0}, b)
		assert_eq(Town.level_cost(b, 3), {"wood": 461.0, "stone": 384.0, "iron": 154.0, "gold": 15.0}, b)
		assert_eq([Town.level_time(b, 1), Town.level_time(b, 2), Town.level_time(b, 3)], [30.0, 90.0, 204.0], b)
	assert_eq(Town.level_cost("town_hall", 2), {"wood": 120.0, "stone": 80.0, "iron": 35.0, "gold": 8.0})
	assert_eq(Town.level_time("town_hall", 2), 45.0)
	assert_eq(Town.level_cost("town_hall", 3), {"wood": 240.0, "stone": 180.0, "iron": 70.0, "gold": 15.0})
	assert_eq(Town.level_time("town_hall", 3), 90.0)
	assert_eq(Town.level_cost("military", 1), {"wood": 10.0, "stone": 30.0}, "tuned from 30/30 so section 9 plays out")
	assert_eq(Town.level_cost("siege_workshop", 1), {"wood": 80.0, "stone": 60.0, "iron": 30.0})
	assert_eq(Town.level_cost("wall", 3), {"stone": 500.0, "gold": 25.0})
	assert_eq(Town.level_cost("storehouse", 2), {"wood": 158.0, "stone": 113.0, "iron": 23.0, "gold": 5.0})


func test_plot_cap_blocks_the_ninth_building() -> void:
	_rich()
	var ids: Array[String] = ["woodcutter", "quarry", "farm", "iron_mine", "woodcutter", "farm", "quarry", "farm"]
	for i: int in ids.size():
		assert_eq(town.build_block_reason(_out(i), ids[i]), "", ids[i])
		town.start_build(_out(i), ids[i])
		_finish_queue()
	assert_eq(town.plots_used(), 8)
	assert_eq(town.build_block_reason(_out(8), "farm"), "Plots 8/8")
	assert_eq(town.build_block_reason(0, "military"), "Plots 8/8")
	town.set_level("town_hall", 2)
	assert_eq(town.build_block_reason(0, "military"), "")
	assert_eq(town.plot_cap(), 12)


func test_no_building_above_the_town_hall() -> void:
	_rich()
	town.start_build(_out(0), "woodcutter")
	_finish_queue()
	var target: String = Town.plot_target(_out(0))
	assert_eq(town.upgrade_block_reason(target), "Needs Town Hall 2")
	assert_eq(town.upgrade_block_reason("wall"), "")
	town.set_level("wall", 2)
	assert_eq(town.upgrade_block_reason("wall"), "Needs Town Hall 2")
	town.set_level("town_hall", 2)
	assert_eq(town.upgrade_block_reason(target), "")
	assert_true(town.start_upgrade(target))
	_finish_queue()
	assert_eq(town.level("woodcutter"), 2)
	assert_eq(town.upgrade_block_reason(target), "Needs Town Hall 3")
	town.set_level("town_hall", 3)
	assert_true(town.start_upgrade(target))
	_finish_queue()
	assert_eq(town.upgrade_block_reason(target), "Max level")
	assert_eq(town.upgrade_block_reason("town_hall"), "Max level")


func test_one_upgrade_per_target_at_a_time() -> void:
	_rich()
	town.set_level("town_hall", 3)
	var target: String = Town.plot_target(_out(0))
	town.start_build(_out(0), "woodcutter")
	_finish_queue()
	assert_eq(town.upgrade_block_reason(target), "")
	assert_true(town.start_upgrade(target))
	# The build queue runs entries in parallel, so a second entry for the same
	# plot would finish both levels at once. Block it (GDD: cancel first).
	assert_eq(town.upgrade_block_reason(target), "Already queued")
	assert_false(town.start_upgrade(target))
	assert_eq(town.queue.size(), 1)
	_finish_queue()
	assert_eq(town.level("woodcutter"), 2)
	assert_eq(town.upgrade_block_reason(target), "")


func test_town_hall_requirements_for_siege_and_embassy() -> void:
	_rich()
	assert_eq(town.build_block_reason(0, "siege_workshop"), "Needs Town Hall 3", "siege needs the max Town Hall (#158)")
	assert_eq(town.build_block_reason(0, "embassy"), "Needs Town Hall 2")
	town.set_level("town_hall", 2)
	assert_eq(town.build_block_reason(0, "siege_workshop"), "Needs Town Hall 3")
	assert_eq(town.build_block_reason(0, "embassy"), "")
	town.set_level("town_hall", 3)
	assert_eq(town.build_block_reason(0, "siege_workshop"), "")
	town.start_build(0, "siege_workshop")
	_finish_queue()
	assert_eq(town.upgrade_block_reason("plot:0"), "")
	town.start_upgrade("plot:0")
	_finish_queue()
	assert_eq(town.upgrade_block_reason("plot:0"), "Max level")


func test_unique_buildings_only_once() -> void:
	_rich()
	town.start_build(0, "military")
	assert_eq(town.build_block_reason(1, "military"), "Already built")
	assert_eq(town.build_block_reason(1, "woodcutter"), "Outside only")
	assert_eq(town.build_block_reason(_out(0), "woodcutter"), "", "production buildings can repeat")


func test_queue_slots_by_town_hall() -> void:
	_rich()
	assert_eq(town.queue_slots(), 3)
	assert_true(town.start_build(_out(0), "woodcutter"))
	assert_true(town.start_build(_out(1), "quarry"))
	assert_true(town.start_build(_out(2), "farm"))
	assert_eq(town.build_block_reason(_out(3), "iron_mine"), "Build queue full")
	town.set_level("town_hall", 3)
	assert_eq(town.queue_slots(), 5)


func test_not_enough_resources() -> void:
	town.stock["wood"] = 0.0
	assert_eq(town.build_block_reason(0, "military"), "Not enough resources")
	assert_false(town.start_build(0, "military"))
	assert_eq(town.queue.size(), 0)
	assert_eq(town.plots_used(), 0)


func test_cancel_new_building_refunds_and_frees_the_plot() -> void:
	assert_true(town.start_build(_out(0), "woodcutter"))
	assert_true(town.cancel_upgrade(0))
	assert_eq(float(town.stock["wood"]), 50.0)
	assert_eq(town.plots[_out(0)]["building"], "")
	assert_eq(town.plots_used(), 0)


func test_demolish_refunds_half_wood_and_stone_and_frees_the_plot() -> void:
	_rich()
	town.set_level("town_hall", 2)
	var p: int = _out(0)
	town.start_build(p, "woodcutter")
	_finish_queue()
	town.start_upgrade(Town.plot_target(p))
	_finish_queue()
	# Invested 15+135 wood, 10+90 stone, 23 iron; half is floored.
	assert_eq(town.demolish_refund(p), {"wood": 75.0, "stone": 50.0})
	for r: String in Defs.RESOURCE_IDS:
		town.stock[r] = 0.0
	assert_true(town.demolish(p))
	assert_eq(float(town.stock["wood"]), 75.0)
	assert_eq(float(town.stock["stone"]), 50.0)
	assert_eq(float(town.stock["iron"]), 0.0)
	assert_eq(town.plots[p]["building"], "")
	assert_eq(town.plots_used(), 0)
	assert_false(town.demolish(p), "nothing left to demolish")


func test_cancel_refund_parks_overflow_instead_of_destroying_it() -> void:
	var p: int = _out(0)
	assert_true(town.start_build(p, "woodcutter"))
	var cap: float = Economy.cap(town, "wood")
	town.stock["wood"] = cap - 1.0
	assert_true(town.cancel_upgrade(0))
	assert_almost_eq(float(town.stock["wood"]), cap, 0.001, "only the room is credited now")
	assert_almost_eq(float(town.pending_refunds.get("wood", 0.0)), 14.0, 0.001, "the rest is parked")
	var rng := RandomNumberGenerator.new()
	Economy.tick(town, 0.01, rng)
	assert_almost_eq(float(town.stock["wood"]), cap, 0.001)
	town.stock["wood"] = cap - 5.0
	Economy.tick(town, 0.01, rng)
	assert_almost_eq(float(town.stock["wood"]), cap, 0.001)
	assert_almost_eq(float(town.pending_refunds.get("wood", 0.0)), 9.0, 0.001)


func test_demolish_blocked_while_building() -> void:
	town.start_build(0, "military")
	assert_eq(town.demolish_block_reason(0), "Busy: cancel its build first")


func test_set_level_places_producers_outside_and_others_inside() -> void:
	town.set_level("farm", 2)
	town.set_level("military", 1)
	assert_false(bool(town.plots[town.plots_of("farm")[0]]["inside"]))
	assert_true(bool(town.plots[town.plots_of("military")[0]]["inside"]))
	assert_eq(town.level("farm"), 2)
	town.set_level("farm", 0)
	assert_eq(town.count_of("farm"), 0)


# --- Zoning (issue #139): raw production outside, economic / civic inside ---

func test_zone_follows_building_kind() -> void:
	for b: String in Defs.plot_building_ids():
		var production: bool = str(Defs.building(b).get("kind", "")) == "production"
		assert_eq(Town.zone_inside(b), not production, b)
		assert_eq(Town.zone_allows(b, true), not production, "%s inside" % b)
		assert_eq(Town.zone_allows(b, false), production, "%s outside" % b)
	for b: String in ["woodcutter", "quarry", "iron_mine", "farm"]:
		assert_false(Town.zone_inside(b), b)
	for b: String in ["sawmill", "stonemason", "foundry", "mill", "market", "military",
			"siege_workshop", "blacksmith", "embassy", "watchtower", "storehouse"]:
		assert_true(Town.zone_inside(b), b)


func test_production_is_rejected_on_inside_plots() -> void:
	_rich()
	assert_true(bool(town.plots[1]["inside"]))
	for b: String in ["woodcutter", "quarry", "iron_mine", "farm"]:
		assert_eq(town.build_block_reason(1, b), "Outside only", b)
		assert_false(town.can_build(1, b), b)
	assert_false(town.start_build(1, "woodcutter"))
	assert_false(Game.request_build(Game.player_town_id(), 1, "woodcutter") and Game.player_town().plots[1]["building"] == "woodcutter")
	assert_eq(town.plots[1]["building"], "", "nothing was placed")


func test_civic_and_economic_are_rejected_outside() -> void:
	_rich()
	town.set_level("town_hall", 3)
	for b: String in ["sawmill", "stonemason", "foundry", "mill", "market", "military", "embassy", "storehouse", "watchtower"]:
		assert_eq(town.build_block_reason(_out(0), b), "Inside the walls only", b)
	assert_false(town.start_build(_out(0), "sawmill"))
	assert_eq(town.plots[_out(0)]["building"], "")


func test_legal_placements_still_succeed() -> void:
	_rich()
	assert_true(town.start_build(_out(0), "farm"))
	assert_true(town.start_build(0, "military"))
	assert_eq(town.plots[_out(0)]["building"], "farm")
	assert_eq(town.plots[0]["building"], "military")


func test_free_plot_for_picks_the_legal_side() -> void:
	assert_false(bool(town.plots[town.free_plot_for("woodcutter")]["inside"]))
	assert_true(bool(town.plots[town.free_plot_for("sawmill")]["inside"]))
	# Fill every inside plot: no legal plot left for civic buildings.
	for i: int in town.plots.size():
		if bool(town.plots[i]["inside"]):
			town.plots[i]["building"] = "storehouse"
			town.plots[i]["level"] = 1
	assert_eq(town.free_plot_for("market"), -1, "never spills outside")
	assert_ne(town.free_plot_for("farm"), -1)


func test_set_level_obeys_zoning() -> void:
	for b: String in ["sawmill", "market", "military"]:
		town.set_level(b, 1)
		assert_true(bool(town.plots[town.plots_of(b)[0]]["inside"]), b)
	town.set_level("farm", 1)
	assert_false(bool(town.plots[town.plots_of("farm")[0]]["inside"]))

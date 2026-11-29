extends GutTest
## Outputs, the outside bonus, storage, taxes and desertion
## (docs/REDESIGN_ECONOMY_SLOTS.md sections 1-2).

var town: Town
var rng := RandomNumberGenerator.new()


func before_each() -> void:
	town = Town.create_start("t", "Test", "player", Color.BLUE)
	rng.seed = 7


func _put(building: String, lv: int, inside: bool) -> int:
	for i: int in town.plots.size():
		if town.plots[i]["building"] == "" and bool(town.plots[i]["inside"]) == inside:
			town.plots[i]["building"] = building
			town.plots[i]["level"] = lv
			return i
	return -1


func test_zero_production_at_start() -> void:
	var p: Dictionary = Economy.production(town)
	for r: String in Economy.PRODUCED:
		assert_eq(float(p[r]), 0.0, r)
	assert_eq(float(p["gold"]), 0.0)
	assert_eq(Economy.taxes(town), 0.0, "TH1 has no taxes")
	assert_eq(float(Economy.net_rates(town)["gold"]), 0.0)


func test_production_outputs_by_level() -> void:
	for row: Array in [["woodcutter", "wood", [10, 16, 26]], ["quarry", "stone", [10, 16, 26]],
			["iron_mine", "iron", [7, 12, 20]], ["farm", "grain", [11, 19, 30]]]:
		for lv: int in [1, 2, 3]:
			assert_eq(float(Economy.base_output(row[0], lv)[row[1]]), float(row[2][lv - 1]), "%s L%d" % [row[0], lv])


func test_economic_outputs_by_level() -> void:
	for row: Array in [["sawmill", "wood", [2, 4, 6]], ["stonemason", "stone", [2, 4, 6]],
			["foundry", "iron", [1, 2, 4]], ["mill", "grain", [2, 4, 6]]]:
		for lv: int in [1, 2, 3]:
			var o: Dictionary = Economy.base_output(row[0], lv)
			assert_eq(float(o[row[1]]), float(row[2][lv - 1]), "%s L%d" % [row[0], lv])
			assert_eq(float(o["gold"]), float([12, 25, 50][lv - 1]), "%s silver L%d" % [row[0], lv])


func test_spec_example_two_woodcutters_and_a_sawmill() -> void:
	_put("woodcutter", 1, true)
	_put("woodcutter", 1, true)
	_put("sawmill", 1, true)
	var p: Dictionary = Economy.production(town)
	assert_almost_eq(float(p["wood"]), 22.0, 0.001)
	assert_almost_eq(float(p["gold"]), 12.0, 0.001)


func test_outside_plots_give_25_percent_more() -> void:
	var i: int = _put("woodcutter", 1, false)
	assert_almost_eq(float(Economy.production(town)["wood"]), 12.5, 0.001)
	town.plots[i]["level"] = 3
	assert_almost_eq(float(Economy.production(town)["wood"]), 32.5, 0.001)


func test_burned_building_produces_nothing() -> void:
	var i: int = _put("quarry", 1, false)
	_put("quarry", 1, false)
	town.plots[i]["burned"] = true
	assert_almost_eq(float(Economy.production(town)["stone"]), 12.5, 0.001)


func test_under_construction_produces_nothing() -> void:
	town.start_build(town.outside_plots()[0], "farm")
	assert_eq(float(Economy.production(town)["grain"]), 0.0)


func test_tools_bonus() -> void:
	_put("woodcutter", 1, true)
	_put("quarry", 1, true)
	town.tools["axes"] = 1
	town.tools["picks"] = 3
	var p: Dictionary = Economy.production(town)
	assert_almost_eq(float(p["wood"]), 10.0 * 1.15, 0.001)
	assert_almost_eq(float(p["stone"]), 10.0 * 1.45, 0.001)


func test_taxes_by_town_hall() -> void:
	for pair: Array in [[1, 0.0], [2, 12.0], [3, 25.0]]:
		town.set_level("town_hall", pair[0])
		assert_almost_eq(Economy.taxes(town), float(pair[1]), 0.001)
		assert_almost_eq(float(Economy.net_rates(town)["gold"]), float(pair[1]), 0.001)


func test_upkeep_and_grain_net() -> void:
	assert_almost_eq(Economy.upkeep(town), 0.8, 0.001)
	assert_almost_eq(float(Economy.net_rates(town)["grain"]), -0.8, 0.001)
	_put("farm", 1, false)
	assert_almost_eq(float(Economy.net_rates(town)["grain"]), 12.95, 0.001)


func test_storage_caps_town_hall_plus_storehouse() -> void:
	assert_eq(Economy.cap(town, "wood"), 300.0)
	assert_eq(Economy.cap(town, "gold"), INF)
	town.set_level("town_hall", 2)
	assert_eq(Economy.cap(town, "grain"), 800.0)
	town.set_level("town_hall", 3)
	assert_eq(Economy.cap(town, "iron"), 2000.0)
	town.set_level("town_hall", 1)
	var i: int = _put("storehouse", 1, true)
	assert_eq(Economy.cap(town, "wood"), 600.0)
	town.plots[i]["level"] = 2
	assert_eq(Economy.cap(town, "wood"), 1000.0)
	town.plots[i]["level"] = 3
	assert_eq(Economy.cap(town, "wood"), 1800.0)


func test_storehouse_level_2_is_the_hideout() -> void:
	var i: int = _put("storehouse", 1, true)
	assert_false(Economy.has_hideout(town))
	assert_eq(War.lootable_share(town), 1.0)
	town.plots[i]["level"] = 2
	assert_true(Economy.has_hideout(town))
	assert_almost_eq(War.lootable_share(town), 0.85, 0.001)


func test_tick_adds_and_caps_stock() -> void:
	_put("woodcutter", 1, false)
	Economy.tick(town, 60.0, rng)
	assert_almost_eq(float(town.stock["wood"]), 62.5, 0.001)
	assert_almost_eq(float(town.stock["grain"]), 49.2, 0.001)
	town.stock["wood"] = 299.0
	Economy.tick(town, 60.0, rng)
	assert_almost_eq(float(town.stock["wood"]), 300.0, 0.001)


func test_desertion_at_zero_grain() -> void:
	town.stock["grain"] = 0.0
	var gone: Array[String] = Economy.tick(town, 9.0, rng)
	assert_eq(gone.size(), 0)
	gone = Economy.tick(town, 1.0, rng)
	assert_eq(gone, ["footman"] as Array[String])
	assert_eq(town.unit_count(), 3)
	gone = Economy.tick(town, 25.0, rng)
	assert_eq(gone.size(), 2)
	assert_eq(town.unit_count(), 1)


func test_grain_desertion_takes_the_cheapest_unit_first() -> void:
	town.units = {"footman": 1, "trained_footman": 1}
	town.stock["grain"] = 0.0
	var gone: Array[String] = Economy.tick(town, 10.0, rng)
	assert_eq(gone, ["footman"] as Array[String], "the 60s / 2 iron footman goes before the trained one")
	assert_eq(int(town.units["trained_footman"]), 1)


func test_gold_wages_show_in_net_rates() -> void:
	town.units = {"trained_footman": 2}
	assert_almost_eq(Economy.gold_upkeep(town), 2.0, 0.001)
	assert_almost_eq(float(Economy.net_rates(town)["gold"]), -2.0, 0.001)
	town.set_level("town_hall", 2)
	assert_almost_eq(float(Economy.net_rates(town)["gold"]), 10.0, 0.001, "12s tax - 2s wages")


func test_gold_at_zero_deserts_wage_units_after_60s_then_every_15s() -> void:
	town.units = {"footman": 1, "trained_footman": 2}
	town.stock["gold"] = 0
	town.stock["silver"] = 0
	town.stock["grain"] = 300.0
	var gone: Array[String] = Economy.tick(town, 59.0, rng)
	assert_eq(gone.size(), 0, "cheap footmen draw no wages and nothing leaves in the grace period")
	assert_eq(int(town.units["trained_footman"]), 2)
	gone = Economy.tick(town, 1.0, rng)
	assert_eq(gone, ["trained_footman"] as Array[String], "first unpaid wage unit leaves at 60 s")
	gone = Economy.tick(town, 15.0, rng)
	assert_eq(gone, ["trained_footman"] as Array[String], "then one every 15 s")
	assert_false(town.units.has("trained_footman"))
	assert_eq(int(town.units["footman"]), 1, "cheap units without wages stay")
	assert_eq(town.gold_desertions, 2)


func test_gold_restored_resets_the_unpaid_clock() -> void:
	town.units = {"trained_footman": 1}
	town.stock["gold"] = 0
	town.stock["silver"] = 0
	town.stock["grain"] = 300.0
	Economy.tick(town, 50.0, rng)
	Treasury.add(town, 100)
	Economy.tick(town, 0.5, rng)
	assert_almost_eq(town.gold_unpaid_timer, 0.0, 0.001)
	town.stock["gold"] = 0
	town.stock["silver"] = 0
	Economy.tick(town, 59.0, rng)
	assert_eq(int(town.units["trained_footman"]), 1, "the 60 s grace starts again")
	Economy.tick(town, 1.0, rng)
	assert_false(town.units.has("trained_footman"))

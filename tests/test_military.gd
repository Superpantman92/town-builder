extends GutTest
## Training queues, Blacksmith research and effective stats (GDD 3 and 4).

var town: Town


func before_each() -> void:
	town = Town.create_start("t", "Test", "player", Color.BLUE)
	for r: String in Defs.RESOURCE_IDS:
		town.stock[r] = 10000.0
	town.set_level("houses", 10)


func test_every_unit_has_a_training_building() -> void:
	for u: String in Defs.unit_order:
		assert_true((Defs.mil("training_buildings") as Array).has(Military.training_building(u)), u)
	assert_eq(Military.units_for("barracks").size(), 4)
	assert_eq(Military.units_for("archery_range").size(), 4)
	assert_eq(Military.units_for("siege_workshop").size(), 2)


func test_requirements_gate_units() -> void:
	assert_eq(Military.requirement_reason(town, "footman"), "")
	assert_eq(Military.requirement_reason(town, "spearman"), "")
	assert_eq(Military.requirement_reason(town, "trained_footman"), "Needs Barracks 3")
	assert_eq(Military.requirement_reason(town, "bowman"), "Needs Archery Range 1")
	town.set_level("archery_range", 2)
	assert_eq(Military.requirement_reason(town, "crossbowman"), "Needs Blacksmith 2")
	town.set_level("blacksmith", 2)
	assert_eq(Military.requirement_reason(town, "crossbowman"), "")
	assert_eq(Military.requirement_reason(town, "skilled_bowman"), "Needs Archery Range 3")
	assert_eq(Military.requirement_reason(town, "skilled_arbalest"), "Needs Archery Range 4")
	assert_eq(Military.requirement_reason(town, "catapult"), "Needs Siege Workshop 1")
	town.set_level("siege_workshop", 1)
	assert_eq(Military.requirement_reason(town, "catapult"), "")
	assert_eq(Military.requirement_reason(town, "siege_engine"), "Needs Siege Workshop 3")
	town.set_level("archery_range", 0)
	assert_false(Military.queue_training(town, "bowman", 1))
	assert_false(Military.queue_training(town, "trained_footman", 1))


func test_cost_deducted_on_queue_and_refunded_on_cancel() -> void:
	assert_true(Military.queue_training(town, "footman", 3))
	assert_almost_eq(float(town.stock["wood"]), 10000.0 - 12.0, 0.01)
	assert_almost_eq(float(town.stock["iron"]), 10000.0 - 9.0, 0.01)
	assert_true(Military.cancel_training(town, "barracks", 0))
	assert_almost_eq(float(town.stock["wood"]), 10000.0, 0.01)
	assert_eq(Military.queue_of(town, "barracks").size(), 0)


func test_cancel_refunds_only_untrained_part() -> void:
	Military.queue_training(town, "footman", 2)
	Military.advance_training(town, 20.0)
	assert_eq(int(town.units["footman"]), 7)
	Military.cancel_training(town, "barracks", 0)
	assert_almost_eq(float(town.stock["wood"]), 10000.0 - 4.0, 0.01)


func test_queue_completes_in_train_time() -> void:
	Military.queue_training(town, "spearman", 2)
	Military.advance_training(town, 21.9)
	assert_false(town.units.has("spearman"))
	var done: Array[Dictionary] = Military.advance_training(town, 0.2)
	assert_eq(int(town.units["spearman"]), 1)
	assert_eq(done, [{"unit": "spearman", "count": 1}] as Array[Dictionary])
	Military.advance_training(town, 22.0)
	assert_eq(int(town.units["spearman"]), 2)
	assert_true(Military.queue_of(town, "barracks").is_empty())


func test_one_queue_per_building_up_to_five_batches() -> void:
	for i: int in 5:
		assert_true(Military.queue_training(town, "footman", 1))
	assert_eq(Military.train_block_reason(town, "spearman", 1), "Queue full")
	# Batches run one after another, not in parallel.
	Military.advance_training(town, 20.0)
	assert_eq(int(town.units["footman"]), 7)
	assert_eq(Military.queue_of(town, "barracks").size(), 4)


func test_higher_building_level_trains_faster() -> void:
	assert_almost_eq(Military.unit_train_time(town, "footman"), 20.0, 0.001)
	town.set_level("barracks", 3)
	assert_almost_eq(Military.unit_train_time(town, "footman"), 18.0, 0.001)
	assert_almost_eq(Military.unit_train_time(town, "trained_footman"), 30.0, 0.001)


func test_pop_limit_blocks_training() -> void:
	town.set_level("houses", 2)
	# 6 levels x 2 + 6 footmen = 18 / 40 -> room for 22 units.
	assert_eq(Military.train_block_reason(town, "footman", 23), "Needs more Houses")
	assert_true(Military.queue_training(town, "footman", 22))
	assert_eq(Military.train_block_reason(town, "spearman", 1), "Needs more Houses")


func test_grain_upkeep_rises_with_army() -> void:
	var before: float = Economy.upkeep(town)
	Military.queue_training(town, "footman", 2)
	Military.advance_training(town, 40.0)
	assert_almost_eq(Economy.upkeep(town), before + 0.2, 0.001)
	town.away = {"catapult": 1}
	assert_almost_eq(Economy.upkeep(town), before + 0.5, 0.001)


func test_research_needs_blacksmith_level_and_costs_scale() -> void:
	assert_eq(Military.research_block_reason(town, "weapons"), "Needs Blacksmith 1")
	town.set_level("blacksmith", 1)
	assert_true(Military.start_research(town, "weapons"))
	assert_almost_eq(float(town.stock["iron"]), 10000.0 - 20.0, 0.01)
	assert_eq(Military.research_block_reason(town, "armour"), "Research busy")
	Military.advance_research(town, 60.0)
	assert_eq(Military.tier(town, "weapons"), 1)
	assert_eq(Military.research_block_reason(town, "weapons"), "Needs Blacksmith 2")
	assert_eq(Military.research_cost(2)["iron"], 36.0)


func test_tools_research_sets_tool_tiers() -> void:
	town.set_level("blacksmith", 1)
	Military.start_research(town, "tools")
	Military.advance_research(town, 60.0)
	assert_eq(town.tools, {"axes": 1, "picks": 1, "ploughs": 1})
	assert_almost_eq(Economy.tool_multiplier(town, "wood"), 1.15, 0.001)


func test_upgrades_change_effective_stats() -> void:
	var base: Dictionary = Military.combatant_stats("footman", town)
	assert_almost_eq(float(base["hp"]), 100.0, 0.001)
	assert_almost_eq(float(base["armour"]), 2.0, 0.001)
	assert_almost_eq(float(base["damage_avg"]), 12.0, 0.001)
	town.research["weapons"] = 2
	town.research["armour"] = 3
	var up: Dictionary = Military.combatant_stats("footman", town)
	assert_almost_eq(float(up["damage_min"]), 12.0, 0.001)
	assert_almost_eq(float(up["damage_max"]), 16.8, 0.001)
	assert_almost_eq(float(up["armour"]), 8.0, 0.001)
	assert_almost_eq(float(up["speed"]), 5.0, 0.001)

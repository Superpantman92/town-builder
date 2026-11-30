extends GutTest
## Training queues, Blacksmith research and effective stats (GDD 3 and 4).

var town: Town


func before_each() -> void:
	town = Town.create_start("t", "Test", "player", Color.BLUE)
	for r: String in ["wood", "stone", "iron", "grain"]:
		town.stock[r] = 300.0
	# 3000 silver value as 300 whole gold keeps the old purchasing power.
	town.stock["gold"] = 300
	town.stock["silver"] = 0
	town.set_level("barracks", 1)


func test_every_unit_has_a_training_building() -> void:
	for u: String in Defs.unit_order:
		assert_true((Defs.mil("training_buildings") as Array).has(Military.training_building(u)), u)
	assert_eq(Military.units_for("barracks").size(), 5)
	assert_eq(Military.units_for("archery_range").size(), 4)
	assert_eq(Military.units_for("siege_workshop").size(), 2)


func test_requirements_gate_units() -> void:
	assert_eq(Military.requirement_reason(town, "footman"), "")
	assert_eq(Military.requirement_reason(town, "spearman"), "")
	assert_eq(Military.requirement_reason(town, "slinger"), "")
	assert_eq(Military.requirement_reason(town, "trained_footman"), "Needs Barracks 2")
	assert_eq(Military.requirement_reason(town, "bowman"), "Needs Archery Range 1")
	town.set_level("archery_range", 1)
	assert_eq(Military.requirement_reason(town, "crossbowman"), "Needs Archery Range 2")
	town.set_level("archery_range", 2)
	assert_eq(Military.requirement_reason(town, "crossbowman"), "")
	assert_eq(Military.requirement_reason(town, "skilled_bowman"), "")
	assert_eq(Military.requirement_reason(town, "skilled_arbalest"), "Needs Archery Range 3")
	assert_eq(Military.requirement_reason(town, "catapult"), "Needs Siege Workshop 1")
	town.set_level("siege_workshop", 1)
	assert_eq(Military.requirement_reason(town, "catapult"), "")
	assert_eq(Military.requirement_reason(town, "siege_engine"), "Needs Siege Workshop 2")
	town.set_level("archery_range", 0)
	assert_false(Military.queue_training(town, "bowman", 1))
	assert_false(Military.queue_training(town, "trained_footman", 1))


func test_cost_deducted_on_queue_and_refunded_on_cancel() -> void:
	assert_true(Military.queue_training(town, "footman", 3))
	assert_almost_eq(float(Treasury.total_silver(town)), 3000.0 - 210.0, 0.01)
	assert_almost_eq(float(town.stock["iron"]), 300.0 - 9.0, 0.01)
	assert_almost_eq(float(town.stock["wood"]), 300.0, 0.01, "cheap soldiers cost no wood")
	assert_true(Military.cancel_training(town, "barracks", 0))
	assert_almost_eq(float(Treasury.total_silver(town)), 3000.0, 0.01)
	assert_almost_eq(float(town.stock["iron"]), 300.0, 0.01)
	assert_eq(Military.queue_of(town, "barracks").size(), 0)


func test_cancel_refunds_only_untrained_part() -> void:
	# L1 has 5 parallel slots, so 5 of these 6 train at once and the 6th waits.
	Military.queue_training(town, "footman", 6)
	Military.advance_training(town, 4.01)
	assert_eq(int(town.units["footman"]), 9, "five of six footmen trained in parallel")
	Military.cancel_training(town, "barracks", 0)
	assert_almost_eq(float(Treasury.total_silver(town)), 3000.0 - 350.0, 0.01, "the one waiting unit's silver refunded")
	assert_almost_eq(float(town.stock["iron"]), 300.0 - 15.0, 0.01)


func test_queue_completes_in_train_time() -> void:
	Military.queue_training(town, "spearman", 2)
	Military.advance_training(town, 3.9)
	assert_false(town.units.has("spearman"))
	var done: Array[Dictionary] = Military.advance_training(town, 0.2)
	assert_eq(int(town.units["spearman"]), 2, "both units trained on their own timer")
	assert_eq(done.size(), 1)
	assert_eq(int(done[0]["count"]), 2)
	assert_eq(String(done[0]["spawn_to"]), "")
	assert_true(Military.queue_of(town, "barracks").is_empty())


func test_one_unit_batches_can_fill_l2_and_l3_slots() -> void:
	# The old 5-batch cap blocked L2/L3 (10/15 slots) when training as 1-unit
	# batches. The waiting-list cap is now 30, so those slots can all run.
	town.set_level("barracks", 2)
	for i: int in 10:
		assert_true(Military.queue_training(town, "footman", 1), "L2 accepts 10 one-unit batches")
	Military.advance_training(town, 4.1)
	# Start garrison is 4 footmen; 10 trained in one 4 s window.
	assert_eq(int(town.units["footman"]), 14, "all 10 L2 slots ran at once")
	assert_true(Military.queue_of(town, "barracks").is_empty())
	town.units["footman"] = 4
	town.set_level("barracks", 3)
	for i: int in 15:
		assert_true(Military.queue_training(town, "footman", 1), "L3 accepts 15 one-unit batches")
	# Barracks L3 train_time_mult is 0.75, so a footman is 3 s.
	Military.advance_training(town, 3.1)
	assert_eq(int(town.units["footman"]), 19, "all 15 L3 slots ran at once")
	assert_true(Military.queue_of(town, "barracks").is_empty())
	assert_eq(Military.train_block_reason(town, "footman", 1), "", "cap 30 is not yet full")


func test_batch_waiting_list_cap_is_thirty() -> void:
	for i: int in 30:
		assert_true(Military.queue_training(town, "footman", 1))
	assert_eq(Military.train_block_reason(town, "spearman", 1), "Queue full")


func test_halved_train_times_live_in_data() -> void:
	var expected: Dictionary = {
		"footman": 4.0, "spearman": 4.0, "slinger": 4.0, "bowman": 5.0,
		"trained_footman": 8.0, "trained_spearman": 8.0,
		"crossbowman": 9.0, "skilled_bowman": 9.0,
		"skilled_arbalest": 13.0, "catapult": 20.0, "siege_engine": 30.0,
	}
	for u: String in expected:
		assert_eq(float(Defs.unit(u)["train_time"]), float(expected[u]), u)


func test_parallel_slots_are_data_driven_by_building_level() -> void:
	assert_eq(Military.train_slots(town, "barracks"), 5, "Barracks L1")
	town.set_level("barracks", 2)
	assert_eq(Military.train_slots(town, "barracks"), 10, "Barracks L2")
	town.set_level("barracks", 3)
	assert_eq(Military.train_slots(town, "barracks"), 15, "Barracks L3")
	town.set_level("archery_range", 2)
	assert_eq(Military.train_slots(town, "archery_range"), 10)
	town.set_level("siege_workshop", 2)
	assert_eq(Military.train_slots(town, "siege_workshop"), 10)
	assert_eq(Military.train_slots(town, "barracks"), 15, "building queues do not share slots")


func test_sixth_unit_waits_for_a_free_slot() -> void:
	Military.queue_training(town, "footman", 6)
	Military.advance_training(town, 4.01)
	assert_eq(int(town.units["footman"]), 9, "5 slots at L1")
	var q: Array = Military.queue_of(town, "barracks")
	assert_eq(q.size(), 1)
	assert_eq(int(q[0]["count"]), 1, "the extra unit waits")
	Military.advance_training(town, 4.01)
	assert_eq(int(town.units["footman"]), 10, "the waiting unit starts when a slot frees")
	assert_true(Military.queue_of(town, "barracks").is_empty())


func test_higher_building_level_trains_faster() -> void:
	assert_almost_eq(Military.unit_train_time(town, "footman"), 4.0, 0.001)
	town.set_level("barracks", 3)
	assert_almost_eq(Military.unit_train_time(town, "footman"), 3.0, 0.001, "Barracks L3: -25%")
	assert_almost_eq(Military.unit_train_time(town, "trained_footman"), 6.0, 0.001)


func test_no_barracks_no_training() -> void:
	town.set_level("barracks", 0)
	assert_eq(Military.train_block_reason(town, "footman", 1), "Needs Barracks 1")
	town.set_level("barracks", 1)
	assert_eq(Military.train_block_reason(town, "footman", 40), "", "no population cap any more")


func test_grain_upkeep_rises_with_army() -> void:
	var before: float = Economy.upkeep(town)
	Military.queue_training(town, "footman", 2)
	Military.advance_training(town, 16.0)
	assert_almost_eq(Economy.upkeep(town), before + 1.2, 0.001)
	town.away = {"catapult": 1}
	assert_almost_eq(Economy.upkeep(town), before + 3.2, 0.001, "catapult: 2 grain/min")


func test_gold_wages_only_on_skilled_and_siege_units() -> void:
	assert_almost_eq(Economy.gold_upkeep(town), 0.0, 0.001, "footmen draw no wages")
	town.units["trained_footman"] = 2
	town.units["catapult"] = 1
	assert_almost_eq(Economy.gold_upkeep(town), 5.0, 0.001, "2 x 1s + 3s")
	town.away = {"siege_engine": 2}
	assert_almost_eq(Economy.gold_upkeep(town), 17.0, 0.001, "away units still draw wages")


func test_gold_at_zero_blocks_training_and_lowers_wage_damage() -> void:
	var base: Dictionary = Military.combatant_stats("trained_footman", town)
	town.stock["gold"] = 0
	town.stock["silver"] = 0
	var unpaid: Dictionary = Military.combatant_stats("trained_footman", town)
	assert_almost_eq(float(unpaid["damage_avg"]), float(base["damage_avg"]) * 0.7, 0.001)
	assert_true(bool(unpaid["wages_unpaid"]))
	assert_almost_eq(float(Military.combatant_stats("footman", town)["damage_avg"]),
		(float(Defs.unit("footman")["damage_min"]) + float(Defs.unit("footman")["damage_max"])) / 2.0, 0.001,
		"cheap units draw no wages, so they keep full damage")
	town.stock["gold"] = 10
	town.stock["silver"] = 0
	assert_eq(Military.train_block_reason(town, "footman", 1), "")
	town.stock["gold"] = 0
	town.stock["silver"] = 0
	assert_eq(Military.train_block_reason(town, "footman", 1), "No money")


func test_research_needs_blacksmith_level_and_costs_scale() -> void:
	assert_eq(Military.research_block_reason(town, "weapons"), "Needs Blacksmith 1")
	town.set_level("blacksmith", 1)
	assert_true(Military.start_research(town, "weapons"))
	assert_almost_eq(float(town.stock["iron"]), 300.0 - 20.0, 0.01)
	assert_false(Military.research_cost(1).has("gold"), "Blacksmith research never costs gold")
	assert_eq(Military.research_block_reason(town, "armour"), "Research busy")
	Military.advance_research(town, 60.0)
	assert_eq(Military.tier(town, "weapons"), 1)
	assert_eq(Military.research_block_reason(town, "weapons"), "Needs Blacksmith 2")
	assert_eq(Military.research_cost(2)["iron"], 36.0)
	assert_false(Military.research_cost(3).has("gold"))


func test_tools_research_sets_tool_tiers() -> void:
	town.set_level("blacksmith", 1)
	Military.start_research(town, "tools")
	Military.advance_research(town, 60.0)
	assert_eq(town.tools, {"axes": 1, "picks": 1, "ploughs": 1})
	assert_almost_eq(Economy.tool_multiplier(town, "wood"), 1.15, 0.001)


func test_burned_barracks_cannot_train() -> void:
	var i: int = town.plots_of("barracks")[0]
	town.plots[i]["burned"] = true
	assert_eq(Military.train_block_reason(town, "footman", 1), "Needs Barracks 1")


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

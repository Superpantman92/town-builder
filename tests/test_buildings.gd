extends GutTest

var town: Town


func before_each() -> void:
	town = Town.create_start("t", "Test", "player", Color.BLUE)


func _rich() -> void:
	for r: String in Defs.RESOURCE_IDS:
		town.stock[r] = 100000.0


func test_start_state() -> void:
	assert_eq(town.level("town_hall"), 1)
	assert_eq(town.level("wall"), 0)
	assert_eq(town.level("barracks"), 1)
	assert_eq(town.level("warehouse"), 1)
	assert_eq(town.level("granary"), 1)
	assert_eq(town.level("houses"), 2)
	for w: String in Defs.ids_of_kind("workshop"):
		assert_eq(town.level(w), 0, w)
	assert_eq(town.fields.size(), 8)
	for f: String in Defs.ids_of_kind("field"):
		assert_eq(town.plots_of(f).size(), 2, f)
	for p: Dictionary in town.fields:
		assert_eq(int(p["level"]), 1)
		assert_false(p["burned"])
	for r: String in ["wood", "stone", "iron", "grain"]:
		assert_eq(float(town.stock[r]), 50.0, r)
	assert_eq(float(town.stock["gold"]), 20.0)
	assert_eq(town.units, {"footman": 6})


func test_cost_formula() -> void:
	var base: Dictionary = Defs.building("barracks")["base_cost"]
	var cost: Dictionary = town.upgrade_cost("barracks")
	assert_eq(float(cost["wood"]), roundf(float(base["wood"]) * 1.6))
	var wall: Dictionary = town.upgrade_cost("wall")
	assert_eq(float(wall["stone"]), float(Defs.building("wall")["base_cost"]["stone"]))


func test_build_time_formula() -> void:
	assert_almost_eq(Economy.build_time(0, 0), 12.0, 0.001)
	assert_almost_eq(Economy.build_time(2, 0), 27.0, 0.001)
	assert_almost_eq(Economy.build_time(1, 1), 18.0 / 1.1, 0.001)
	assert_almost_eq(town.upgrade_time("field:0"), 18.0 / 1.1, 0.001)


func test_market_is_available_at_town_hall_1_and_cheap() -> void:
	_rich()
	assert_eq(town.upgrade_block_reason("market"), "")
	assert_true(town.can_upgrade("market"))
	var cost: Dictionary = town.upgrade_cost("market")
	assert_eq(float(cost["wood"]), 6.0)
	assert_eq(float(cost["stone"]), 4.0)
	assert_eq(float(cost["iron"]), 3.0)
	assert_eq(float(cost["grain"]), 4.0)


func test_upgrade_deducts_and_completes() -> void:
	var cost: Dictionary = town.upgrade_cost("field:0")
	assert_true(town.start_upgrade("field:0"))
	assert_eq(float(town.stock["wood"]), 50.0 - float(cost["wood"]))
	assert_eq(town.queue.size(), 1)
	var t: float = float(town.queue[0]["time_total"])
	assert_eq(town.advance_queue(t - 0.5).size(), 0)
	assert_eq(int(town.fields[0]["level"]), 1)
	assert_eq(town.advance_queue(1.0).size(), 1)
	assert_eq(int(town.fields[0]["level"]), 2)
	assert_eq(town.queue.size(), 0)


func test_queue_limit_and_town_hall_3_slot() -> void:
	_rich()
	assert_eq(town.queue_slots(), 1)
	assert_true(town.start_upgrade("field:0"))
	assert_eq(town.upgrade_block_reason("field:1"), "Build queue full")
	town.queue.clear()
	town.set_level("town_hall", 3)
	town.set_level("houses", 10)
	assert_eq(town.queue_slots(), 2)
	assert_true(town.start_upgrade("field:0"))
	assert_true(town.start_upgrade("field:1"))
	assert_false(town.start_upgrade("field:2"))


func test_not_enough_resources() -> void:
	town.stock["wood"] = 0.0
	assert_eq(town.upgrade_block_reason("barracks"), "Not enough resources")
	assert_false(town.start_upgrade("barracks"))
	assert_eq(town.queue.size(), 0)


func test_town_hall_caps_levels() -> void:
	_rich()
	town.set_level("barracks", 2)
	assert_eq(town.upgrade_block_reason("barracks"), "Needs Town Hall 2")
	town.set_level("town_hall", 2)
	assert_true(town.can_upgrade("barracks"))


func test_building_requirements() -> void:
	_rich()
	town.set_level("town_hall", 2)
	assert_eq(town.upgrade_block_reason("siege_workshop"), "Needs Town Hall 3")
	assert_eq(town.upgrade_block_reason("hideout"), "Needs Warehouse 3")
	town.set_level("town_hall", 3)
	assert_eq(town.upgrade_block_reason("siege_workshop"), "Needs Barracks 2")
	town.set_level("barracks", 2)
	assert_true(town.can_upgrade("siege_workshop"))


func test_workshop_needs_both_fields_at_level_2() -> void:
	_rich()
	assert_string_contains(town.upgrade_block_reason("sawmill"), "Woodcutter")
	var plots: Array[int] = town.plots_of("woodcutter")
	town.fields[plots[0]]["level"] = 2
	assert_string_contains(town.upgrade_block_reason("sawmill"), "Woodcutter")
	town.fields[plots[1]]["level"] = 2
	assert_true(town.can_upgrade("sawmill"))


func test_pop_cap_blocks_inner_but_not_houses() -> void:
	_rich()
	town.set_level("town_hall", 2)
	town.units["footman"] = 26
	assert_eq(town.upgrade_block_reason("barracks"), "Needs more Houses")
	assert_true(town.can_upgrade("houses"))
	assert_true(town.can_upgrade("field:0"))


func test_max_level() -> void:
	_rich()
	town.set_level("town_hall", 5)
	assert_eq(town.upgrade_block_reason("town_hall"), "Max level")
	town.fields[0]["level"] = 10
	assert_eq(town.upgrade_block_reason("field:0"), "Max level")

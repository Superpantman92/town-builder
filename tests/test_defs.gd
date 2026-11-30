extends GutTest

const EXPECTED_BUILDINGS: Array[String] = [
	"town_hall", "wall", "woodcutter", "quarry", "iron_mine", "farm",
	"sawmill", "stonemason", "foundry", "mill",
	"barracks", "archery_range", "siege_workshop", "blacksmith", "market", "embassy",
	"watchtower", "storehouse",
]


func test_resources_load() -> void:
	for r: String in ["wood", "stone", "iron", "grain", "gold"]:
		assert_true(Defs.resources.has(r), r)


func test_every_building_is_defined_with_a_cost_and_time_per_level() -> void:
	assert_eq(Defs.building_order.size(), EXPECTED_BUILDINGS.size())
	for id: String in EXPECTED_BUILDINGS:
		var b: Dictionary = Defs.building(id)
		assert_false(b.is_empty(), id)
		if b.is_empty():
			continue
		assert_true(int(b["max_level"]) >= 1, id)
		assert_eq((b["levels"] as Array).size(), int(b["max_level"]), id)
		for lv: int in range(1, int(b["max_level"]) + 1):
			assert_true(Defs.level_def(id, lv).has("cost"), "%s L%d cost" % [id, lv])
			assert_true(Defs.level_def(id, lv).has("time"), "%s L%d time" % [id, lv])


func test_only_town_hall_and_wall_skip_plots() -> void:
	assert_eq(Defs.plot_building_ids().size(), EXPECTED_BUILDINGS.size() - 2)
	assert_false(Defs.plot_building_ids().has("town_hall"))
	assert_false(Defs.plot_building_ids().has("wall"))
	assert_eq(int(Defs.econ("plots")["inside"]), 8)
	assert_eq(int(Defs.econ("plots")["outside"]), 12)


func test_speeds_are_1_2_4() -> void:
	assert_eq(Game.SPEEDS, [1.0, 2.0, 4.0] as Array[float])


func test_all_eleven_units_load_and_validate() -> void:
	assert_eq(Defs.unit_order.size(), 11)
	assert_eq(Defs.validate_units(), [] as Array[String])


func test_unit_stats_match_gdd() -> void:
	var f: Dictionary = Defs.unit("footman")
	assert_eq(int(f["hp"]), 100)
	assert_eq(int(f["armour"]), 2)
	assert_eq(int(f["cost"]["silver"]), 70, "early soldiers cost silver (10s = 1g)")
	assert_eq(int(f["cost"]["iron"]), 3)
	assert_eq(int(f["cost"]["wood"]), 0)
	assert_eq(int(f["carry"]), 4)
	assert_almost_eq(float(f["upkeep"]), 0.6, 0.001)
	assert_almost_eq(float(f["gold_upkeep"]), 0.0, 0.001)
	assert_almost_eq(float(f["train_time"]), 4.0, 0.001)
	var xbow: Dictionary = Defs.unit("crossbowman")
	assert_eq(float(xbow["attack_interval"]), 2.5)
	assert_eq(int(xbow["requires"]["archery_range"]), 2)
	assert_eq(Treasury.cost_silver(xbow["cost"]), 300, "30g = 300s")
	assert_almost_eq(float(xbow["gold_upkeep"]), 1.5, 0.001)
	var ram: Dictionary = Defs.unit("siege_engine")
	assert_almost_eq(float(ram["upkeep"]), 3.0, 0.001)
	assert_almost_eq(float(ram["gold_upkeep"]), 6.0, 0.001)
	assert_eq(float(ram["speed"]), 2.5)
	assert_true(ram["flags"]["structures_only"])
	assert_eq(float(Defs.unit("skilled_arbalest")["flags"]["armour_pierce"]), 0.5)

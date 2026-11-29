extends GutTest

const EXPECTED_BUILDINGS: Array[String] = [
	"town_hall", "houses", "warehouse", "granary", "hideout", "wall", "barracks",
	"archery_range", "siege_workshop", "blacksmith", "watchtower", "market", "embassy",
	"sawmill", "masonry", "foundry", "mill",
	"woodcutter", "quarry", "iron_mine", "farm",
]


func test_resources_load() -> void:
	for r: String in ["wood", "stone", "iron", "grain", "gold"]:
		assert_true(Defs.resources.has(r), r)


func test_every_building_is_defined() -> void:
	for id: String in EXPECTED_BUILDINGS:
		var b: Dictionary = Defs.building(id)
		assert_false(b.is_empty(), id)
		if b.is_empty():
			continue
		assert_true(b["location"] in ["inside", "outside"], id)
		assert_true(int(b["max_level"]) >= 1, id)
		for r: String in ["wood", "stone", "iron", "grain"]:
			assert_true((b["base_cost"] as Dictionary).has(r), "%s cost %s" % [id, r])
		for req: String in (b["requires"] as Dictionary):
			assert_true(Defs.buildings.has(req), "%s requires %s" % [id, req])


func test_fields_are_outside_and_workshops_link_fields() -> void:
	assert_eq(Defs.ids_of_kind("field").size(), 4)
	for id: String in Defs.ids_of_kind("field"):
		assert_eq(Defs.building(id)["location"], "outside")
	assert_eq(Defs.ids_of_kind("workshop").size(), 4)
	for id: String in Defs.ids_of_kind("workshop"):
		var field: String = Defs.building(id)["field"]
		assert_eq(Defs.building(field)["kind"], "field")
		assert_eq(Defs.building(field)["resource"], Defs.building(id)["resource"])


func test_all_ten_units_load_and_validate() -> void:
	assert_eq(Defs.unit_order.size(), 10)
	assert_eq(Defs.validate_units(), [] as Array[String])


func test_unit_stats_match_gdd() -> void:
	var f: Dictionary = Defs.unit("footman")
	assert_eq(int(f["hp"]), 100)
	assert_eq(int(f["armour"]), 2)
	assert_eq(int(f["cost"]["wood"]), 4)
	assert_eq(int(f["carry"]), 4)
	assert_almost_eq(float(f["upkeep"]), 0.1, 0.001)
	var xbow: Dictionary = Defs.unit("crossbowman")
	assert_eq(float(xbow["attack_interval"]), 2.5)
	assert_eq(int(xbow["requires"]["blacksmith"]), 2)
	assert_eq(int(xbow["cost"]["gold"]), 1)
	var ram: Dictionary = Defs.unit("siege_engine")
	assert_almost_eq(float(ram["upkeep"]), 0.4, 0.001)
	assert_eq(float(ram["speed"]), 2.5)
	assert_true(ram["flags"]["structures_only"])
	assert_eq(float(Defs.unit("skilled_arbalest")["flags"]["armour_pierce"]), 0.5)

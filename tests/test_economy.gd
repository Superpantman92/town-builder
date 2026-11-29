extends GutTest

var town: Town
var rng := RandomNumberGenerator.new()


func before_each() -> void:
	town = Town.create_start("t", "Test", "player", Color.BLUE)
	rng.seed = 7


func test_field_rate_formula() -> void:
	assert_almost_eq(Economy.field_rate(1), 1.6, 0.001)
	assert_almost_eq(Economy.field_rate(2), 2.16, 0.001)
	assert_almost_eq(Economy.field_rate(10), 1.6 * pow(1.35, 9), 0.001)
	assert_eq(Economy.field_rate(5, true), 0.0)
	assert_eq(Economy.field_rate(0), 0.0)


func test_workshop_rate_matches_fields_when_maxed() -> void:
	var rates: Array[float] = [10.0, 20.0]
	assert_eq(Economy.workshop_rate(0, rates), 0.0)
	assert_almost_eq(Economy.workshop_rate(1, rates), 15.0, 0.001)
	assert_almost_eq(Economy.workshop_rate(2, rates), 30.0, 0.001)
	assert_almost_eq(Economy.workshop_rate(5, rates), 30.0, 0.001)


func test_start_production_is_fields_only() -> void:
	var p: Dictionary = Economy.production(town)
	for r: String in Economy.PRODUCED:
		assert_almost_eq(float(p[r]), 3.2, 0.001, r)


func test_workshop_adds_to_production() -> void:
	town.set_level("sawmill", 1)
	assert_almost_eq(float(Economy.production(town)["wood"]), 4.8, 0.001)
	town.set_level("sawmill", 2)
	assert_almost_eq(float(Economy.production(town)["wood"]), 6.4, 0.001)


func test_burned_field_produces_nothing() -> void:
	town.fields[town.plots_of("quarry")[0]]["burned"] = true
	assert_almost_eq(float(Economy.production(town)["stone"]), 1.6, 0.001)


func test_tools_bonus() -> void:
	town.tools["axes"] = 1
	town.tools["picks"] = 3
	var p: Dictionary = Economy.production(town)
	assert_almost_eq(float(p["wood"]), 3.68, 0.001)
	assert_almost_eq(float(p["stone"]), 4.64, 0.001)
	assert_almost_eq(float(p["iron"]), 4.64, 0.001)
	assert_almost_eq(float(p["grain"]), 3.2, 0.001)


func test_upkeep_and_grain_net() -> void:
	assert_almost_eq(Economy.upkeep(town), 0.6, 0.001)
	assert_almost_eq(float(Economy.net_rates(town)["grain"]), 2.6, 0.001)


func test_population_and_cap() -> void:
	# 6 building levels x 2 + 6 footmen.
	assert_eq(Economy.population(town), 18)
	assert_eq(Economy.pop_cap(town), 40)


func test_taxes_and_grain_bonus() -> void:
	assert_almost_eq(Economy.taxes(town, -1.0), 0.18, 0.001)
	assert_almost_eq(Economy.taxes(town, 1.0), 0.18 * 1.2, 0.001)
	assert_almost_eq(float(Economy.net_rates(town)["gold"]), 0.18 * 1.2, 0.001)


func test_caps() -> void:
	assert_almost_eq(Economy.storage_cap(1), 112.0, 0.001)
	assert_almost_eq(Economy.cap(town, "wood"), 112.0, 0.001)
	assert_eq(Economy.cap(town, "gold"), INF)


func test_tick_adds_and_caps_stock() -> void:
	Economy.tick(town, 60.0, rng)
	assert_almost_eq(float(town.stock["wood"]), 53.2, 0.001)
	assert_almost_eq(float(town.stock["grain"]), 52.6, 0.001)
	town.stock["wood"] = 111.5
	Economy.tick(town, 60.0, rng)
	assert_almost_eq(float(town.stock["wood"]), 112.0, 0.001)
	town.stock["gold"] = 100000.0
	Economy.tick(town, 60.0, rng)
	assert_gt(float(town.stock["gold"]), 100000.0)


func test_desertion_at_zero_grain() -> void:
	for p: Dictionary in town.fields:
		if p["type"] == "farm":
			p["burned"] = true
	town.stock["grain"] = 0.0
	var gone: Array[String] = Economy.tick(town, 9.0, rng)
	assert_eq(gone.size(), 0)
	gone = Economy.tick(town, 1.0, rng)
	assert_eq(gone, ["footman"] as Array[String])
	assert_eq(town.unit_count(), 5)
	gone = Economy.tick(town, 25.0, rng)
	assert_eq(gone.size(), 2)
	assert_eq(town.unit_count(), 3)

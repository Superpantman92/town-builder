extends GutTest
## Build Population (issue #144): citizens are a production workforce that
## eats grain. The bonus stacks on the fort bonus, civilian upkeep hits net
## grain, and a shortage cuts the bonus first and then starves citizens one
## at a time.

var town: Town
var rng := RandomNumberGenerator.new()
var pop_def: Dictionary


func before_each() -> void:
	town = Town.create_start("t", "Test", "player", Color.BLUE)
	town.units = {}
	town.away = {}
	rng.seed = 7
	pop_def = Defs.econ("population")


func _put(building: String, lv: int) -> int:
	for i: int in town.plots.size():
		if town.plots[i]["building"] == "" and bool(town.plots[i]["inside"]):
			town.plots[i]["building"] = building
			town.plots[i]["level"] = lv
			return i
	return -1


func _base(building: String, r: String) -> float:
	return float(Economy.base_output(building, 1)[r])


func test_population_data_has_no_silver_tax() -> void:
	assert_false(pop_def.has("taxes_silver_per_min"), "citizens no longer pay a silver tax")
	assert_almost_eq(float(pop_def["bonus_per_pop"]), 0.02, 0.0001)
	assert_almost_eq(float(pop_def["grain_upkeep_per_min"]), 2.0, 0.0001)
	town.set_level("town_hall", 2)
	var taxes: float = Economy.taxes(town)
	town.population = 30
	assert_almost_eq(Economy.taxes(town), taxes, 0.0001, "Town Hall taxes are unchanged by population")


func test_bonus_scales_with_population_on_every_material() -> void:
	_put("woodcutter", 1)
	_put("quarry", 1)
	_put("farm", 1)
	town.stock["grain"] = 500.0
	var before: Dictionary = Economy.production(town)
	for n: int in [10, 25, 50]:
		town.population = n
		var bonus: float = float(pop_def["bonus_per_pop"]) * n
		assert_almost_eq(Economy.population_bonus(town), bonus, 0.0001, "bonus at %d" % n)
		var p: Dictionary = Economy.production(town)
		for r: String in ["wood", "stone", "grain"]:
			assert_almost_eq(float(p[r]), float(before[r]) * (1.0 + bonus), 0.001, "%s at %d citizens" % [r, n])
	assert_almost_eq(Economy.population_bonus(town), 1.0, 0.0001, "50 citizens = +100%")


func test_bonus_stacks_with_fort_bonus_without_overwriting_it() -> void:
	_put("woodcutter", 1)
	town.stock["grain"] = 500.0
	town.production_bonus = 0.1
	town.population = 10
	var wood: float = float(Economy.production(town)["wood"])
	assert_almost_eq(wood, _base("woodcutter", "wood") * 1.1 * 1.2, 0.001, "fort +10% times population +20%")
	assert_almost_eq(town.production_bonus, 0.1, 0.0001, "the fort bonus field is untouched")


func test_population_does_not_boost_gold() -> void:
	var i: int = _put("sawmill", 1)
	if i < 0 or not Economy.base_output("sawmill", 1).has("gold"):
		pass_test("no gold building to compare")
		return
	town.stock["grain"] = 500.0
	var gold: float = float(Economy.production(town)["gold"])
	town.population = 20
	assert_almost_eq(float(Economy.production(town)["gold"]), gold, 0.0001)


func test_grain_upkeep_rises_with_population_and_hits_net() -> void:
	_put("farm", 1)
	town.stock["grain"] = 500.0
	town.units = {"footman": 5}
	var unit_upkeep: float = Economy.upkeep(town)
	for n: int in [0, 10, 22, 50]:
		town.population = n
		var upkeep: float = 2.0 * n
		assert_almost_eq(Economy.civilian_upkeep(town), upkeep, 0.0001, "upkeep at %d" % n)
		var grain_in: float = _base("farm", "grain") * (1.0 + 0.02 * n)
		assert_almost_eq(float(Economy.net_rates(town)["grain"]), grain_in - unit_upkeep - upkeep, 0.001, "net grain at %d" % n)
	assert_almost_eq(Economy.upkeep(town), unit_upkeep, 0.0001, "unit upkeep is separate and unchanged")


func test_bonus_drops_to_zero_with_no_grain_at_all() -> void:
	_put("woodcutter", 1)
	town.population = 10
	town.stock["grain"] = 0.0
	assert_eq(Economy.food_share(town), 0.0)
	assert_eq(Economy.population_bonus(town), 0.0, "no food, no bonus")
	assert_almost_eq(float(Economy.production(town)["wood"]), _base("woodcutter", "wood"), 0.001)
	assert_almost_eq(float(Economy.net_rates(town)["grain"]), 0.0, 0.0001, "nothing left to eat")
	town.stock["grain"] = 10.0
	assert_almost_eq(Economy.population_bonus(town), 0.2, 0.0001, "full bonus while the granary holds grain")


func test_partial_shortage_scales_bonus_to_the_food_covered() -> void:
	_put("farm", 1)
	_put("woodcutter", 1)
	town.population = 50
	town.stock["grain"] = 0.0
	var b: float = _base("farm", "grain")
	var need: float = 50.0 * float(pop_def["grain_upkeep_per_min"])
	# Fully fed: b * 2 - need < 0, so the citizens are short.
	assert_lt(b * 2.0 - need, 0.0)
	var share: float = Economy.food_share(town)
	assert_gt(share, 0.0)
	assert_lt(share, 1.0)
	assert_almost_eq(share, b / (b + need - 2.0 * b), 0.0001)
	assert_almost_eq(Economy.population_bonus(town), share, 0.0001, "bonus = full +100% times the share")
	assert_almost_eq(float(Economy.net_rates(town)["grain"]), 0.0, 0.0001, "grain in equals grain eaten")
	var r: Dictionary = InfoText.population_readout(town)
	assert_eq(r["status"], "short")
	assert_almost_eq(float(r["bonus"]), share, 0.0001, "the readout shows the applied bonus")
	town.population = 5
	assert_eq(Economy.food_share(town), 1.0, "a small workforce is fully fed by the farm")
	assert_eq(InfoText.population_readout(town)["status"], "ok")


func test_starvation_is_slow_one_citizen_at_a_time() -> void:
	town.population = 10
	town.stock["grain"] = 0.0
	var interval: float = float(pop_def["starve_interval_s"])
	assert_gte(interval, 60.0, "a generous interval")
	var t: float = 0.0
	while t < interval - 1.0:
		Economy.tick(town, 1.0, rng)
		t += 1.0
	assert_eq(town.population, 10, "nobody starves before the interval")
	Economy.tick(town, 2.0, rng)
	assert_eq(town.population, 9, "one citizen after one interval")
	for _i: int in int(interval):
		Economy.tick(town, 1.0, rng)
	assert_eq(town.population, 8, "one more per interval, never the whole town")
	town.stock["grain"] = 50.0
	Economy.tick(town, interval * 0.5, rng)
	assert_eq(town.starve_timer, 0.0, "food back resets the timer")
	assert_eq(town.population, 8)


func test_citizens_stop_starving_once_food_covers_them() -> void:
	_put("farm", 1)
	town.population = 50
	town.stock["grain"] = 0.0
	for _i: int in 7200:
		Economy.tick(town, 1.0, rng)
	assert_gt(town.population, 0, "the town is never wiped")
	assert_eq(Economy.food_share(town), 1.0, "population settles where the farm feeds it")
	var settled: int = town.population
	for _i: int in 600:
		Economy.tick(town, 1.0, rng)
	assert_gte(town.population, settled, "no more starving once fed")


func test_units_eat_first_and_citizens_never_cause_desertion() -> void:
	_put("farm", 1)
	town.units = {"footman": 5}
	town.population = 50
	town.stock["grain"] = 0.0
	assert_lt(Economy.upkeep(town), _base("farm", "grain"), "the farm feeds the units")
	var deserted: Array[String] = []
	for _i: int in 300:
		deserted.append_array(Economy.tick(town, 1.0, rng))
	assert_eq(deserted.size(), 0, "hungry citizens do not make soldiers desert")
	assert_eq(int(town.units["footman"]), 5)
	assert_lt(town.population, 50, "the citizens go short instead")

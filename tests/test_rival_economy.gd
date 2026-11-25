extends GutTest

var economy: RivalEconomy


func before_each() -> void:
	economy = RivalEconomy.new()


func test_all_six_sites_use_their_personality_and_population_to_produce_goods() -> void:
	var stock_per_personality: Array[Array] = [[20, 1, 1], [1, 16, 1], [1, 1, 12]]
	assert_eq(economy.towns.size(), 6)
	economy.advance(300.0)
	for index: int in economy.towns.size():
		var town: RivalTown = economy.towns[index]
		assert_eq(town.site_index, index + 1)
		assert_eq(town.name, LumbriaMap.TOWN_SITES[town.site_index]["name"])
		assert_eq(town.personality, index % 3, town.name)
		assert_eq(town.main_good, RivalTown.GOODS[index % 3], town.name)
		assert_eq(town.population, 4, town.name)
		for good_index: int in RivalTown.GOODS.size():
			assert_eq(town.stock[RivalTown.GOODS[good_index]], stock_per_personality[index % 3][good_index],
				town.name)


func test_fractional_production_carries_between_short_ticks() -> void:
	var town: RivalTown = economy.towns[0]
	for tick: int in 149:
		economy.advance(0.1, 20.0)
	assert_eq(town.stock[BankMarket.PLANKS], 14)
	assert_eq(town.stock[BankMarket.SLABS], 0)
	economy.advance(0.1, 20.0)
	assert_eq(town.stock[BankMarket.PLANKS], 15)
	economy.advance(5.0, 20.0)
	assert_eq(town.stock[BankMarket.PLANKS], 20)
	assert_eq(town.stock[BankMarket.SLABS], 1)
	assert_eq(town.stock[BankMarket.INGOTS], 1)


func test_population_grows_once_at_each_close_at_the_gold_threshold_and_stops_at_sixteen() -> void:
	var town: RivalTown = economy.towns[0]
	town.gold = 159
	economy.advance(300.0)
	economy.finish_day()
	assert_eq(town.population, 4)

	town.gold = 160
	economy.advance(300.0)
	assert_eq(town.population, 4)
	economy.finish_day()
	assert_eq(town.population, 5)
	assert_eq(town.gold, 160)
	var planks: int = town.stock[BankMarket.PLANKS]
	economy.advance(300.0)
	economy.finish_day()
	assert_eq(town.population, 5)
	assert_eq(town.stock[BankMarket.PLANKS] - planks, 25)

	town.gold = 1000
	for day: int in 20:
		var previous: int = town.population
		economy.advance(300.0)
		economy.finish_day()
		assert_eq(town.population, mini(16, previous + 1))
	assert_eq(town.population, 16)


func test_mood_reflects_daily_gold_trend_and_only_visible_changes_send_updates() -> void:
	var town: RivalTown = economy.towns[0]
	var updates: Array[String] = []
	economy.town_changed.connect(func(changed: RivalTown) -> void: updates.append(changed.mood))
	economy.finish_day()
	assert_eq(updates, [])

	town.gold = 10
	economy.finish_day()
	assert_eq(town.mood, "Thriving")
	town.gold = 5
	economy.finish_day()
	assert_eq(town.mood, "Struggling")
	economy.finish_day()
	assert_eq(updates, ["Thriving", "Struggling", "Steady"])

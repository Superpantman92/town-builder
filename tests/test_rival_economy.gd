extends GutTest

const TRADE_SEED: int = 86

var economy: RivalEconomy


func before_each() -> void:
	economy = RivalEconomy.new(null, TRADE_SEED)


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


func test_closed_bank_allows_production_and_leaves_every_quote_and_balance_unchanged() -> void:
	var market: BankMarket = BankMarket.new()
	economy.bind_market(market, func() -> bool: return false)
	watch_signals(economy)
	economy.advance(299.0)
	assert_signal_not_emitted(economy, "traded")
	for town: RivalTown in economy.towns:
		assert_gt(town.stock[town.main_good], 0, town.name)
		assert_eq(town.gold, 0, town.name)
	for good: StringName in RivalTown.GOODS:
		assert_eq(market.stock_of(good), 20, String(good))


func test_quarry_sale_lowers_the_players_slab_quote_on_the_same_market() -> void:
	var market: BankMarket = _bind_open_market()
	var highcairn: RivalTown = economy.towns[1]
	highcairn.stock[BankMarket.SLABS] = 20
	highcairn.stock[BankMarket.PLANKS] = 2
	highcairn.stock[BankMarket.INGOTS] = 2
	var starting_quote: int = market.quote_sell(BankMarket.SLABS)
	watch_signals(economy)

	economy.advance(19.0)
	assert_signal_not_emitted(economy, "traded")
	economy.advance(21.0)
	assert_signal_emitted_with_parameters(economy, "traded", [highcairn, BankMarket.SLABS, 5, true])
	assert_eq(market.stock_of(BankMarket.SLABS), 25)
	assert_lt(market.quote_sell(BankMarket.SLABS), starting_quote)
	assert_eq(highcairn.gold, starting_quote * 5)
	assert_eq(highcairn.stock[BankMarket.SLABS], 17)


func test_rival_buys_only_what_it_can_afford_and_raises_the_players_quote() -> void:
	var market: BankMarket = _bind_open_market()
	var highcairn: RivalTown = economy.towns[1]
	market.buy(BankMarket.PLANKS)
	var price: int = market.quote_buy(BankMarket.PLANKS)
	highcairn.gold = price
	watch_signals(economy)
	economy.advance(40.0)
	assert_signal_emitted_with_parameters(economy, "traded", [highcairn, BankMarket.PLANKS, 1, false])
	assert_eq(highcairn.gold, 0)
	assert_eq(highcairn.stock[BankMarket.PLANKS], 1)
	assert_eq(market.stock_of(BankMarket.PLANKS), 18)
	assert_gt(market.quote_buy(BankMarket.PLANKS), price)


func test_rival_skips_an_expensive_purchase_and_a_sale_below_the_price_floor() -> void:
	var market: BankMarket = _bind_open_market()
	var highcairn: RivalTown = economy.towns[1]
	market.sell(BankMarket.SLABS, 6)
	market.buy(BankMarket.PLANKS, 5)
	highcairn.stock[BankMarket.SLABS] = 20
	highcairn.stock[BankMarket.INGOTS] = 2
	highcairn.gold = 100
	watch_signals(economy)
	economy.advance(40.0)
	assert_signal_not_emitted(economy, "traded")
	assert_eq(market.stock_of(BankMarket.SLABS), 26)
	assert_eq(market.stock_of(BankMarket.PLANKS), 15)
	assert_eq(highcairn.gold, 100)


func test_rival_skips_a_sale_if_the_full_batch_cannot_fit_in_bank_stock() -> void:
	var market: BankMarket = BankMarket.new(22)
	economy.bind_market(market, func() -> bool: return true)
	var highcairn: RivalTown = economy.towns[1]
	highcairn.stock[BankMarket.SLABS] = 20
	watch_signals(economy)
	economy.advance(40.0)
	assert_signal_not_emitted(economy, "traded")
	assert_eq(market.stock_of(BankMarket.SLABS), 20)
	assert_eq(highcairn.gold, 0)
	assert_eq(highcairn.stock[BankMarket.SLABS], 22)


func test_same_seed_replays_market_visits_across_different_tick_sizes() -> void:
	var market: BankMarket = _bind_open_market()
	var replay_market: BankMarket = BankMarket.new()
	var replay: RivalEconomy = RivalEconomy.new(null, TRADE_SEED)
	replay.bind_market(replay_market, func() -> bool: return true)
	var trades: Array[Array] = []
	var replay_trades: Array[Array] = []
	economy.traded.connect(_record_trade.bind(trades))
	replay.traded.connect(_record_trade.bind(replay_trades))

	economy.advance(300.0)
	for tick: int in 300:
		replay.advance(1.0)

	assert_gt(trades.size(), 0)
	assert_eq(replay_trades, trades)
	for good: StringName in RivalTown.GOODS:
		assert_eq(replay_market.stock_of(good), market.stock_of(good))
		assert_between(market.stock_of(good), 0, BankMarket.STOCK_CAP)
	for index: int in economy.towns.size():
		var town: RivalTown = economy.towns[index]
		assert_eq(replay.towns[index].gold, town.gold)
		assert_gte(town.gold, 0)
		for good: StringName in RivalTown.GOODS:
			assert_eq(replay.towns[index].stock[good], town.stock[good])
			assert_gte(town.stock[good], 0)


func _bind_open_market() -> BankMarket:
	var market: BankMarket = BankMarket.new()
	economy.bind_market(market, func() -> bool: return true)
	return market


func _record_trade(town: RivalTown, good: StringName, amount: int, sold: bool, trades: Array[Array]) -> void:
	trades.append([town.site_index, good, amount, sold])

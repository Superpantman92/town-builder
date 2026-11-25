extends GutTest

var market: BankMarket


func before_each() -> void:
	market = BankMarket.new()


func test_reference_stock_and_starting_quotes() -> void:
	assert_eq(market.stock_of(BankMarket.PLANKS), 20)
	assert_eq(market.stock_of(BankMarket.SLABS), 20)
	assert_eq(market.stock_of(BankMarket.INGOTS), 20)
	assert_eq(market.quote_mid(BankMarket.PLANKS), 10.0)
	assert_eq(market.quote_mid(BankMarket.SLABS), 15.0)
	assert_eq(market.quote_mid(BankMarket.INGOTS), 30.0)
	assert_eq(market.quote_sell(BankMarket.PLANKS), 9)
	assert_eq(market.quote_sell(BankMarket.SLABS), 13)
	assert_eq(market.quote_sell(BankMarket.INGOTS), 27)
	assert_eq(market.quote_buy(BankMarket.PLANKS), 11)
	assert_eq(market.quote_buy(BankMarket.SLABS), 17)
	assert_eq(market.quote_buy(BankMarket.INGOTS), 33)


func test_sales_use_pre_trade_quotes_and_lower_prices() -> void:
	var good: StringName = BankMarket.INGOTS
	for expected_stock: int in range(21, 26):
		var quote: int = market.quote_sell(good)
		var mid: float = market.quote_mid(good)
		assert_eq(market.sell(good), quote)
		assert_eq(market.stock_of(good), expected_stock)
		assert_lt(market.quote_mid(good), mid)
	assert_eq(market.quote_sell(good), 21)
	assert_eq(market.stock_of(BankMarket.SLABS), 20)


func test_selling_ten_units_lowers_each_goods_quotes() -> void:
	for good: StringName in [BankMarket.PLANKS, BankMarket.SLABS, BankMarket.INGOTS]:
		var starting_mid: float = market.quote_mid(good)
		var starting_buy: int = market.quote_buy(good)
		var starting_sell: int = market.quote_sell(good)
		assert_gt(starting_sell, 1, String(good))
		assert_eq(market.sell(good, 10), 10 * starting_sell, String(good))
		assert_eq(market.stock_of(good), 30, String(good))
		assert_lt(market.quote_mid(good), starting_mid, String(good))
		assert_lt(market.quote_buy(good), starting_buy, String(good))
		assert_lt(market.quote_sell(good), starting_sell, String(good))


func test_buys_raise_prices_and_the_spread_stays_positive() -> void:
	var good: StringName = BankMarket.INGOTS
	for expected_stock: int in range(19, 0, -1):
		var buy_quote: int = market.quote_buy(good)
		assert_eq(market.buy(good), 1)
		assert_eq(market.stock_of(good), expected_stock)
		assert_gte(market.quote_buy(good), buy_quote)
		assert_gt(market.quote_buy(good), market.quote_sell(good))
	assert_eq(market.quote_buy(good), 83)


func test_clamps_and_stock_limits() -> void:
	var good: StringName = BankMarket.INGOTS
	assert_eq(market.buy(good, 21), 0)
	assert_eq(market.stock_of(good), 20)
	assert_eq(market.buy(good, 20), 20)
	assert_eq(market.buy(good), 0)
	assert_eq(market.stock_of(good), 0)
	assert_eq(market.quote_mid(good), 75.0)
	assert_eq(market.quote_sell(good), 67)
	assert_eq(market.quote_buy(good), 83)
	assert_eq(market.sell(good, BankMarket.STOCK_CAP + 1), 0)
	assert_eq(market.stock_of(good), 0)
	assert_eq(market.sell(good, BankMarket.STOCK_CAP), 67 * BankMarket.STOCK_CAP)
	assert_eq(market.sell(good), 0)
	assert_eq(market.stock_of(good), BankMarket.STOCK_CAP)
	assert_almost_eq(market.quote_mid(good), 12.0, 0.0001)
	assert_eq(market.quote_sell(good), 10)
	assert_eq(market.quote_buy(good), 14)


func test_drift_moves_each_good_toward_reference_stock() -> void:
	market.sell(BankMarket.INGOTS, 7)
	market.buy(BankMarket.PLANKS, 20)
	var ingot_mid: float = market.quote_mid(BankMarket.INGOTS)
	assert_false(market.advance(7.5))
	assert_eq(market.stock_of(BankMarket.INGOTS), 27)
	assert_true(market.advance(0.5))
	assert_eq(market.stock_of(BankMarket.INGOTS), 26)
	assert_gt(market.quote_mid(BankMarket.INGOTS), ingot_mid)
	assert_eq(market.stock_of(BankMarket.PLANKS), 1)
	assert_eq(market.stock_of(BankMarket.SLABS), 20)
	assert_true(market.advance(16.5))
	assert_eq(market.stock_of(BankMarket.INGOTS), 24)
	assert_eq(market.stock_of(BankMarket.PLANKS), 3)
	assert_true(market.advance(7.5))
	assert_eq(market.stock_of(BankMarket.INGOTS), 23)
	assert_eq(market.stock_of(BankMarket.PLANKS), 4)
	assert_true(market.advance(1000.0))
	assert_eq(market.quote_mid(BankMarket.INGOTS), 30.0)
	assert_eq(market.quote_mid(BankMarket.PLANKS), 10.0)
	assert_false(market.advance(8.0))


func test_catalog_contains_processed_goods_and_accepts_future_registration() -> void:
	for id: StringName in [&"logs", &"stone", &"ore", &"tools", &"weapons"]:
		assert_eq(market.quote_sell(id), 0)
		assert_eq(market.quote_buy(id), 0)
		assert_eq(market.sell(id), 0)
		assert_eq(market.buy(id), 0)
	assert_true(market.register_good(&"future_good", 12, 15))
	assert_eq(market.buy(&"future_good"), 1)
	assert_false(market.register_good(&"future_good", 10, 20))
	assert_eq(market.stock_of(&"future_good"), 14)
	assert_eq(market.sell(BankMarket.PLANKS, -1), 0)
	assert_eq(market.buy(BankMarket.PLANKS, 0), 0)
	assert_eq(market.stock_of(BankMarket.PLANKS), 20)


func test_custom_cap_drift_and_spread() -> void:
	market = BankMarket.new(5, 2.0, 0.0)
	assert_eq(market.stock_of(BankMarket.SLABS), 5)
	assert_eq(market.quote_sell(BankMarket.SLABS), 15)
	assert_eq(market.quote_buy(BankMarket.SLABS), 16)
	assert_eq(market.sell(BankMarket.SLABS), 0)
	assert_eq(market.buy(BankMarket.SLABS), 1)
	assert_true(market.advance(2.0))
	assert_eq(market.stock_of(BankMarket.SLABS), 5)

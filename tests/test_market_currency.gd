extends GutTest
## Gold / silver currency, shared market prices, trade-board fees and bonuses,
## and the silver unit table (docs/REDESIGN_ECONOMY_SLOTS.md section 11).

var town: Town


func before_each() -> void:
	Game.new_game(21)
	Game.ai_enabled = false
	Game.paused = true
	town = Game.player_town()


func after_each() -> void:
	Game.paused = false


func test_currency_format() -> void:
	assert_eq(Currency.format(0), "0s")
	assert_eq(Currency.format(5), "5s")
	assert_eq(Currency.format(10), "1g")
	assert_eq(Currency.format(25), "2g 5s")
	assert_eq(Currency.format(300), "30g")
	assert_eq(Currency.format(-25), "-2g 5s")
	assert_eq(Currency.format(-300), "-30g")
	assert_eq(Currency.format_rate(10.0), "+1g")
	assert_eq(Currency.format_rate(-10.0), "-1g")
	assert_eq(Currency.format_rate(0.0), "")


func test_start_treasury_is_300_silver_as_20g_plus_100s() -> void:
	assert_eq(Treasury.gold(town), 20)
	assert_eq(Treasury.silver(town), 100)
	assert_eq(Treasury.total_silver(town), 300)
	assert_eq(Currency.format(Treasury.total_silver(town)), "30g")
	assert_eq(Currency.format(240), "24g")


func test_four_footmen_cost_280_silver_plus_12_iron() -> void:
	var t: Town = Town.create_start("x", "X", "player", Color.BLUE)
	t.set_level("barracks", 1)
	var batch: Dictionary = Military.batch_cost("footman", 4)
	assert_eq(int(batch["silver"]), 280, "cheap units are priced in silver")
	assert_eq(int(batch["iron"]), 12)
	assert_eq(Military.train_block_reason(t, "footman", 4), "", "the 300s opening covers four")
	assert_true(Military.queue_training(t, "footman", 4))
	assert_eq(Treasury.total_silver(t), 20, "paid 100s then broke 18g")


func test_trade_board_seller_and_taker_bonuses() -> void:
	town.set_level("market", 1)
	var merchant: Town = Game.town("merchant")
	merchant.set_level("market", 1)
	merchant.stock["stone"] = 100.0
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(2, 1), 10.0)
	assert_false(offer.is_empty(), "a 10-wood lot at Market L1 (2:1 lots of 2)")
	var player_gold: int = Treasury.total_silver(town)
	var merchant_gold: int = Treasury.total_silver(merchant)
	var value: float = TradeBoard.market_value(offer)
	assert_almost_eq(value, 20.0, 0.001, "2 wood x 10s per lot")
	assert_eq(TradeBoard.bonus_silver(offer, 1), 4, "20% of 20s per lot")
	assert_eq(TradeBoard.taker_bonus_silver(offer, 1), 2, "10% of 20s per lot")
	for i: int in 5:
		assert_true(Game.take_trade_lot(int(offer["id"]), "merchant"), "lot %d" % (i + 1))
	assert_eq(Treasury.total_silver(town), player_gold + 20, "five 20% seller bonuses in silver")
	assert_eq(Treasury.total_silver(merchant), merchant_gold + 10, "five 10% taker bonuses in silver")
	assert_string_contains(str(Game.events), "Sold 2 wood for 1 stone (+4s)")


func test_no_taker_fee_and_gold_want_is_the_only_gold_cost() -> void:
	var merchant: Town = Game.town("merchant")
	merchant.set_level("market", 1)
	merchant.stock["wood"] = 100.0
	town.set_level("market", 1)
	# Want is a resource: an empty treasury can still take the lot.
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "stone", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	town.stock["gold"] = 0
	town.stock["silver"] = 0
	assert_eq(TradeBoard.buy_block_reason(offer, town, merchant), "")
	assert_true(Game.take_trade_lot(int(offer["id"])))
	assert_eq(Treasury.total_silver(town), 1, "the 10% taker bonus is income, not a fee")
	# Want is gold: the buyer still has to pay the ask itself.
	var gold_offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(gold_offer.is_empty())
	town.stock["gold"] = 0
	town.stock["silver"] = 0
	assert_string_contains(TradeBoard.buy_block_reason(gold_offer, town, merchant), "Not enough money")
	assert_false(Game.take_trade_lot(int(gold_offer["id"])))
	assert_eq(int(gold_offer["lots_left"]), 5, "the offer is untouched")


func test_exchange_buy_and_sell_use_one_bank_buy_price_without_a_bonus() -> void:
	town.set_level("market", 1)
	town.stock["gold"] = 100
	town.stock["silver"] = 0
	town.stock["wood"] = 50.0
	var mid: float = Game.market.price("wood")
	assert_almost_eq(mid, 10.0, 0.001)
	assert_eq(Game.bank_buy_price("wood"), 13, "the Bank sells at 130% of the 10s mid")
	assert_true(Game.exchange_trade("player", "wood", 1.0, true))
	assert_eq(Treasury.total_silver(town), 987, "the old Exchange buy path now pays the Bank's 13s")
	assert_eq(float(town.stock["wood"]), 51.0)
	assert_gt(Game.market.price("wood"), mid, "buying nudges the price up")
	var gold_before: int = Treasury.total_silver(town)
	assert_true(Game.exchange_trade("player", "wood", 10.0, false))
	assert_eq(Treasury.total_silver(town), gold_before + 90, "10 x 9s sell price, no 10% bonus")
	assert_lt(Game.market.price("wood"), mid + 0.001, "selling nudges the price down")


func test_prices_stay_inside_the_clamp_band_and_revert() -> void:
	var base: float = Market.base_price("wood")
	for i: int in 200:
		Game.market.nudge("wood", 100.0, 1)
	assert_almost_eq(Game.market.price("wood"), base * Market.clamp_max(), 0.001, "clamped high")
	for i: int in 400:
		Game.market.nudge("wood", 100.0, -1)
	assert_almost_eq(Game.market.price("wood"), base * Market.clamp_min(), 0.001, "clamped low")
	Game.market.prices["wood"] = base * Market.clamp_max()
	Game.market.tick(600.0)
	assert_almost_eq(Game.market.price("wood"), base, 0.001, "mean reversion returns to base")


func test_iron_is_twice_wood_and_the_band_matches_the_doc() -> void:
	assert_almost_eq(Market.base_price("wood"), 10.0, 0.001)
	assert_almost_eq(Market.base_price("stone"), 10.0, 0.001)
	assert_almost_eq(Market.base_price("grain"), 10.0, 0.001)
	assert_almost_eq(Market.base_price("iron"), 20.0, 0.001)
	assert_almost_eq(Market.base_price("wood") * Market.clamp_min(), 7.0, 0.001)
	assert_almost_eq(Market.base_price("wood") * Market.clamp_max(), 15.0, 0.001)
	assert_almost_eq(Market.base_price("iron") * Market.clamp_min(), 14.0, 0.001)
	assert_almost_eq(Market.base_price("iron") * Market.clamp_max(), 30.0, 0.001)


func test_treasury_holds_whole_silver_and_keeps_a_fraction() -> void:
	# TH2 taxes are 10s/min and one crossbowman draws 1.5s/min: net 8.5s.
	town.set_level("town_hall", 2)
	town.units = {"crossbowman": 1}
	town.stock["grain"] = 300.0
	Economy.tick(town, 60.0, Game.rng)
	assert_eq(Treasury.total_silver(town), 308, "8 whole silver credited")
	assert_almost_eq(town.gold_remainder, 0.5, 0.001, "half a silver carried")
	Economy.tick(town, 60.0, Game.rng)
	assert_eq(Treasury.total_silver(town), 317, "the carried half crosses with the next minute")


func test_unit_costs_and_wages_match_the_silver_table() -> void:
	var expected: Dictionary = {
		"footman": [70, 0.0],
		"spearman": [70, 0.0],
		"slinger": [30, 0.0],
		"bowman": [50, 0.0],
		"trained_footman": [250, 1.0],
		"trained_spearman": [250, 1.0],
		"crossbowman": [300, 1.5],
		"skilled_bowman": [280, 1.5],
		"skilled_arbalest": [560, 3.0],
		"catapult": [630, 3.0],
		"siege_engine": [1250, 6.0],
	}
	for u: String in expected:
		var d: Dictionary = Defs.unit(u)
		assert_eq(Treasury.cost_silver(d["cost"]), int(expected[u][0]), u + " cost")
		assert_true(d["cost"].has("silver") or d["cost"].has("gold"), u + " states its coin")
		assert_almost_eq(float(d["gold_upkeep"]), float(expected[u][1]), 0.001, u + " wage")
	# Early units are silver-priced, the trained/skilled/siege tiers are gold.
	assert_true(Defs.unit("footman")["cost"].has("silver"))
	assert_true(Defs.unit("trained_footman")["cost"].has("gold"))
	assert_eq(int(Defs.unit("trained_footman")["cost"]["gold"]), 25, "250s as 25 whole gold")


func test_top_bar_and_trade_tile_show_market_values() -> void:
	Game.town("merchant").set_level("market", 1)
	Game.player_town().set_level("market", 1)
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.ui
	ui.top_bar.call("refresh")
	assert_string_contains((ui.top_bar.find_child("Gold", true, false) as Label).text, "20")
	assert_string_contains((ui.top_bar.find_child("Silver", true, false) as Label).text, "100")
	assert_not_null(ui.top_bar.find_child("NetRate", true, false), "net rate is shown next to the coins")
	assert_eq((ui.top_bar.find_child("Price_wood", true, false) as Label).text, "1g")
	assert_eq((ui.top_bar.find_child("Price_iron", true, false) as Label).text, "2g")
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	ui.trade_strip.call("refresh")
	await wait_process_frames(1)
	var tile: Button = ui.trade_strip.find_child("Offer%d" % int(offer["id"]), true, false)
	assert_not_null(tile)
	var deal: Label = tile.find_child("Deal", true, false)
	assert_not_null(deal)
	assert_string_contains(deal.text, "Bonus on completion")
	assert_string_contains(deal.text, "+1s for you")
	assert_string_contains(deal.text, "+2s for them")
	assert_string_contains((tile.find_child("GiveLabel", true, false) as Label).text, "You GIVE")
	assert_string_contains((tile.find_child("GetLabel", true, false) as Label).text, "You GET")


func test_board_buys_raise_and_your_sold_offer_lowers_the_price() -> void:
	var merchant: Town = Game.town("merchant")
	merchant.set_level("market", 1)
	merchant.stock["wood"] = 100.0
	merchant.stock["stone"] = 100.0
	town.set_level("market", 1)
	var base: float = Game.market.price("wood")
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "stone", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	assert_true(Game.take_trade_lot(int(offer["id"])))
	assert_gt(Game.market.price("wood"), base, "the player bought wood: price up")
	Game.market.prices["wood"] = base
	town.set_level("market", 3)
	var mine: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(2, 1), 12.0)
	assert_false(mine.is_empty())
	assert_true(Game.take_trade_lot(int(mine["id"]), "merchant"))
	assert_lt(Game.market.price("wood"), base, "the player's wood was sold: price down")


func test_market_trader_tables_have_three_rows_and_l2_l3_only_raise_caps() -> void:
	var trader: Dictionary = Market.trader_config()
	assert_eq((trader["max_offer_by_level"] as Array).size(), 3, "no L4/L5 max offer row")
	assert_eq((trader["max_offers_per_owner_by_level"] as Array).size(), 3)
	assert_eq((trader["steps_by_level"] as Array).size(), 3, "no duplicate L4/L5 step rows")
	assert_eq((trader["exchange_volume_per_min_by_level"] as Array).size(), 3)
	var board: Dictionary = Defs.ai["trade"]["board"]
	assert_false(board.has("max_offer_by_level"), "old ai.json table is gone")
	assert_false(board.has("steps_by_level"), "old ai.json step table is gone")
	assert_eq([TradeBoard.max_offer(1), TradeBoard.max_offer(2), TradeBoard.max_offer(3)], [30, 80, 200])
	assert_eq([TradeBoard.max_offers_per_owner(1), TradeBoard.max_offers_per_owner(2), TradeBoard.max_offers_per_owner(3)], [3, 5, 7])
	assert_eq([TradeBoard.expiry_seconds(1), TradeBoard.expiry_seconds(2), TradeBoard.expiry_seconds(3)], [90.0, 120.0, 150.0])
	assert_eq(TradeBoard.steps(1), [1, 5] as Array[int])
	assert_eq(TradeBoard.steps(2), [1, 5, 10] as Array[int])
	assert_eq(TradeBoard.steps(3), [1, 5, 50] as Array[int])
	assert_eq([Market.exchange_volume_per_min(1), Market.exchange_volume_per_min(2), Market.exchange_volume_per_min(3)], [40, 100, 250])
	assert_eq(Market.exchange_volume_per_min(0), 0, "no Market: no Exchange volume")


func test_exchange_volume_is_a_rolling_per_minute_allowance() -> void:
	town.set_level("market", 1)
	town.stock["wood"] = 100.0
	town.stock["gold"] = 1000
	assert_eq(int(town.exchange_volume_cap()), 40)
	assert_true(Game.exchange_trade("player", "wood", 40.0, false), "40 units fills the L1 minute")
	assert_almost_eq(float(town.stock["wood"]), 60.0, 0.001)
	assert_false(Game.exchange_trade("player", "wood", 1.0, false), "volume used up")
	assert_string_contains(Game.exchange_block_reason("player", "wood", 1.0, false), "volume")
	assert_almost_eq(float(town.stock["wood"]), 60.0, 0.001, "blocked trade moves nothing")
	Game.clock += Market.exchange_volume_window()
	assert_true(Game.exchange_trade("player", "wood", 1.0, false), "the window rolls after 60s")
	assert_almost_eq(float(town.stock["wood"]), 59.0, 0.001)
	town.set_level("market", 2)
	assert_eq(int(town.exchange_volume_cap()), 100, "L2 raises the allowance")
	town.set_level("market", 3)
	assert_eq(int(town.exchange_volume_cap()), 250, "L3 raises it again")

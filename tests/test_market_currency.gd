extends GutTest
## Gold-only currency, shared market prices in gold, trade-board bonuses and
## the gold unit table (docs/REDESIGN_ECONOMY_SLOTS.md sections 11 and 15).

var town: Town


func before_each() -> void:
	Game.new_game(21)
	Game.ai_enabled = false
	Game.paused = true
	town = Game.player_town()


func after_each() -> void:
	Game.paused = false


func test_currency_format_is_whole_gold() -> void:
	assert_eq(Currency.format(0), "0g")
	assert_eq(Currency.format(5), "5g")
	assert_eq(Currency.format(10), "10g")
	assert_eq(Currency.format(25), "25g")
	assert_eq(Currency.format(-25), "-25g")
	assert_eq(Currency.format_rate(1.0), "+1g")
	assert_eq(Currency.format_rate(-2.0), "-2g")
	assert_eq(Currency.format_rate(0.0), "")
	assert_eq(Currency.format_price(0.45), "0.45g")
	assert_eq(Currency.format_price(1.0), "1g")


func test_start_treasury_is_30_whole_gold_and_no_silver() -> void:
	assert_eq(Treasury.gold(town), 30)
	assert_eq(town.gold(), 30)
	assert_false(town.stock.has("silver"))
	assert_eq(Currency.format(Treasury.gold(town)), "30g")


func test_four_footmen_cost_28_gold_plus_12_iron() -> void:
	var t: Town = Town.create_start("x", "X", "player", Color.BLUE)
	t.set_level("barracks", 1)
	var batch: Dictionary = Military.batch_cost("footman", 4)
	assert_eq(int(batch["gold"]), 28, "4 x 7g")
	assert_eq(int(batch["iron"]), 12)
	assert_eq(Military.train_block_reason(t, "footman", 4), "", "the 30g opening covers four")
	assert_true(Military.queue_training(t, "footman", 4))
	assert_eq(Treasury.gold(t), 2, "30g - 28g")


func test_trade_board_seller_and_taker_bonuses_are_gold() -> void:
	town.set_level("market", 1)
	var merchant: Town = Game.town("merchant")
	merchant.set_level("market", 1)
	merchant.stock["stone"] = 100.0
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(2, 1), 10.0)
	assert_false(offer.is_empty(), "a 10-wood lot at Market L1 (2:1 lots of 2)")
	var player_gold: int = Treasury.gold(town)
	var merchant_gold: int = Treasury.gold(merchant)
	var value: float = TradeBoard.market_value(offer)
	assert_almost_eq(value, 2.0, 0.001, "2 wood x 1g per lot")
	assert_eq(TradeBoard.bonus_gold(offer, 1), 0, "20% of 2g rounds half-up to 0g")
	# Use a bigger lot so the bonus is visible.
	Game.cancel_trade_offer(int(offer["id"]))
	merchant.stock["stone"] = 100.0
	offer = Game.place_trade_offer("player", "wood", "stone", Vector2i(10, 1), 20.0)
	assert_false(offer.is_empty())
	value = TradeBoard.market_value(offer)
	assert_almost_eq(value, 10.0, 0.001, "10 wood x 1g")
	assert_eq(TradeBoard.bonus_gold(offer, 1), 2, "20% of 10g")
	assert_eq(TradeBoard.taker_bonus_gold(offer, 1), 1, "10% of 10g")
	for i: int in 2:
		assert_true(Game.take_trade_lot(int(offer["id"]), "merchant"), "lot %d" % (i + 1))
	assert_eq(Treasury.gold(town), player_gold + 4, "two 20% seller bonuses")
	assert_eq(Treasury.gold(merchant), merchant_gold + 2, "two 10% taker bonuses")
	assert_string_contains(str(Game.events), "Sold 10 wood for 1 stone (+2g)")


func test_no_taker_fee_and_gold_accept_is_the_only_gold_cost() -> void:
	var merchant: Town = Game.town("merchant")
	merchant.set_level("market", 1)
	merchant.stock["wood"] = 100.0
	town.set_level("market", 1)
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "stone", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	town.stock["gold"] = 0
	assert_eq(TradeBoard.buy_block_reason(offer, town, merchant), "")
	assert_true(Game.take_trade_lot(int(offer["id"])))
	assert_eq(Treasury.gold(town), 0, "a 1g lot's taker bonus rounds to 0")
	var gold_offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(gold_offer.is_empty())
	assert_string_contains(TradeBoard.buy_block_reason(gold_offer, town, merchant), "Not enough money")
	assert_false(Game.take_trade_lot(int(gold_offer["id"])))
	assert_eq(int(gold_offer["lots_left"]), 5, "the offer is untouched")


func test_exchange_buy_and_sell_use_one_bank_buy_price_without_a_bonus() -> void:
	town.set_level("market", 1)
	town.stock["gold"] = 100
	town.stock["wood"] = 50.0
	var mid: float = Game.market.price("wood")
	assert_almost_eq(mid, 1.0, 0.001)
	assert_almost_eq(Game.bank_buy_price("wood"), 1.3, 0.001, "the Bank sells at 130% of the 1g mid")
	assert_true(Game.exchange_trade("player", "wood", 1.0, true))
	assert_eq(Treasury.gold(town), 98, "the old Exchange buy path now pays the Bank's whole 2g")
	assert_eq(float(town.stock["wood"]), 51.0)
	assert_gt(Game.market.price("wood"), mid, "buying nudges the price up")
	var gold_before: int = Treasury.gold(town)
	assert_true(Game.exchange_trade("player", "wood", 10.0, false))
	assert_eq(Treasury.gold(town), gold_before + 9, "10 x 0.95 mid sell = 9g floored")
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
	assert_almost_eq(Market.base_price("wood"), 1.0, 0.001)
	assert_almost_eq(Market.base_price("stone"), 1.0, 0.001)
	assert_almost_eq(Market.base_price("grain"), 1.0, 0.001)
	assert_almost_eq(Market.base_price("iron"), 2.0, 0.001)
	assert_almost_eq(Market.base_price("wood") * Market.clamp_min(), 0.7, 0.001)
	assert_almost_eq(Market.base_price("wood") * Market.clamp_max(), 1.5, 0.001)
	assert_almost_eq(Market.base_price("iron") * Market.clamp_min(), 1.4, 0.001)
	assert_almost_eq(Market.base_price("iron") * Market.clamp_max(), 3.0, 0.001)


func test_treasury_holds_whole_gold_and_keeps_a_fraction() -> void:
	# TH2 taxes are 1g/min and one crossbowman draws 1.5g/min: net -0.5g.
	town.set_level("town_hall", 2)
	town.units = {"crossbowman": 1}
	town.stock["grain"] = 300.0
	town.stock["gold"] = 30
	Economy.tick(town, 60.0, Game.rng)
	assert_eq(Treasury.gold(town), 30, "half a gold is carried, not spent")
	assert_almost_eq(town.gold_remainder, -0.5, 0.001, "negative half-gold carried")
	Economy.tick(town, 60.0, Game.rng)
	assert_eq(Treasury.gold(town), 29, "the carried half crosses with the next minute")


func test_unit_costs_and_wages_match_the_gold_table() -> void:
	var expected: Dictionary = {
		"footman": [7, 0.0],
		"spearman": [7, 0.0],
		"slinger": [3, 0.0],
		"bowman": [5, 0.0],
		"trained_footman": [25, 1.0],
		"trained_spearman": [25, 1.0],
		"crossbowman": [30, 1.5],
		"skilled_bowman": [28, 1.5],
		"skilled_arbalest": [56, 3.0],
		"catapult": [63, 3.0],
		"siege_engine": [125, 6.0],
	}
	for u: String in expected:
		var d: Dictionary = Defs.unit(u)
		assert_eq(Treasury.cost_gold(d["cost"]), int(expected[u][0]), u + " cost")
		assert_true(d["cost"].has("gold"), u + " states its gold")
		assert_false(d["cost"].has("silver"), u + " has no silver")
		assert_almost_eq(float(d["gold_upkeep"]), float(expected[u][1]), 0.001, u + " wage")


func test_top_bar_and_trade_tile_show_gold_and_market_values() -> void:
	Game.town("merchant").set_level("market", 1)
	Game.player_town().set_level("market", 1)
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.ui
	ui.top_bar.call("refresh")
	assert_string_contains((ui.top_bar.find_child("Gold", true, false) as Label).text, "30")
	assert_null(ui.top_bar.find_child("Silver", true, false), "no silver label")
	assert_not_null(ui.top_bar.find_child("NetRate", true, false), "net rate is shown next to gold")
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


func test_market_trader_tables_have_three_rows_and_new_caps() -> void:
	var trader: Dictionary = Market.trader_config()
	assert_eq((trader["max_offer_by_level"] as Array).size(), 3, "no L4/L5 max offer row")
	assert_eq((trader["max_offers_per_owner_by_level"] as Array).size(), 3)
	assert_eq((trader["steps_by_level"] as Array).size(), 3, "no duplicate L4/L5 step rows")
	assert_eq((trader["exchange_volume_per_min_by_level"] as Array).size(), 3)
	assert_eq([TradeBoard.max_offer(1), TradeBoard.max_offer(2), TradeBoard.max_offer(3)], [25, 250, 1000])
	assert_eq([TradeBoard.max_offers_per_owner(1), TradeBoard.max_offers_per_owner(2), TradeBoard.max_offers_per_owner(3)], [3, 4, 5])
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

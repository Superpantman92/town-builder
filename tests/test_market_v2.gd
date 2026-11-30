extends GutTest
## Market v2/v3 (docs/REDESIGN_ECONOMY_SLOTS.md sections 12 J and 15):
## seller/taker bonuses in gold, the rolling cap, no regular guild offers,
## price trends and L3 Bulk Sell.

func before_each() -> void:
	Game.new_game(93)
	Game.paused = true
	Game.ai_enabled = false
	Game.player_town().set_level("market", 1)
	for r: String in ["wood", "stone", "iron", "grain"]:
		Game.player_town().stock[r] = 200.0
	Game.player_town().stock["gold"] = 100


func after_each() -> void:
	Game.paused = false


func _lot() -> Dictionary:
	return {"give": "wood", "want": "gold", "give_per_lot": 10, "want_per_lot": 100}


func test_seller_and_taker_bonus_rates_by_market_level() -> void:
	var lot: Dictionary = _lot()  # 10 wood x 1g = 10g of goods
	assert_eq(TradeBoard.bonus_gold(lot, 1), 2, "seller L1 20%")
	assert_eq(TradeBoard.bonus_gold(lot, 2), 3, "seller L2 25% rounds half up")
	assert_eq(TradeBoard.bonus_gold(lot, 3), 3, "seller L3 30%")
	assert_eq(TradeBoard.taker_bonus_gold(lot, 1), 1, "taker L1 10%")
	assert_eq(TradeBoard.taker_bonus_gold(lot, 2), 1, "taker L2 13% rounds down to 1")
	assert_eq(TradeBoard.taker_bonus_gold(lot, 3), 2, "taker L3 16% rounds half up")
	# Rounding is half-up, not floor: 5 wood x 1.4g = 7g, 10% = 0.7 -> 1.
	Game.market.prices["wood"] = 1.4
	assert_eq(TradeBoard.taker_bonus_gold({"give": "wood", "want": "gold", "give_per_lot": 5, "want_per_lot": 1}, 1), 1)


func test_trade_bonus_cap_is_rolling_and_shared_by_both_sides() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.set_level("market", 1)
	var first: Dictionary = t.credit_trade_bonus(100, 0.0)
	assert_eq(int(first["gold"]), 4, "L1 cap is 4g/min")
	assert_true(bool(first["capped"]))
	var second: Dictionary = t.credit_trade_bonus(100, 1.0)
	assert_eq(int(second["gold"]), 0, "nothing beyond the cap in the window")
	var later: Dictionary = t.credit_trade_bonus(100, 60.1)
	assert_eq(int(later["gold"]), 4, "the old bonus ages out after 60s")
	assert_eq(t.trade_bonus_used(60.1), 4)


func test_both_parties_earn_on_a_real_lot_and_the_cap_applies() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("market", 1)
	baron.stock["stone"] = 300.0
	baron.stock["wood"] = 300.0
	var player: Town = Game.player_town()
	player.stock["wood"] = 300.0
	var offer: Dictionary = Game.place_trade_offer("player", "iron", "stone", Vector2i(5, 5), 20.0)
	assert_false(offer.is_empty())
	for i: int in 4:
		assert_true(Game.take_trade_lot(int(offer["id"]), "baron"))
	# Each 5g lot gives the seller a 1g bonus and the taker a 0.5g -> 1g bonus;
	# the L1 rolling cap clips both towns at 4g.
	assert_eq(player.trade_bonus_used(Game.clock), 4, "seller bonus capped at 4g")
	assert_eq(baron.trade_bonus_used(Game.clock), 4, "taker bonus capped at 4g")
	# Once the window rolls, the next sale earns again.
	Game.clock += 60.1
	var fourth: Dictionary = Game.place_trade_offer("player", "iron", "stone", Vector2i(5, 5), 20.0)
	assert_false(fourth.is_empty())
	for i: int in 4:
		assert_true(Game.take_trade_lot(int(fourth["id"]), "baron"))
	assert_eq(player.trade_bonus_used(Game.clock), 4, "after the window the new bonus is capped at 4g")


func test_an_active_l1_trader_earns_2_to_4_gold_per_minute() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("market", 1)
	baron.stock["stone"] = 300.0
	baron.stock["wood"] = 300.0
	var player: Town = Game.player_town()
	player.stock["wood"] = 300.0
	var gold: int = Treasury.gold(player)
	var mine: Dictionary = Game.place_trade_offer("player", "iron", "stone", Vector2i(5, 5), 20.0)
	for i: int in 4:
		Game.take_trade_lot(int(mine["id"]), "baron")
	var earned: int = Treasury.gold(player) - gold
	assert_between(earned, 2, 4, "an active L1 trader earns gold from the seller bonus")
	assert_eq(player.trade_bonus_used(Game.clock), earned, "the gold is the trade bonus")
	assert_lte(earned, player.trade_bonus_cap())


func test_the_guild_no_longer_posts_regular_offers() -> void:
	assert_eq(Game.trade_offers_of("guild").size(), 0, "the guild never seeds normal offers")
	assert_eq(Game.trade_offers.size(), 0, "and nothing else is posted at game start")
	Game.step(119.0)
	assert_eq(Game.trade_offers.size(), 0, "the Bank's first offer is not before 2:00")
	Game.step(1.1)
	assert_eq(Game.trade_offers.size(), 1, "one Bank offer at 2:00")
	assert_true(TradeBoard.is_bank(Game.trade_offers[0]))
	assert_eq(Game.trade_offers_of("guild").size(), 0, "still no guild offers")


func test_l2_price_trend_is_the_change_over_120s() -> void:
	Game.market.reset()
	Game.market.tick(120.0)
	Game.market.nudge("wood", 100.0, 1)
	var trend: float = Game.market.trend("wood")
	assert_between(trend, 3.5, 4.5, "one capped nudge is about +4% over two minutes")
	assert_eq(Game.market.trend("stone"), 0.0, "an untouched price has no trend")


func test_l3_bulk_sell_is_mid_price_once_per_60s() -> void:
	var player: Town = Game.player_town()
	player.set_level("market", 2)
	assert_string_contains(Game.bulk_sell_block_reason("player", "wood", 50.0), "Needs Market 3")
	player.set_level("market", 3)
	player.stock["wood"] = 100.0
	player.stock["gold"] = 0
	var mid: float = Game.market.price("wood")
	assert_true(Game.bulk_sell("player", "wood", 50.0))
	assert_almost_eq(float(player.stock["wood"]), 50.0, 0.001)
	assert_eq(Treasury.gold(player), int(floorf(mid * 50.0 + 0.000001)), "mid price, no spread, sell floors")
	assert_string_contains(Game.bulk_sell_block_reason("player", "wood", 50.0), "ready in")
	Game.clock += 60.1
	assert_true(Game.bulk_sell("player", "wood", 50.0), "cooldown rolls after 60s")
	assert_string_contains(Game.bulk_sell_block_reason("player", "wood", 51.0), "50")


func test_exchange_sell_spread_falls_with_market_level_and_bank_buy_is_one_price() -> void:
	var ex: Exchange = Game.exchange
	assert_almost_eq(ex.buy_price("iron", 1), 2.6, 0.0001, "one buy price: Bank 130% of the 2g mid")
	assert_almost_eq(ex.buy_price("iron", 3), 2.6, 0.0001, "the Bank markup does not change with Market level")
	assert_lt(ex.sell_price("iron", 1), ex.sell_price("iron", 3))
	assert_gt(ex.sell_price("iron", 1), Bank.sell_price("iron"), "the Exchange sell side still beats the Bank's 45%")
	assert_eq(Market.exchange_spread_for(0), 0.05, "no Market falls back to the L1 spread")

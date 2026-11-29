extends GutTest
## Market v2 (docs/REDESIGN_ECONOMY_SLOTS.md section 12 J): seller/taker
## bonuses, the rolling cap, guild offers, price trends and L3 Bulk Sell.

func before_each() -> void:
	Game.new_game(93)
	Game.paused = true
	Game.ai_enabled = false
	Game.player_town().set_level("market", 1)
	for r: String in ["wood", "stone", "iron", "grain"]:
		Game.player_town().stock[r] = 200.0
	Game.player_town().stock["gold"] = 100
	Game.player_town().stock["silver"] = 0


func after_each() -> void:
	Game.paused = false


func _lot() -> Dictionary:
	return {"give": "wood", "want": "gold", "give_per_lot": 10, "want_per_lot": 100}


func test_seller_and_taker_bonus_rates_by_market_level() -> void:
	var lot: Dictionary = _lot()  # 10 wood x 10s = 100s of goods
	assert_eq(TradeBoard.bonus_silver(lot, 1), 20, "seller L1 20%")
	assert_eq(TradeBoard.bonus_silver(lot, 2), 25, "seller L2 25%")
	assert_eq(TradeBoard.bonus_silver(lot, 3), 30, "seller L3 30%")
	assert_eq(TradeBoard.taker_bonus_silver(lot, 1), 10, "taker L1 10%")
	assert_eq(TradeBoard.taker_bonus_silver(lot, 2), 13, "taker L2 13%")
	assert_eq(TradeBoard.taker_bonus_silver(lot, 3), 16, "taker L3 16%")
	# Rounding is half-up, not floor: 25s of goods x 10% = 2.5s -> 3s.
	Game.market.prices["wood"] = 5.0
	assert_eq(TradeBoard.taker_bonus_silver({"give": "wood", "want": "gold", "give_per_lot": 5, "want_per_lot": 1}, 1), 3)


func test_trade_bonus_cap_is_rolling_and_shared_by_both_sides() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.set_level("market", 1)
	var first: Dictionary = t.credit_trade_bonus(100, 0.0)
	assert_eq(int(first["silver"]), 40, "L1 cap is 40s/min")
	assert_true(bool(first["capped"]))
	var second: Dictionary = t.credit_trade_bonus(100, 1.0)
	assert_eq(int(second["silver"]), 0, "nothing beyond the cap in the window")
	var later: Dictionary = t.credit_trade_bonus(100, 60.1)
	assert_eq(int(later["silver"]), 40, "the old bonus ages out after 60s")
	assert_eq(t.trade_bonus_used(60.1), 40)


func test_both_parties_earn_on_a_real_lot_and_the_cap_applies() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("market", 1)
	baron.stock["stone"] = 200.0
	var player: Town = Game.player_town()
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(1, 1), 10.0)
	assert_false(offer.is_empty())
	for i: int in 10:
		assert_true(Game.take_trade_lot(int(offer["id"]), "baron"))
	assert_eq(player.trade_bonus_used(Game.clock), 20, "10 lots x 20% of 10s")
	assert_eq(baron.trade_bonus_used(Game.clock), 10, "10 lots x 10% of 10s")
	var player_gold: int = Treasury.total_silver(player)
	# The player now takes the baron's matching offer: another 10s taker bonus.
	var theirs: Dictionary = Game.place_trade_offer("baron", "wood", "stone", Vector2i(1, 1), 10.0)
	assert_false(theirs.is_empty())
	for i: int in 10:
		assert_true(Game.take_trade_lot(int(theirs["id"]), "player"))
	assert_eq(Treasury.total_silver(player), player_gold + 10, "taker bonus on top of the goods swap")
	assert_eq(player.trade_bonus_used(Game.clock), 30)
	# A third sale values 20s, but only 10s of cap is left.
	var big: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(1, 1), 10.0)
	assert_false(big.is_empty())
	for i: int in 10:
		assert_true(Game.take_trade_lot(int(big["id"]), "baron"))
	assert_eq(player.trade_bonus_used(Game.clock), 40, "the rolling L1 cap holds")
	Game.clock += 60.1
	var fourth: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(1, 1), 10.0)
	assert_false(fourth.is_empty())
	for i: int in 10:
		assert_true(Game.take_trade_lot(int(fourth["id"]), "baron"))
	assert_eq(player.trade_bonus_used(Game.clock), 20, "after the window only the new bonus counts")


func test_an_active_l1_trader_earns_20_to_40_silver_per_minute() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("market", 1)
	baron.stock["stone"] = 200.0
	var player: Town = Game.player_town()
	var gold: int = Treasury.total_silver(player)
	var mine: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(1, 1), 10.0)
	for i: int in 10:
		Game.take_trade_lot(int(mine["id"]), "baron")
	var theirs: Dictionary = Game.place_trade_offer("baron", "wood", "stone", Vector2i(1, 1), 10.0)
	for i: int in 10:
		Game.take_trade_lot(int(theirs["id"]), "player")
	var earned: int = Treasury.total_silver(player) - gold
	assert_between(earned, 20, 40, "an active L1 trader earns a real early silver income")
	assert_eq(player.trade_bonus_used(Game.clock), earned, "the silver is the trade bonus, not goods arbitrage")
	assert_lte(earned, player.trade_bonus_cap())


func test_guild_offers_are_seeded_refreshed_and_have_infinite_stock() -> void:
	assert_eq(Game.trade_offers_of("guild").size(), 4, "four guild offers at game start")
	var first: Dictionary = Game.trade_offers_of("guild")[0]
	assert_true(TradeBoard.is_guild(first))
	assert_true(bool(first["infinite"]))
	# Taking still needs a Market and earns only the taker's bonus.
	var player: Town = Game.player_town()
	var gold: int = Treasury.total_silver(player)
	assert_true(Game.take_trade_lot(int(first["id"])))
	assert_true(Game.trade_offer(int(first["id"])).is_empty() == false, "infinite stock: the offer stays")
	assert_eq(Game.trade_offers_of("guild").size(), 4)
	assert_true(Treasury.total_silver(player) >= gold - int(first["want_per_lot"] if String(first["want"]) == "gold" else 0),
		"the guild takes no seller bonus")
	assert_gt(player.trade_bonus_used(Game.clock), 0, "taking a guild lot earns the taker bonus")
	# Remove one and the 20s top-up brings the guild back to four.
	Game.trade_offers.erase(first)
	Game.step(20.1)
	assert_eq(Game.trade_offers_of("guild").size(), 4, "refreshed every 20s")
	Game.player_town().set_level("market", 0)
	for offer: Dictionary in Game.trade_offers_of("guild"):
		assert_string_contains(TradeBoard.buy_block_reason(offer, player, null), "Build a Market")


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
	player.stock["silver"] = 0
	var mid: float = Game.market.price("wood")
	assert_true(Game.bulk_sell("player", "wood", 50.0))
	assert_almost_eq(float(player.stock["wood"]), 50.0, 0.001)
	assert_eq(Treasury.total_silver(player), Currency.round_half_up(mid * 50.0), "mid price, no spread")
	assert_string_contains(Game.bulk_sell_block_reason("player", "wood", 50.0), "ready in")
	Game.clock += 60.1
	assert_true(Game.bulk_sell("player", "wood", 50.0), "cooldown rolls after 60s")
	assert_string_contains(Game.bulk_sell_block_reason("player", "wood", 51.0), "50")


func test_exchange_spread_falls_with_market_level() -> void:
	var ex: Exchange = Game.exchange
	assert_almost_eq(ex.buy_price("iron", 1), 20.5, 0.001, "5% spread L1")
	assert_almost_eq(ex.buy_price("iron", 3), 20.1, 0.001, "1% spread L3")
	assert_gt(ex.buy_price("iron", 1), ex.buy_price("iron", 2))
	assert_gt(ex.buy_price("iron", 2), ex.buy_price("iron", 3))
	assert_lt(ex.sell_price("iron", 1), ex.sell_price("iron", 3))
	assert_eq(Market.exchange_spread_for(0), 0.05, "no Market falls back to the L1 spread")

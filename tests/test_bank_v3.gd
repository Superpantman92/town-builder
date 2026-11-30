extends GutTest
## Bank v3 (owner 22:07, docs/REDESIGN_ECONOMY_SLOTS.md sections 12 J / 13):
## the 10/20/40 silver income, the poor 45% Bank rate, sell surplus / sell all,
## both-party trade bonuses, and the single occasional discounted Bank offer.

func before_each() -> void:
	Game.new_game(5107)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		t.units = {}
		t.stock = {"wood": 100.0, "stone": 100.0, "iron": 100.0, "grain": 100.0, "gold": 100, "silver": 0}
	Game.player_town().stock = {"wood": 100.0, "stone": 100.0, "iron": 100.0, "grain": 100.0, "gold": 0, "silver": 0}


func after_each() -> void:
	Game.paused = false


func test_income_is_back_to_the_documented_10_20_40() -> void:
	for b: String in ["sawmill", "stonemason", "foundry", "mill"]:
		var o: Dictionary = Economy.base_output(b, 1)
		assert_eq(int(o["gold"]), 10, b + " L1 silver")
		assert_eq(int(Economy.base_output(b, 2)["gold"]), 20, b + " L2 silver")
		assert_eq(int(Economy.base_output(b, 3)["gold"]), 40, b + " L3 silver")
	var t: Town = Game.player_town()
	t.set_level("town_hall", 2)
	assert_almost_eq(Economy.taxes(t), 10.0, 0.001, "TH2 taxes 10s/min")
	t.set_level("town_hall", 3)
	assert_almost_eq(Economy.taxes(t), 20.0, 0.001, "TH3 taxes 20s/min")


func test_bank_buys_at_45_percent_of_market() -> void:
	var t: Town = Game.player_town()
	t.set_level("market", 1)
	assert_eq(Game.bank_price("player", "wood"), 4, "floor(10 x 0.45)")
	assert_eq(Game.bank_price("player", "stone"), 4)
	assert_eq(Game.bank_price("player", "iron"), 9, "floor(20 x 0.45)")
	assert_eq(Game.bank_price("player", "grain"), 4)
	assert_true(Game.bank_sell("player", "wood", 10.0))
	assert_eq(Treasury.total_silver(t), 40, "10 wood x 4s")
	assert_almost_eq(t.exchange_volume_used(Game.clock), 10.0, 0.001, "the volume cap still applies")
	t.spend_exchange_volume(30.0, Game.clock)
	assert_string_contains(Game.bank_block_reason("player", "wood", 1.0), "volume")


func test_sell_surplus_keeps_max_50_or_25_percent_of_storage() -> void:
	var t: Town = Game.player_town()
	t.set_level("market", 3)
	# TH1 storage cap 300 -> reserve max(50, 75) = 75 per resource.
	assert_eq(Game.bank_surplus_amount("player", "wood"), 25.0)
	assert_true(Game.bank_sell_surplus("player"))
	assert_eq(Game.bank_sell_surplus_units("player"), 0, "nothing left once the surplus is sold")
	for r: String in Bank.RESOURCES:
		assert_almost_eq(float(t.stock[r]), 75.0, 0.001, r + " reserve kept")
	# TH2 cap 800 -> reserve 200: only stock above 200 is sold.
	Game.new_game(5110)
	Game.ai_enabled = false
	t = Game.player_town()
	t.set_level("market", 3)
	t.set_level("town_hall", 2)
	t.stock = {"wood": 300.0, "stone": 0.0, "iron": 0.0, "grain": 0.0, "gold": 0, "silver": 0}
	assert_eq(Game.bank_surplus_amount("player", "wood"), 100.0)
	assert_true(Game.bank_sell_surplus("player"))
	assert_almost_eq(float(t.stock["wood"]), 200.0, 0.001, "100 above the 200 reserve")


func test_sell_all_sells_the_whole_row() -> void:
	var t: Town = Game.player_town()
	t.set_level("market", 3)
	t.stock["wood"] = 100.0
	assert_true(Game.bank_sell("player", "wood", t.stock["wood"]))
	assert_almost_eq(float(t.stock["wood"]), 0.0, 0.001, "the whole row went")
	assert_eq(Treasury.total_silver(t), 400, "100 x 4s")


func test_both_parties_earn_the_trade_bonus() -> void:
	var player: Town = Game.player_town()
	var baron: Town = Game.town("baron")
	player.set_level("market", 1)
	baron.set_level("market", 1)
	baron.stock["gold"] = 10
	var p0: int = Treasury.total_silver(player)
	var b0: int = Treasury.total_silver(baron)
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	for i: int in 5:
		assert_true(Game.take_trade_lot(int(offer["id"]), "baron"))
	# Seller: five 1s asks + 20% of 50s goods = +15s. Taker: 10% of 50s = +5s.
	assert_eq(Treasury.total_silver(player), p0 + 15, "seller bonus paid")
	assert_eq(Treasury.total_silver(baron), b0, "taker pays the five asks and earns its 5s bonus")
	assert_eq(player.trade_bonus_used(Game.clock), 10)
	assert_eq(baron.trade_bonus_used(Game.clock), 5)


func test_no_normal_guild_or_bank_offers_at_start() -> void:
	assert_eq(Game.trade_offers.size(), 0, "neither the guild nor the Bank seeds normal offers")
	assert_eq(Game.trade_offers_of("guild").size(), 0)
	assert_eq(Game.trade_offers_of("bank").size(), 0)


func test_bank_offer_cadence_one_active_70_percent_and_first_at_two_minutes() -> void:
	Game.player_town().set_level("market", 1)
	Game.step(119.0)
	assert_eq(Game.trade_offers_of("bank").size(), 0)
	Game.step(1.2)
	assert_eq(Game.trade_offers_of("bank").size(), 1, "first Bank offer at 2:00")
	var offer: Dictionary = Game.trade_offers_of("bank")[0]
	assert_eq(int(offer["give_per_lot"]), 5)
	assert_eq(int(offer["lots_total"]), 4, "20 units in 5-unit lots")
	assert_eq(int(offer["want_per_lot"]), 35, "5 x 10s x 70%")
	assert_almost_eq(TradeBoard.expiry_left(offer, Game.clock), 90.0, 0.1, "90s lifetime")
	Game.step(5.0)
	assert_eq(Game.trade_offers_of("bank").size(), 1, "at most one active")
	# It expires at 210s; the next post is 240s after the first (360s).
	Game.step(95.0)
	assert_eq(Game.trade_offers_of("bank").size(), 0, "expired at 90s")
	Game.step(139.7)
	assert_eq(Game.trade_offers_of("bank").size(), 0, "still in the 240s cooldown")
	Game.step(1.2)
	assert_eq(Game.trade_offers_of("bank").size(), 1, "a new offer after the cooldown")


func test_bank_offer_uses_the_cheapest_resource_relative_to_base() -> void:
	Game.market.prices["wood"] = 7.0
	Game.market.prices["stone"] = 10.0
	Game.market.prices["iron"] = 20.0
	Game.market.prices["grain"] = 10.0
	Game.step(120.2)
	var offer: Dictionary = Game.trade_offers_of("bank")[0]
	assert_eq(String(offer["give"]), "wood", "the global surplus (lowest price ratio) is sold")


func test_bank_offer_per_player_cap_of_ten_units_is_not_abusable() -> void:
	Game.player_town().set_level("market", 1)
	Game.step(120.2)
	var offer: Dictionary = Game.trade_offers_of("bank")[0]
	var id: int = int(offer["id"])
	var t: Town = Game.player_town()
	t.stock["gold"] = 100
	var wood0: float = float(t.stock["wood"])
	var cash0: int = Treasury.total_silver(t)
	assert_true(Game.take_trade_lot(id), "first 5 units")
	assert_true(Game.take_trade_lot(id), "second 5 units")
	assert_false(Game.take_trade_lot(id), "a third lot would break the 10-unit cap")
	assert_almost_eq(float(t.stock["wood"]), wood0 + 10.0, 0.001)
	assert_eq(Treasury.total_silver(t), cash0 - 70, "two 5-unit lots at 35s each")
	assert_string_contains(TradeBoard.buy_block_reason(offer, t, null), "Bank offer limit (10 units)")
	# Another town still has its own 10-unit allowance.
	var baron: Town = Game.town("baron")
	baron.set_level("market", 1)
	baron.stock["gold"] = 20
	assert_true(Game.take_trade_lot(id, "baron"))
	assert_true(Game.take_trade_lot(id, "baron"))
	assert_true(Game.trade_offer(id).is_empty(), "the 20-unit offer is sold out")


func test_bank_offer_needs_market_l1_to_take() -> void:
	Game.step(120.2)
	var offer: Dictionary = Game.trade_offers_of("bank")[0]
	Game.player_town().set_level("market", 0)
	assert_false(Game.take_trade_lot(int(offer["id"])))
	assert_string_contains(TradeBoard.buy_block_reason(offer, Game.player_town(), null), "Build a Market")


func test_ai_obeys_the_bank_offer_cap() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("market", 1)
	baron.stock["gold"] = 20
	Game.step(120.2)
	assert_true(Game.ai_take_trade("baron", true), "AI takes the first 5 units")
	assert_true(Game.ai_take_trade("baron", true), "AI takes the second 5 units")
	assert_false(Game.ai_take_trade("baron", true), "the AI cannot exceed 10 units")
	assert_string_contains(TradeBoard.buy_block_reason(Game.trade_offers_of("bank")[0], baron, null),
		"Bank offer limit (10 units)")

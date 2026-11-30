extends GutTest
## Market v3 player-to-player trades (docs/REDESIGN_ECONOMY_SLOTS.md section
## 16 D-F): resource-for-resource only, Market gating, caps, slots, no expiry,
## Take 1 / Take all, both-party bonuses with the rolling cap, the Bank
## matchmaker and the removed discounted Bank offer.

func before_each() -> void:
	Game.new_game(1602)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		var t: Town = Game.town(id)
		for r: String in OrderBook.RESOURCES:
			t.stock[r] = 0.0


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func _open(t: Town, level: int = 1) -> Town:
	if t != null:
		t.set_level("market", level)
	return t


func _settle(ratio_for_wood: int = 0) -> void:
	# One available ask fixes the trade-value rate used by bonuses.
	var baron: Town = Game.town("baron")
	baron.stock["wood"] = 300.0
	Game.set_ask("baron", "wood", ratio_for_wood if ratio_for_wood > 0 else 1)


func test_posting_and_taking_require_market_l1() -> void:
	var merchant: Town = _open(Game.town("merchant"))
	merchant.stock["wood"] = 300.0
	var offer: Dictionary = Game.place_trade_offer_multi("merchant", "wood", 10.0,
		[{"res": "stone", "per_lot": 1}])
	assert_false(offer.is_empty(), "the Market L1 merchant posts")
	assert_string_contains(Game.trade_board_block_multi_reason("player", "wood", 5.0,
		[{"res": "stone", "per_lot": 1}]), "Build a Market")
	assert_true(Game.place_trade_offer_multi("player", "wood", 5.0,
		[{"res": "stone", "per_lot": 1}]).is_empty())
	assert_false(Game.take_trade_lot(int(offer["id"]), "player"), "taking also needs Market L1")
	assert_string_contains(TradeBoard.buy_block_reason(offer, Game.player_town(), merchant), "Build a Market")
	_open(Game.player_town())
	Game.player_town().stock["stone"] = 100.0
	assert_true(Game.take_trade_lot(int(offer["id"]), "player"), "Market L1 unlocks taking")


func test_gold_is_rejected_on_either_side() -> void:
	var player: Town = _open(Game.player_town())
	player.stock["wood"] = 100.0
	player.stock["gold"] = 100
	assert_string_contains(Game.trade_board_block_multi_reason("player", "wood", 5.0,
		[{"res": "gold", "per_lot": 1}]), "Resource-for-resource only")
	assert_true(Game.place_trade_offer_multi("player", "wood", 5.0,
		[{"res": "gold", "per_lot": 1}]).is_empty())
	assert_true(Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0).is_empty())
	assert_string_contains(Game.trade_board_block_reason("player", "wood", "gold", Vector2i(1, 1), 5.0),
		"Resource-for-resource only")
	assert_true(Game.place_trade_offer_multi("player", "gold", 5.0,
		[{"res": "stone", "per_lot": 1}]).is_empty(), "gold cannot be given")
	# A legacy gold offer is also refused by the taker check.
	var legacy: Dictionary = {
		"id": 999, "owner": "merchant", "town_id": "merchant", "give": "wood",
		"accepts": [{"res": "gold", "per_lot": 1}], "give_per_lot": 1,
		"lots_left": 5, "give_amount": 5.0, "trader_level": 1,
	}
	assert_string_contains(TradeBoard.buy_block_reason(legacy, _open(Game.town("merchant")), null),
		"Resource-for-resource only")


func test_offer_caps_are_25_250_and_1000() -> void:
	var player: Town = _open(Game.player_town())
	player.stock["wood"] = 1500.0
	assert_string_contains(Game.trade_board_block_multi_reason("player", "wood", 26.0,
		[{"res": "stone", "per_lot": 1}]), "allows 25")
	assert_false(Game.place_trade_offer_multi("player", "wood", 25.0,
		[{"res": "stone", "per_lot": 1}]).is_empty())
	Game.trade_offers.clear()
	_open(player, 2)
	player.stock["wood"] = 300.0
	assert_string_contains(Game.trade_board_block_multi_reason("player", "wood", 251.0,
		[{"res": "stone", "per_lot": 1}]), "allows 250")
	assert_false(Game.place_trade_offer_multi("player", "wood", 250.0,
		[{"res": "stone", "per_lot": 1}]).is_empty())
	Game.trade_offers.clear()
	_open(player, 3)
	player.set_level("town_hall", 3)
	player.stock["wood"] = 1100.0
	assert_string_contains(Game.trade_board_block_multi_reason("player", "wood", 1001.0,
		[{"res": "stone", "per_lot": 1}]), "allows 1000")
	assert_false(Game.place_trade_offer_multi("player", "wood", 1000.0,
		[{"res": "stone", "per_lot": 1}]).is_empty())
	assert_eq([TradeBoard.max_offer(1), TradeBoard.max_offer(2), TradeBoard.max_offer(3)], [25, 250, 1000])


func test_active_slots_are_3_4_and_5() -> void:
	var player: Town = _open(Game.player_town())
	player.stock["wood"] = 100.0
	for i: int in 3:
		assert_false(Game.place_trade_offer_multi("player", "wood", 5.0,
			[{"res": "stone", "per_lot": 1}]).is_empty(), "L1 slot %d" % (i + 1))
	assert_string_contains(Game.trade_board_block_multi_reason("player", "wood", 5.0,
		[{"res": "stone", "per_lot": 1}]), "already have 3")
	_open(player, 2)
	assert_eq(TradeBoard.max_offers_per_owner(2), 4)
	Game.trade_offers.clear()
	player.stock["wood"] = 100.0
	for i: int in 4:
		assert_false(Game.place_trade_offer_multi("player", "wood", 5.0,
			[{"res": "stone", "per_lot": 1}]).is_empty(), "L2 slot %d" % (i + 1))
	_open(player, 3)
	assert_eq(TradeBoard.max_offers_per_owner(3), 5)
	Game.trade_offers.clear()
	player.stock["wood"] = 100.0
	for i: int in 5:
		assert_false(Game.place_trade_offer_multi("player", "wood", 5.0,
			[{"res": "stone", "per_lot": 1}]).is_empty(), "L3 slot %d" % (i + 1))


func test_offers_have_no_expiry_and_take_one_or_take_all() -> void:
	var merchant: Town = _open(Game.town("merchant"))
	merchant.stock["wood"] = 300.0
	var player: Town = _open(Game.player_town())
	player.stock["stone"] = 300.0
	var offer: Dictionary = Game.place_trade_offer_multi("merchant", "wood", 10.0,
		[{"res": "stone", "per_lot": 1}])
	assert_false(TradeBoard.is_expired(offer, 100000.0), "no expiry")
	assert_eq(TradeBoard.expiry_left(offer, 100000.0), -1.0)
	assert_eq(int(offer["lots_left"]), 10)
	assert_true(Game.take_trade_lot(int(offer["id"]), "player"), "Take 1")
	assert_eq(int(offer["lots_left"]), 9)
	assert_eq(Game.take_trade_all(int(offer["id"]), "player"), 9, "Take all remaining")
	assert_true(Game.trade_offer(int(offer["id"])).is_empty())
	assert_almost_eq(float(merchant.stock["wood"]), 290.0, 0.001)
	assert_almost_eq(float(player.stock["wood"]), 10.0, 0.001)
	assert_almost_eq(float(player.stock["stone"]), 290.0, 0.001)


func test_bonus_rates_minimum_rounding_and_rolling_cap_with_signal() -> void:
	assert_eq(TradeBoard.seller_bonus_for_value(100.0, 1), 10, "seller 10% L1")
	assert_eq(TradeBoard.seller_bonus_for_value(100.0, 2), 12, "seller 12% L2")
	assert_eq(TradeBoard.seller_bonus_for_value(100.0, 3), 15, "seller 15% L3")
	assert_eq(TradeBoard.taker_bonus_for_value(100.0, 1), 5, "taker 5% L1")
	assert_eq(TradeBoard.taker_bonus_for_value(100.0, 2), 6, "taker 6% L2")
	assert_eq(TradeBoard.taker_bonus_for_value(100.0, 3), 8, "taker 8% L3")
	assert_eq(TradeBoard.seller_bonus_for_value(5.0, 1), 1, "min 1g at 5g value")
	assert_eq(TradeBoard.taker_bonus_for_value(5.0, 1), 1, "taker min 1g at 5g value")
	_settle(1)
	var player: Town = _open(Game.player_town())
	var merchant: Town = _open(Game.town("merchant"))
	player.stock["wood"] = 200.0
	Game.set_ask("player", "wood", 1)
	merchant.stock["stone"] = 300.0
	# 5 wood per lot at the 1:1 rate = 5g value, 5 lots.
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(5, 5), 25.0)
	assert_false(offer.is_empty())
	var signals: Array = []
	Game.trade_completed.connect(func(offer_id: int, seller_id: String, taker_id: String,
			seller_bonus: int, taker_bonus: int) -> void:
		signals.append([offer_id, seller_id, taker_id, seller_bonus, taker_bonus]))
	assert_true(Game.take_trade_lot(int(offer["id"]), "merchant"))
	assert_eq(signals.size(), 1)
	assert_eq(String(signals[0][1]), "player")
	assert_eq(String(signals[0][2]), "merchant")
	assert_eq(int(signals[0][3]), 1, "5g x 10% = 0.5 -> 1g")
	assert_eq(int(signals[0][4]), 1, "5g x 5% = 0.25 -> min 1g")
	for i: int in 4:
		Game.take_trade_lot(int(offer["id"]), "merchant")
	assert_eq(player.trade_bonus_used(Game.clock), 4, "seller bonus capped at 4g")
	assert_eq(merchant.trade_bonus_used(Game.clock), 4, "taker bonus capped at 4g")
	Game.clock += 60.1
	player.stock["wood"] = 200.0
	Game.set_ask("player", "wood", 1)
	merchant.stock["stone"] = 300.0
	var second: Dictionary = Game.place_trade_offer("player", "wood", "stone", Vector2i(5, 5), 25.0)
	Game.take_trade_lot(int(second["id"]), "merchant")
	assert_eq(player.trade_bonus_used(Game.clock), 1, "the new window pays again")


func test_bank_matchmaker_matches_compatible_resource_offers() -> void:
	var player: Town = _open(Game.player_town())
	var merchant: Town = _open(Game.town("merchant"))
	player.stock["wood"] = 100.0
	player.stock["stone"] = 100.0
	merchant.stock["wood"] = 100.0
	merchant.stock["stone"] = 100.0
	var first: Dictionary = Game.place_trade_offer_multi("player", "wood", 10.0,
		[{"res": "stone", "per_lot": 1}])
	assert_false(first.is_empty())
	var second: Dictionary = Game.place_trade_offer_multi("merchant", "stone", 10.0,
		[{"res": "wood", "per_lot": 1}])
	assert_false(second.is_empty())
	assert_true(Game.trade_offer(int(first["id"])).is_empty(), "older offer consumed")
	assert_true(Game.trade_offer(int(second["id"])).is_empty(), "younger offer consumed")
	assert_almost_eq(float(player.stock["wood"]), 90.0, 0.001)
	assert_almost_eq(float(player.stock["stone"]), 110.0, 0.001)
	assert_almost_eq(float(merchant.stock["wood"]), 110.0, 0.001)
	assert_almost_eq(float(merchant.stock["stone"]), 90.0, 0.001)
	assert_string_contains(str(Game.events), "Bank matched your trade with")


func test_ai_sets_asks_buys_needs_and_trades_in_a_sim() -> void:
	var baron: Town = Game.town("baron")
	_open(baron)
	baron.units = {}
	baron.stock["wood"] = 400.0
	baron.stock["stone"] = 0.0
	baron.stock["iron"] = 100.0
	baron.stock["grain"] = 100.0
	baron.stock["gold"] = 100
	Game.set_ask("baron", "wood", 2)
	assert_eq(Game.ai_set_asks("baron", true), 4, "all four asks refreshed")
	assert_eq(int(Game.ask_of("baron", "wood")["ratio"]), 5, "a big surplus is listed cheap")
	assert_eq(int(Game.ask_of("baron", "stone")["ratio"]), 1, "a shortage is priced high")
	# The AI buys its deficit from the book at a sensible bid.
	var merchant: Town = _open(Game.town("merchant"))
	merchant.stock["stone"] = 300.0
	Game.set_ask("merchant", "stone", 4)
	var stone_before: float = float(baron.stock["stone"])
	var gold_before: int = Treasury.gold(baron)
	assert_true(Game.ai_buy_needs("baron", true), "rich in gold and short of stone")
	assert_gt(Game.trade_roads.incoming("baron", "stone"), 0, "the stone is on the road (issue #202)")
	Game.trade_roads.deliver_all()
	assert_gt(float(baron.stock["stone"]), stone_before)
	assert_lt(Treasury.gold(baron), gold_before)
	assert_lt(float(merchant.stock["stone"]), 300.0)
	# The AI posts a resource-for-resource offer and takes a player offer.
	Game.trade_offers.clear()
	baron.stock["wood"] = 400.0
	baron.stock["stone"] = 0.0
	baron.stock["gold"] = 100
	var posted: Dictionary = Game.ai_post_trade("baron", true)
	assert_false(posted.is_empty(), "the AI posts surplus wood for its deficit")
	assert_eq(String(posted["give"]), "wood")
	assert_ne(String(posted["want"]), "gold")
	Game.trade_offers.clear()
	var player: Town = _open(Game.player_town())
	player.stock["stone"] = 300.0
	merchant.stock["wood"] = 50.0
	merchant.stock["stone"] = 0.0
	merchant.stock["iron"] = 100.0
	merchant.stock["grain"] = 100.0
	var mine: Dictionary = Game.place_trade_offer("player", "stone", "wood", Vector2i(1, 1), 10.0)
	assert_false(mine.is_empty())
	assert_true(Game.ai_take_trade("merchant", true), "the AI takes a player resource offer")
	assert_almost_eq(float(merchant.stock["stone"]), 1.0, 0.001)
	assert_almost_eq(float(merchant.stock["wood"]), 49.0, 0.001)
	assert_almost_eq(float(player.stock["stone"]), 290.0, 0.001, "the 10 stone left escrow at posting")


func test_discounted_bank_offer_and_old_prices_are_removed() -> void:
	assert_false(Defs.econ("market").has("bank_offer"), "data: bank_offer removed")
	assert_false(Bank.config().has("buy_markup"), "old 130% price removed")
	assert_false(Bank.config().has("buy_share"), "old 45% price removed")
	assert_eq(Bank.fallback_buy_ratio(), 8)
	assert_almost_eq(Bank.fallback_sell_gold_per_unit(), 1.5, 0.0001)
	assert_false(Bank.new().has_method("make_offer"), "no discounted offer builder")
	Game.step(200.0)
	assert_eq(Game.trade_offers.size(), 0, "no Bank offers ever appear")

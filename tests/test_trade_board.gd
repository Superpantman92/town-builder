extends GutTest
## Trade board rules (GDD section 7): lot maths, ratios, trader limits,
## escrow, storage caps and AI offers.


func before_each() -> void:
	Game.new_game(11)
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func _player() -> Town:
	return Game.player_town()


func _merchant() -> Town:
	return Game.town("merchant")


func test_lot_maths_12_for_12_at_l1_is_six_clicks() -> void:
	var terms: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(1, 1), 12.0)
	assert_eq(int(terms["lot_size"]), 2)
	assert_eq(int(terms["give_per_lot"]), 2)
	assert_eq(int(terms["want_per_lot"]), 2)
	assert_eq(int(terms["lots"]), 6)
	assert_eq(int(terms["give_amount"]), 12)
	assert_eq(int(terms["want_amount"]), 12)
	var m: Town = _merchant()
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 12.0)
	assert_false(offer.is_empty(), "the merchant can post 12 for 12")
	assert_eq(int(offer["lots_left"]), 6)
	var p: Town = _player()
	var wood_before: float = float(p.stock["wood"])
	var gold_before: float = float(p.stock["gold"])
	for i: int in 6:
		assert_true(Game.take_trade_lot(int(offer["id"])), "click %d buys one lot" % (i + 1))
	assert_almost_eq(float(p.stock["wood"]), wood_before + 12.0, 0.001)
	assert_almost_eq(float(p.stock["gold"]), gold_before - 12.0, 0.001)
	assert_true(Game.trade_offer(int(offer["id"])).is_empty(), "sold out and removed")


func test_lot_size_rises_with_trader_level() -> void:
	var t2: Dictionary = TradeBoard.terms_for_ratio(2, Vector2i(1, 1), 12.0)
	assert_eq(int(t2["lot_size"]), 3)
	assert_eq(int(t2["lots"]), 4)
	var t5: Dictionary = TradeBoard.terms_for_ratio(5, Vector2i(1, 1), 12.0)
	assert_eq(int(t5["lot_size"]), 6)
	assert_eq(int(t5["lots"]), 2)
	var capped: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(1, 1), 500.0)
	assert_eq(int(capped["give_amount"]), 50, "L1 max offer is 50")


func test_ratios_keep_whole_lots() -> void:
	var two_for_one: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(2, 1), 12.0)
	assert_eq(int(two_for_one["give_per_lot"]), 4)
	assert_eq(int(two_for_one["want_per_lot"]), 2)
	assert_eq(int(two_for_one["lots"]), 3)
	assert_eq(int(two_for_one["want_amount"]), 6)
	var one_for_two: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(1, 2), 12.0)
	assert_eq(int(one_for_two["give_per_lot"]), 2)
	assert_eq(int(one_for_two["want_per_lot"]), 4)
	assert_eq(int(one_for_two["lots"]), 6)
	assert_eq(int(one_for_two["want_amount"]), 24)
	var three_for_one: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(3, 1), 12.0)
	assert_eq(int(three_for_one["give_per_lot"]), 6)
	assert_eq(int(three_for_one["want_per_lot"]), 2)
	assert_eq(int(three_for_one["lots"]), 2)
	assert_eq(int(three_for_one["want_amount"]), 4)
	var one_for_three: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(1, 3), 12.0)
	assert_eq(int(one_for_three["want_amount"]), 36)
	var from_amounts: Dictionary = TradeBoard.terms_for_amounts(1, 12.0, 6.0)
	assert_eq(int(from_amounts["ratio_g"]), 2)
	assert_eq(int(from_amounts["ratio_w"]), 1)
	assert_eq(int(from_amounts["lots"]), 3)


func test_trader_level_unlocks_steps_and_max_offer() -> void:
	assert_eq(TradeBoard.steps(1), [5] as Array[int])
	assert_eq(TradeBoard.steps(2), [5, 50] as Array[int])
	assert_eq(TradeBoard.steps(3), [5, 50, 500] as Array[int])
	assert_eq(TradeBoard.steps(5), [5, 50, 500] as Array[int])
	assert_eq(TradeBoard.max_offer(1), 50)
	assert_eq(TradeBoard.max_offer(2), 200)
	assert_eq(TradeBoard.max_offer(3), 500)
	assert_eq(TradeBoard.max_offer(5), 2000)
	var p: Town = _player()
	assert_eq(Game.trader_level(Game.PLAYER_TOWN), 1, "Town Hall trader is L1 before a Market")
	assert_string_contains(Game.trade_board_block_reason("player", "wood", "gold", Vector2i(1, 1), 500.0), "allows 50")
	assert_true(Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 500.0).is_empty())
	p.levels["market"] = 2
	assert_eq(Game.trader_level(Game.PLAYER_TOWN), 2)
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 100.0)
	assert_false(offer.is_empty(), "L2 allows 100")
	assert_eq(int(offer["lot_size"]), 3)


func test_storage_cap_rejects_the_lot_and_charges_nothing() -> void:
	var m: Town = _merchant()
	var p: Town = _player()
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 12.0)
	p.stock["wood"] = Economy.cap(p, "wood") - 1.0
	var gold_before: float = float(p.stock["gold"])
	var merchant_wood: float = float(m.stock["wood"])
	assert_false(Game.take_trade_lot(int(offer["id"])), "one more lot would overflow")
	assert_almost_eq(float(p.stock["gold"]), gold_before, 0.001, "no gold charged")
	assert_almost_eq(float(p.stock["wood"]), Economy.cap(p, "wood") - 1.0, 0.001)
	assert_almost_eq(float(m.stock["wood"]), merchant_wood, 0.001)
	assert_eq(int(offer["lots_left"]), 6, "the offer is untouched")
	# The seller's store is checked too: 12 wood for iron with iron one short.
	var iron_offer: Dictionary = Game.place_trade_offer("merchant", "wood", "iron", Vector2i(1, 1), 12.0)
	p.stock["iron"] = 500.0
	m.stock["iron"] = Economy.cap(m, "iron") - 1.0
	var player_iron: float = float(p.stock["iron"])
	assert_false(Game.take_trade_lot(int(iron_offer["id"])))
	assert_almost_eq(float(p.stock["iron"]), player_iron, 0.001)


func test_escrow_prevents_overselling_and_cancelling_refunds() -> void:
	var p: Town = _player()
	p.stock["wood"] = 30.0
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 20.0)
	assert_false(offer.is_empty())
	assert_almost_eq(float(p.stock["wood"]), 10.0, 0.001, "20 wood is escrowed")
	assert_true(Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 20.0).is_empty(),
		"the escrowed stock cannot be offered twice")
	# The merchant buys one lot: the player receives 2 gold and gives 2 wood.
	assert_true(Game.take_trade_lot(int(offer["id"]), "merchant"))
	assert_almost_eq(float(p.stock["wood"]), 10.0, 0.001, "the sold lot came out of escrow")
	assert_almost_eq(float(p.stock["gold"]), 202.0, 0.001)
	assert_eq(int(offer["lots_left"]), 9)
	assert_true(Game.cancel_trade_offer(int(offer["id"])))
	assert_almost_eq(float(p.stock["wood"]), 28.0, 0.001, "9 unsold lots x 2 refunded")
	assert_true(Game.trade_offers.is_empty())


func test_ai_posts_an_offer_and_the_player_can_take_it() -> void:
	var m: Town = _merchant()
	m.stock = {"wood": 100.0, "stone": 800.0, "iron": 800.0, "grain": 800.0, "gold": 200.0}
	var offer: Dictionary = Game.ai_post_trade("merchant", true)
	assert_false(offer.is_empty(), "the AI posts a surplus-for-deficit offer")
	assert_eq(String(offer["owner"]), "merchant")
	assert_gt(int(offer["lots_left"]), 0)
	assert_eq(String(offer["give"]), "stone")
	assert_eq(String(offer["want"]), "wood")
	assert_almost_eq(float(m.stock["stone"]), 800.0 - float(offer["give_amount"]), 0.001, "give side escrowed")
	var p: Town = _player()
	var stone_before: float = float(p.stock["stone"])
	var wood_before: float = float(p.stock["wood"])
	assert_true(Game.take_trade_lot(int(offer["id"])))
	assert_almost_eq(float(p.stock["stone"]), stone_before + float(offer["give_per_lot"]), 0.001)
	assert_almost_eq(float(p.stock["wood"]), wood_before - float(offer["want_per_lot"]), 0.001)
	assert_almost_eq(float(m.stock["wood"]), 100.0 + float(offer["want_per_lot"]), 0.001)


func test_ai_buys_a_player_offer() -> void:
	var p: Town = _player()
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 20.0)
	assert_false(offer.is_empty())
	var gold_before: float = float(p.stock["gold"])
	var m: Town = _merchant()
	var merchant_wood: float = float(m.stock["wood"])
	assert_true(Game.ai_take_trade("merchant", true), "the merchant is short of wood")
	assert_almost_eq(float(p.stock["gold"]), gold_before + float(offer["want_per_lot"]), 0.001)
	assert_almost_eq(float(m.stock["wood"]), merchant_wood + float(offer["give_per_lot"]), 0.001)
	assert_eq(int(offer["lots_left"]), 9)


func test_swap_exchange_and_gift_never_eat_overflow() -> void:
	var p: Town = _player()
	p.levels["market"] = 1
	p.stock["wood"] = 1000.0
	p.stock["iron"] = Economy.cap(p, "iron") - 10.0
	var wood_before: float = float(p.stock["wood"])
	assert_false(Trade.swap(p, "wood", "iron", 100.0), "50 iron would overflow")
	assert_almost_eq(float(p.stock["wood"]), wood_before, 0.001, "no wood spent")
	var ex := Exchange.new()
	p.stock["wood"] = Economy.cap(p, "wood") - 5.0
	p.stock["gold"] = 200.0
	var gold_before: float = float(p.stock["gold"])
	assert_true(ex.buy(p, "wood", 100.0), "fills the 5 units of room")
	assert_almost_eq(float(p.stock["wood"]), Economy.cap(p, "wood"), 0.001)
	assert_almost_eq(float(p.stock["gold"]), gold_before - 5.0 * ex.buy_price("wood"), 0.01,
		"only the 5 units that fit are charged")
	var m: Town = _merchant()
	m.stock["grain"] = Economy.cap(m, "grain") - 20.0
	p.stock["grain"] = 500.0
	assert_true(Game.gift("player", "merchant", "grain", 100.0))
	assert_almost_eq(float(p.stock["grain"]), 480.0, 0.001, "only the 20 that fit leave the giver")
	assert_almost_eq(float(m.stock["grain"]), Economy.cap(m, "grain"), 0.001)


func test_board_per_owner_limit_and_new_game_clears_it() -> void:
	for i: int in 2:
		assert_false(Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 10.0).is_empty())
	assert_string_contains(Game.trade_board_block_reason("player", "wood", "gold", Vector2i(1, 1), 10.0), "already")
	Game.new_game(12)
	assert_true(Game.trade_offers.is_empty())

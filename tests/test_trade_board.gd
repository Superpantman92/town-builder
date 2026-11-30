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
	return _open_market(Game.player_town())


## The merchant with a Farm and a Market, so its grain is not its deficit and
## it can post offers (E1 starts with no buildings).
func _merchant() -> Town:
	var m: Town = Game.town("merchant")
	if m.count_of("farm") == 0:
		m.set_level("farm", 1)
	return _open_market(m)


func _open_market(t: Town) -> Town:
	if t != null and t.level("market") < 1:
		t.set_level("market", 1)
	return t


func test_lot_maths_5_for_5_at_l1_is_five_clicks() -> void:
	var terms: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(1, 1), 5.0)
	assert_eq(int(terms["lot_size"]), 1)
	assert_eq(int(terms["give_per_lot"]), 1)
	assert_eq(int(terms["want_per_lot"]), 1)
	assert_eq(int(terms["lots"]), 5)
	assert_eq(int(terms["give_amount"]), 5)
	assert_eq(int(terms["want_amount"]), 5)
	var m: Town = _merchant()
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty(), "the merchant can post 5 for 5")
	assert_eq(int(offer["lots_left"]), 5)
	var p: Town = _player()
	var wood_before: float = float(p.stock["wood"])
	var gold_before: float = float(Treasury.total_silver(p))
	for i: int in 5:
		assert_true(Game.take_trade_lot(int(offer["id"])), "click %d buys one lot" % (i + 1))
	assert_almost_eq(float(p.stock["wood"]), wood_before + 5.0, 0.001)
	assert_almost_eq(float(Treasury.total_silver(p)), gold_before - 5.0 + 5.0, 0.001, "5 silver paid, 5 x 1s taker bonus back")
	assert_true(Game.trade_offer(int(offer["id"])).is_empty(), "sold out and removed")


func test_lot_size_rises_with_trader_level() -> void:
	var t2: Dictionary = TradeBoard.terms_for_ratio(2, Vector2i(1, 1), 12.0)
	assert_eq(int(t2["lot_size"]), 2)
	assert_eq(int(t2["lots"]), 6)
	var t3: Dictionary = TradeBoard.terms_for_ratio(3, Vector2i(1, 1), 12.0)
	assert_eq(int(t3["lot_size"]), 3)
	assert_eq(int(t3["lots"]), 4)
	assert_eq(int(t3["give_amount"]), 12)
	var capped: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(1, 1), 500.0)
	assert_eq(int(capped["give_amount"]), 30, "L1 max offer is 30")
	var top: Dictionary = TradeBoard.terms_for_ratio(5, Vector2i(1, 1), 500.0)
	assert_eq(int(top["give_amount"]), 198, "L5 clamps to L3, rounded down to whole 3-unit lots")


func test_ratios_keep_whole_lots() -> void:
	var two_for_one: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(2, 1), 4.0)
	assert_eq(int(two_for_one["give_per_lot"]), 2)
	assert_eq(int(two_for_one["want_per_lot"]), 1)
	assert_eq(int(two_for_one["lots"]), 2)
	assert_eq(int(two_for_one["want_amount"]), 2)
	var one_for_two: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(1, 2), 4.0)
	assert_eq(int(one_for_two["give_per_lot"]), 1)
	assert_eq(int(one_for_two["want_per_lot"]), 2)
	assert_eq(int(one_for_two["lots"]), 4)
	assert_eq(int(one_for_two["want_amount"]), 8)
	var three_for_one: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(3, 1), 4.0)
	assert_eq(int(three_for_one["give_per_lot"]), 3)
	assert_eq(int(three_for_one["want_per_lot"]), 1)
	assert_eq(int(three_for_one["lots"]), 1)
	assert_eq(int(three_for_one["want_amount"]), 1)
	var one_for_three: Dictionary = TradeBoard.terms_for_ratio(1, Vector2i(1, 3), 5.0)
	assert_eq(int(one_for_three["want_amount"]), 15)
	var from_amounts: Dictionary = TradeBoard.terms_for_amounts(1, 4.0, 2.0)
	assert_eq(int(from_amounts["ratio_g"]), 2)
	assert_eq(int(from_amounts["ratio_w"]), 1)
	assert_eq(int(from_amounts["lots"]), 2)


func test_market_level_unlocks_steps_and_max_offer() -> void:
	var p: Town = Game.player_town()
	assert_eq(Game.trader_level(Game.PLAYER_TOWN), 0, "no Market: no trader level")
	assert_eq(TradeBoard.steps(0), [] as Array[int])
	assert_eq(TradeBoard.max_offer(0), 0)
	assert_string_contains(Game.trade_board_block_reason("player", "wood", "gold", Vector2i(1, 1), 5.0), "Build a Market")
	assert_true(Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0).is_empty())
	p.set_level("market", 1)
	assert_eq(Game.trader_level(Game.PLAYER_TOWN), 1)
	assert_eq(TradeBoard.steps(1), [1, 5] as Array[int])
	assert_eq(TradeBoard.max_offer(1), 30)
	assert_eq(TradeBoard.max_offers_per_owner(1), 3)
	assert_false(Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 30.0).is_empty(), "L1 allows 30")
	assert_string_contains(Game.trade_board_block_reason("player", "wood", "gold", Vector2i(1, 1), 31.0), "allows 30")
	p.set_level("market", 2)
	assert_eq(Game.trader_level(Game.PLAYER_TOWN), 2)
	assert_eq(TradeBoard.steps(2), [1, 5, 10] as Array[int])
	assert_eq(TradeBoard.max_offer(2), 80)
	assert_eq(TradeBoard.max_offers_per_owner(2), 5)
	p.set_level("market", 3)
	assert_eq(TradeBoard.steps(3), [1, 5, 50] as Array[int])
	assert_eq(TradeBoard.max_offer(3), 200)
	assert_eq(TradeBoard.max_offers_per_owner(3), 7)
	assert_eq(TradeBoard.steps(5), [1, 5, 50] as Array[int], "no fifth trader row")
	assert_eq(TradeBoard.max_offer(5), 200, "L5 clamps to the top real tier")
	assert_eq(TradeBoard.all_steps(), [1, 5, 10, 50] as Array[int], "UI shows every tier's step, disabling locked ones")


func test_storage_cap_rejects_the_lot_and_charges_nothing() -> void:
	var m: Town = _merchant()
	var p: Town = _player()
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	p.stock["wood"] = Economy.cap(p, "wood") - 0.5
	var gold_before: float = float(Treasury.total_silver(p))
	var merchant_wood: float = float(m.stock["wood"])
	assert_false(Game.take_trade_lot(int(offer["id"])), "one more lot would overflow")
	assert_almost_eq(float(Treasury.total_silver(p)), gold_before, 0.001, "no money charged")
	assert_almost_eq(float(p.stock["wood"]), Economy.cap(p, "wood") - 0.5, 0.001)
	assert_almost_eq(float(m.stock["wood"]), merchant_wood, 0.001)
	assert_eq(int(offer["lots_left"]), 5, "the offer is untouched")
	# The seller's store is checked too: 5 wood for iron with iron one short.
	var iron_offer: Dictionary = Game.place_trade_offer("merchant", "wood", "iron", Vector2i(1, 1), 5.0)
	p.stock["iron"] = 50.0
	m.stock["iron"] = Economy.cap(m, "iron") - 0.5
	var player_iron: float = float(p.stock["iron"])
	assert_false(Game.take_trade_lot(int(iron_offer["id"])))
	assert_almost_eq(float(p.stock["iron"]), player_iron, 0.001)


func test_escrow_prevents_overselling_and_cancelling_refunds() -> void:
	var p: Town = _player()
	p.stock["wood"] = 8.0
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	assert_almost_eq(float(p.stock["wood"]), 3.0, 0.001, "5 wood is escrowed")
	assert_true(Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0).is_empty(),
		"the escrowed stock cannot be offered twice")
	# The merchant buys one lot: the player receives 1 gold + the 20% seller bonus.
	_merchant()
	assert_true(Game.take_trade_lot(int(offer["id"]), "merchant"))
	assert_almost_eq(float(p.stock["wood"]), 3.0, 0.001, "the sold lot came out of escrow")
	assert_almost_eq(Treasury.total_silver(p), 303, 0.001, "300 + 1s ask + 2s seller bonus (board gold is silver value)")
	assert_eq(int(offer["lots_left"]), 4)
	assert_true(Game.cancel_trade_offer(int(offer["id"])))
	assert_almost_eq(float(p.stock["wood"]), 7.0, 0.001, "4 unsold lots x 1 refunded")
	assert_true(Game.trade_offers_of("player").is_empty())


func test_ai_posts_an_offer_and_the_player_can_take_it() -> void:
	var m: Town = _merchant()
	m.stock = {"wood": 10.0, "stone": 80.0, "iron": 80.0, "grain": 80.0, "gold": 200, "silver": 0}
	var offer: Dictionary = Game.ai_post_trade("merchant", true)
	assert_false(offer.is_empty(), "the AI posts a surplus-for-deficit offer")
	assert_eq(String(offer["owner"]), "merchant")
	assert_gt(int(offer["lots_left"]), 0)
	assert_eq(String(offer["give"]), "stone")
	assert_eq(String(offer["want"]), "wood")
	assert_almost_eq(float(m.stock["stone"]), 80.0 - float(offer["give_amount"]), 0.001, "give side escrowed")
	var p: Town = _player()
	var stone_before: float = float(p.stock["stone"])
	var wood_before: float = float(p.stock["wood"])
	assert_true(Game.take_trade_lot(int(offer["id"])))
	assert_almost_eq(float(p.stock["stone"]), stone_before + float(offer["give_per_lot"]), 0.001)
	assert_almost_eq(float(p.stock["wood"]), wood_before - float(offer["want_per_lot"]), 0.001)
	assert_almost_eq(float(m.stock["wood"]), 10.0 + float(offer["want_per_lot"]), 0.001)


func test_ai_buys_a_player_offer() -> void:
	var p: Town = _player()
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	var gold_before: float = float(Treasury.total_silver(p))
	var m: Town = _merchant()
	var merchant_wood: float = float(m.stock["wood"])
	assert_true(Game.ai_take_trade("merchant", true), "the merchant is short of wood")
	assert_almost_eq(Treasury.total_silver(p), int(gold_before) + int(offer["want_per_lot"]) + TradeBoard.bonus_silver(offer, 1), 0.001, "ask plus seller bonus")
	assert_almost_eq(float(m.stock["wood"]), merchant_wood + float(offer["give_per_lot"]), 0.001)
	assert_eq(int(offer["lots_left"]), 4)


func test_swap_exchange_and_gift_never_eat_overflow() -> void:
	var p: Town = _player()
	p.set_level("market", 1)
	p.stock["wood"] = 100.0
	p.stock["iron"] = Economy.cap(p, "iron") - 1.0
	var wood_before: float = float(p.stock["wood"])
	assert_false(Trade.swap(p, "wood", "iron", 20.0), "10 iron would overflow")
	assert_almost_eq(float(p.stock["wood"]), wood_before, 0.001, "no wood spent")
	var ex := Exchange.new()
	p.stock["wood"] = Economy.cap(p, "wood") - 5.0
	p.stock["gold"] = 100
	p.stock["silver"] = 0
	var gold_before: float = float(Treasury.total_silver(p))
	var cost: int = ex.buy_cost("wood", 5.0)
	assert_almost_eq(float(ex.mid_price("wood")), 10.0, 0.001, "shared market base price in silver")
	assert_true(ex.buy(p, "wood", 100.0), "fills the 5 units of room")
	assert_almost_eq(float(p.stock["wood"]), Economy.cap(p, "wood"), 0.001)
	assert_almost_eq(float(Treasury.total_silver(p)), gold_before - cost, 0.01,
		"only the 5 units that fit are charged at the market buy price")
	var m: Town = _merchant()
	m.stock["grain"] = Economy.cap(m, "grain") - 2.0
	p.stock["grain"] = 50.0
	assert_true(Game.gift("player", "merchant", "grain", 10.0))
	assert_almost_eq(float(p.stock["grain"]), 48.0, 0.001, "only the 2 that fit leave the giver")
	assert_almost_eq(float(m.stock["grain"]), Economy.cap(m, "grain"), 0.001)


func test_ai_can_sell_a_surplus_for_gold() -> void:
	var m: Town = _merchant()
	m.stock = {"wood": 100.0, "stone": 100.0, "iron": 20.0, "grain": 100.0, "gold": 5, "silver": 0}
	var offer: Dictionary = Game.ai_post_trade("merchant", true)
	assert_false(offer.is_empty(), "a gold-short AI posts a surplus for gold")
	assert_eq(String(offer["want"]), "gold")
	assert_gt(int(offer["lots_left"]), 0)


func test_exchange_refuses_to_trade_gold_for_gold() -> void:
	var ex := Exchange.new()
	var p: Town = _player()
	var gold: float = float(Treasury.total_silver(p))
	assert_false(ex.sell(p, "gold", 1.0))
	assert_false(ex.buy(p, "gold", 1.0))
	assert_almost_eq(float(Treasury.total_silver(p)), gold, 0.001)


func test_board_per_owner_limit_and_new_game_clears_it() -> void:
	_player()
	Game.player_town().stock["wood"] = 100.0
	for i: int in 3:
		assert_false(Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0).is_empty())
	assert_string_contains(Game.trade_board_block_reason("player", "wood", "gold", Vector2i(1, 1), 5.0), "already")
	Game.new_game(12)
	assert_eq(Game.trade_offers_of("player").size(), 0, "new game clears player offers")
	assert_eq(Game.trade_offers.size(), 0, "no guild offers; the Bank's first is at 2:00")


func test_offer_expires_and_refunds_the_unsold_escrow() -> void:
	var p: Town = _player()
	p.stock["wood"] = 20.0
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	assert_almost_eq(float(p.stock["wood"]), 15.0, 0.001, "5 escrowed")
	var expiry: float = TradeBoard.expiry_seconds()
	assert_almost_eq(TradeBoard.expiry_left(offer, Game.clock), expiry, 0.001)
	Game.step(expiry - 1.0)
	assert_false(Game.trade_offer(int(offer["id"])).is_empty(), "one second short: still live")
	assert_almost_eq(TradeBoard.expiry_left(offer, Game.clock), 1.0, 0.01, "countdown reaches 1 s")
	Game.step(2.0)
	assert_true(Game.trade_offer(int(offer["id"])).is_empty(), "expired and removed")
	assert_almost_eq(float(p.stock["wood"]), 20.0, 0.001, "remaining escrow refunded")
	assert_string_contains(str(Game.events), "expired")


func test_full_warehouse_refund_keeps_the_overflow_in_escrow() -> void:
	var p: Town = _player()
	p.stock["wood"] = 10.0
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_almost_eq(float(p.stock["wood"]), 5.0, 0.001)
	# Production fills the store while the offer is live.
	p.stock["wood"] = Economy.cap(p, "wood")
	assert_true(Game.cancel_trade_offer(int(offer["id"])))
	assert_almost_eq(float(p.stock["wood"]), Economy.cap(p, "wood"), 0.001, "nothing fit right now")
	assert_almost_eq(float(p.pending_refunds.get("wood", 0.0)), 5.0, 0.001, "the overflow is parked, not destroyed")
	# Spend a little room and the pending refund moves back into stock.
	p.stock["wood"] = Economy.cap(p, "wood") - 10.0
	Economy.tick(p, 0.01, Game.rng)
	assert_almost_eq(float(p.stock["wood"]), Economy.cap(p, "wood") - 5.0, 0.001)
	assert_false(p.pending_refunds.has("wood"), "the pending refund is settled")


func test_a_better_offer_outbids_and_refunds_the_worse_one() -> void:
	var m: Town = _merchant()
	m.stock["wood"] = 50.0
	var old: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(old.is_empty())
	assert_almost_eq(float(m.stock["wood"]), 45.0, 0.001)
	var p: Town = _player()
	p.stock["wood"] = 50.0
	var better: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(2, 1), 4.0)
	assert_false(better.is_empty(), "2 wood per 1 gold is better for the taker")
	assert_true(Game.trade_offer(int(old["id"])).is_empty(), "the worse offer is replaced")
	assert_almost_eq(float(m.stock["wood"]), 50.0, 0.001, "its escrow comes back")
	assert_eq(Game.trade_offers_of("baron").size(), 0)
	assert_false(Game.trade_offers_of("player").is_empty())
	assert_string_contains(str(Game.events), "Your trade was outbid")


func test_ai_outbids_a_player_offer_too() -> void:
	var p: Town = _player()
	var old: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(old.is_empty())
	var m: Town = _merchant()
	m.stock["wood"] = 50.0
	var better: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(2, 1), 4.0)
	assert_false(better.is_empty())
	assert_true(Game.trade_offer(int(old["id"])).is_empty())
	assert_almost_eq(float(p.stock["wood"]), 50.0, 0.001, "the player's escrow is refunded safely")
	assert_string_contains(str(Game.events), "Your trade was outbid")


func test_board_cap_is_data_driven_and_blocks_the_next_offer() -> void:
	Game.trade_offers.clear()
	assert_eq(TradeBoard.board_cap(), 14)
	# L1 owners keep 3 offers each; the merchant at L2 keeps 5. 3+3+3+5 = 14.
	var l1: Array[String] = ["player", "baron", "warlord"]
	for owner: String in l1:
		var t: Town = Game.town(owner)
		_open_market(t)
		t.stock["wood"] = 100.0
		for i: int in 3:
			assert_false(Game.place_trade_offer(owner, "wood", "gold", Vector2i(1, 1), 5.0).is_empty(),
				"%s offer %d" % [owner, i + 1])
	var m: Town = Game.town("merchant")
	_open_market(m)
	m.set_level("market", 2)
	m.stock["wood"] = 100.0
	for i: int in 5:
		assert_false(Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0).is_empty(),
			"merchant L2 offer %d" % (i + 1))
	assert_eq(Game.trade_offers.size(), TradeBoard.board_cap())
	assert_string_contains(Game.trade_board_block_reason("player", "wood", "gold", Vector2i(1, 1), 5.0), "full")
	assert_true(Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0).is_empty())


func test_market_l1_is_cheap_and_builds_in_10s_at_town_hall_1() -> void:
	var t: Town = Town.create_start("t", "Test", "player", Color.BLUE)
	assert_eq(t.level("town_hall"), 1, "no Town Hall 2 requirement for the Market")
	var plot: int = t.free_plot()
	assert_eq(Town.level_cost("market", 1), {"wood": 15.0, "stone": 10.0})
	assert_eq(Town.level_time("market", 1), 10.0)
	assert_eq(t.build_block_reason(plot, "market"), "", "affordable from the opening 50/50")
	assert_true(t.start_build(plot, "market"))
	assert_almost_eq(float(t.stock["wood"]), 35.0, 0.001)
	assert_almost_eq(float(t.stock["stone"]), 40.0, 0.001)
	assert_almost_eq(float(t.stock["iron"]), 50.0, 0.001, "no iron at L1")
	assert_eq(t.advance_queue(9.5).size(), 0)
	assert_eq(t.advance_queue(0.6).size(), 1)
	assert_eq(t.level("market"), 1)
	assert_eq(Town.town_hall_needed("market", 2), 2, "L2 still needs TH2")
	assert_eq(Town.town_hall_needed("market", 3), 3, "L3 still needs TH3")
	assert_eq(Town.level_cost("market", 2), {"wood": 120.0, "stone": 75.0, "iron": 15.0})
	assert_eq(Town.level_time("market", 2), 67.5)
	assert_eq(Town.level_cost("market", 3), {"wood": 256.0, "stone": 192.0, "iron": 24.0})
	assert_eq(Town.level_time("market", 3), 153.0)


func test_no_market_blocks_place_take_swap_and_exchange() -> void:
	var p: Town = Game.player_town()
	var m: Town = _merchant()
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "iron", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	assert_true(Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0).is_empty(),
		"no Market: cannot post")
	assert_string_contains(Game.trade_board_block_reason("player", "wood", "gold", Vector2i(1, 1), 5.0), "Build a Market")
	assert_false(Game.take_trade_lot(int(offer["id"]), "player"), "no Market: cannot take")
	assert_string_contains(TradeBoard.buy_block_reason(offer, p, m), "Build a Market")
	assert_false(Game.market_swap("player", "wood", "iron", 30.0), "no Market: no Quick Swap")
	assert_string_contains(Game.market_swap_block_reason("player", "wood", "iron", 30.0), "Build a Market")
	assert_false(Game.exchange_trade("player", "wood", 1.0, true), "no Market: cannot Exchange-buy")
	assert_false(Game.exchange_trade("player", "wood", 1.0, false), "no Market: cannot Exchange-sell")
	assert_string_contains(Game.exchange_block_reason("player", "wood", 1.0, true), "Build a Market")
	assert_string_contains(Game.trade_block_reason("player", 10.0), "Build a Market", "direct offers need a Market too")


func test_market_l1_offer_and_open_offer_caps() -> void:
	var p: Town = _player()
	p.stock["wood"] = 100.0
	assert_eq(TradeBoard.max_offer(1), 30)
	assert_eq(TradeBoard.max_offers_per_owner(1), 3)
	for i: int in 3:
		assert_false(Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 20.0).is_empty(),
			"offer %d at the L1 cap" % (i + 1))
	var reason: String = Game.trade_board_block_reason("player", "wood", "gold", Vector2i(1, 1), 20.0)
	assert_string_contains(reason, "already have 3 offers")


func test_ai_needs_a_market_then_uses_the_same_caps() -> void:
	var m: Town = Game.town("merchant")
	m.stock = {"wood": 100.0, "stone": 100.0, "iron": 100.0, "grain": 100.0, "gold": 200, "silver": 0}
	assert_true(Game.ai_post_trade("merchant", true).is_empty(), "no Market: no AI offer")
	assert_false(Game.ai_take_trade("merchant", true), "no Market: no AI taking")
	assert_false(Game.exchange_trade("merchant", "wood", 1.0, true), "no Market: no AI Exchange buy")
	var p: Town = _player()
	p.stock["wood"] = 50.0
	m.stock["wood"] = 0.0
	m.stock["iron"] = 100.0
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "iron", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	assert_false(Game.ai_take_trade("merchant", true), "still no Market, still no taking")
	m.set_level("market", 1)
	assert_true(Game.ai_take_trade("merchant", true), "Market L1 unlocks AI taking")
	m.stock = {"wood": 100.0, "stone": 100.0, "iron": 100.0, "grain": 100.0, "gold": 200, "silver": 0}
	var ai_offer: Dictionary = Game.ai_post_trade("merchant", true)
	assert_false(ai_offer.is_empty(), "Market L1 unlocks AI posting")
	assert_lte(int(ai_offer["give_amount"]), 30, "AI uses the L1 max offer")
	m.stock["wood"] = 100.0
	assert_true(Game.exchange_trade("merchant", "wood", 40.0, false), "AI uses the L1 Exchange volume")
	assert_false(Game.exchange_trade("merchant", "wood", 1.0, false))
	assert_string_contains(Game.exchange_block_reason("merchant", "wood", 1.0, false), "volume")

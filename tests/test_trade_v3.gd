extends GutTest
## Trade board v3 (docs/REDESIGN_ECONOMY_SLOTS.md section 15): Take All,
## multi-accept offers, the Bank matchmaker, size caps, no expiry, owner slots
## and the larger board cap.

func before_each() -> void:
	Game.new_game(1502)
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func _open(t: Town) -> Town:
	if t != null and t.level("market") < 1:
		t.set_level("market", 1)
	return t


func _merchant() -> Town:
	var m: Town = _open(Game.town("merchant"))
	m.stock["wood"] = 100.0
	m.stock["stone"] = 100.0
	m.stock["gold"] = 100
	return m


func test_take_one_lot_then_take_all_in_one_action() -> void:
	var m: Town = _merchant()
	var p: Town = _open(Game.player_town())
	p.stock["gold"] = 30
	var offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(offer.is_empty())
	assert_eq(int(offer["lots_left"]), 5)
	var wood0: float = float(p.stock["wood"])
	assert_true(Game.take_trade_lot(int(offer["id"])), "one lot")
	assert_eq(int(offer["lots_left"]), 4)
	assert_eq(Game.take_trade_all(int(offer["id"])), 4, "all remaining lots in one call")
	assert_true(Game.trade_offer(int(offer["id"])).is_empty(), "sold out")
	assert_almost_eq(float(p.stock["wood"]), wood0 + 5.0, 0.001)
	assert_eq(Treasury.gold(p), 25, "five 1g asks")


func test_take_all_stops_at_what_the_taker_can_afford_and_fit() -> void:
	var m: Town = _merchant()
	var p: Town = _open(Game.player_town())
	p.stock["gold"] = 2
	var gold_offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_eq(Game.take_trade_all(int(gold_offer["id"])), 2, "only two 1g lots are affordable")
	assert_eq(int(gold_offer["lots_left"]), 3)
	# Room: the taker can fit only two more wood units.
	var room_offer: Dictionary = Game.place_trade_offer("merchant", "wood", "stone", Vector2i(1, 1), 5.0)
	p.stock["wood"] = Economy.cap(p, "wood") - 2.0
	p.stock["stone"] = 50.0
	assert_eq(Game.take_trade_all(int(room_offer["id"])), 2, "only two units fit")
	assert_almost_eq(float(p.stock["wood"]), Economy.cap(p, "wood"), 0.001)


func test_market_trade_size_caps_are_25_250_1000() -> void:
	assert_eq([TradeBoard.max_offer(1), TradeBoard.max_offer(2), TradeBoard.max_offer(3)], [25, 250, 1000])
	var p: Town = _open(Game.player_town())
	p.stock["wood"] = 1500.0
	assert_string_contains(Game.trade_board_block_multi_reason("player", "wood", 26.0, [{"res": "gold", "per_lot": 1}]), "allows 25")
	assert_false(Game.place_trade_offer_multi("player", "wood", 25.0, [{"res": "gold", "per_lot": 1}]).is_empty())
	p.set_level("market", 2)
	p.stock["wood"] = 300.0
	assert_string_contains(Game.trade_board_block_multi_reason("player", "wood", 251.0, [{"res": "gold", "per_lot": 1}]), "allows 250")
	p.set_level("market", 3)
	p.set_level("town_hall", 3)
	p.stock["wood"] = 1100.0
	assert_false(Game.place_trade_offer_multi("player", "wood", 1000.0, [{"res": "gold", "per_lot": 1}]).is_empty())


func test_multi_accept_offer_lets_the_taker_pick_any_accept() -> void:
	var p: Town = _open(Game.player_town())
	p.stock["wood"] = 50.0
	p.stock["gold"] = 30
	var offer: Dictionary = Game.place_trade_offer_multi("player", "wood", 10.0,
		[{"res": "stone", "per_lot": 2}, {"res": "gold", "per_lot": 1}])
	assert_false(offer.is_empty())
	assert_eq((offer["accepts"] as Array).size(), 2)
	assert_eq(String(offer["accepts"][0]["res"]), "stone")
	assert_eq(int(offer["give_per_lot"]), 1)
	assert_eq(int(offer["lots_left"]), 10)
	var m: Town = _merchant()
	var stone0: float = float(m.stock["stone"])
	assert_true(Game.take_trade_lot(int(offer["id"]), "merchant"), "takes the first accepted resource")
	assert_almost_eq(float(m.stock["stone"]), stone0 - 2.0, 0.001)
	assert_eq(int(offer["lots_left"]), 9)
	m.stock["stone"] = 0.0
	var gold0: int = Treasury.gold(m)
	assert_true(Game.take_trade_lot(int(offer["id"]), "merchant"), "falls back to gold")
	assert_eq(Treasury.gold(m), gold0 - 1)
	assert_eq(int(offer["lots_left"]), 8)


func test_bank_matchmaker_matches_a_compatible_pair_and_pays_both() -> void:
	var p: Town = _open(Game.player_town())
	var m: Town = _merchant()
	p.stock["wood"] = 100.0
	p.stock["stone"] = 100.0
	m.stock["wood"] = 100.0
	m.stock["stone"] = 100.0
	var p_gold: int = Treasury.gold(p)
	var m_gold: int = Treasury.gold(m)
	var first: Dictionary = Game.place_trade_offer_multi("player", "wood", 10.0,
		[{"res": "stone", "per_lot": 1}])
	assert_false(first.is_empty())
	var second: Dictionary = Game.place_trade_offer_multi("merchant", "stone", 10.0,
		[{"res": "wood", "per_lot": 1}])
	assert_false(second.is_empty())
	assert_true(Game.trade_offer(int(first["id"])).is_empty(), "older offer consumed")
	assert_true(Game.trade_offer(int(second["id"])).is_empty(), "younger offer consumed")
	assert_almost_eq(float(p.stock["wood"]), 90.0, 0.001, "player gave 10 wood")
	assert_almost_eq(float(p.stock["stone"]), 110.0, 0.001, "player received 10 stone")
	assert_almost_eq(float(m.stock["wood"]), 110.0, 0.001)
	assert_almost_eq(float(m.stock["stone"]), 90.0, 0.001)
	assert_eq(Treasury.gold(p), p_gold + 3, "seller 2g + taker 1g for the player")
	assert_eq(Treasury.gold(m), m_gold + 3, "seller 2g + taker 1g for the merchant")
	assert_eq(p.trade_bonus_used(Game.clock), 3)
	assert_eq(m.trade_bonus_used(Game.clock), 3)
	assert_string_contains(str(Game.events), "Bank matched your trade with")


func test_bank_matchmaker_does_not_match_incompatible_or_same_owner_offers() -> void:
	var p: Town = _open(Game.player_town())
	var m: Town = _merchant()
	p.stock["wood"] = 100.0
	p.stock["stone"] = 100.0
	m.stock["wood"] = 100.0
	m.stock["stone"] = 100.0
	var wants_gold: Dictionary = Game.place_trade_offer_multi("player", "wood", 10.0,
		[{"res": "gold", "per_lot": 1}])
	var wants_wood: Dictionary = Game.place_trade_offer_multi("merchant", "stone", 10.0,
		[{"res": "wood", "per_lot": 1}])
	assert_false(Game.trade_offer(int(wants_gold["id"])).is_empty(), "incompatible offer stays")
	assert_false(Game.trade_offer(int(wants_wood["id"])).is_empty(), "incompatible offer stays")
	Game.trade_offers.clear()
	# Two offers from the same owner never match each other.
	var a: Dictionary = Game.place_trade_offer_multi("player", "wood", 10.0,
		[{"res": "stone", "per_lot": 1}])
	var b: Dictionary = Game.place_trade_offer_multi("player", "stone", 10.0,
		[{"res": "wood", "per_lot": 1}])
	assert_false(Game.trade_offer(int(a["id"])).is_empty())
	assert_false(Game.trade_offer(int(b["id"])).is_empty())


func test_offers_do_not_expire_but_ai_stale_and_bank_offers_do() -> void:
	var p: Town = _open(Game.player_town())
	p.stock["wood"] = 50.0
	var offer: Dictionary = Game.place_trade_offer("player", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(TradeBoard.is_expired(offer, 100000.0), "player offers never expire")
	assert_eq(TradeBoard.expiry_left(offer, 0.0), -1.0)
	var m: Town = _merchant()
	var ai_offer: Dictionary = Game.place_trade_offer("merchant", "wood", "gold", Vector2i(1, 1), 5.0)
	assert_false(TradeBoard.is_expired(ai_offer, float(ai_offer["created_at"]) + 300.0))
	assert_true(TradeBoard.is_expired(ai_offer, float(ai_offer["created_at"]) + 301.0), "AI stale after 5 min")
	var bank: Dictionary = Bank.make_offer(999, 0.0)
	assert_false(TradeBoard.is_expired(bank, 89.0))
	assert_true(TradeBoard.is_expired(bank, 90.0), "the rare Bank offer keeps 90s")


func test_owner_slots_are_3_4_5_and_board_cap_is_30() -> void:
	assert_eq([TradeBoard.max_offers_per_owner(1), TradeBoard.max_offers_per_owner(2), TradeBoard.max_offers_per_owner(3)], [3, 4, 5])
	assert_eq(TradeBoard.board_cap(), 30)
	var p: Town = _open(Game.player_town())
	p.stock["wood"] = 100.0
	for i: int in 3:
		assert_false(Game.place_trade_offer_multi("player", "wood", 5.0, [{"res": "gold", "per_lot": 1}]).is_empty())
	assert_string_contains(Game.trade_board_block_multi_reason("player", "wood", 5.0, [{"res": "gold", "per_lot": 1}]),
		"already have 3")
	p.set_level("market", 2)
	assert_eq(TradeBoard.max_offers_per_owner(2), 4)
	p.set_level("market", 3)
	assert_eq(TradeBoard.max_offers_per_owner(3), 5)


func test_a_better_multi_offer_replaces_the_worse_one() -> void:
	var p: Town = _open(Game.player_town())
	p.stock["wood"] = 100.0
	var old: Dictionary = Game.place_trade_offer_multi("player", "wood", 20.0, [{"res": "stone", "per_lot": 2}])
	assert_false(old.is_empty())
	assert_almost_eq(float(p.stock["wood"]), 80.0, 0.001)
	var better: Dictionary = Game.place_trade_offer_multi("player", "wood", 20.0, [{"res": "stone", "per_lot": 1}])
	assert_false(better.is_empty(), "asking 1 stone per wood beats 2")
	assert_true(Game.trade_offer(int(old["id"])).is_empty(), "the worse offer is replaced")
	assert_almost_eq(float(p.stock["wood"]), 80.0, 0.001, "only the new offer is escrowed")
	assert_string_contains(str(Game.events), "Your trade was outbid")

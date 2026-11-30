extends GutTest
## Market v3 order book (docs/REDESIGN_ECONOMY_SLOTS.md section 16 A-C):
## standing asks, default/explicit reserves, cheapest-seller rate, multi-seller
## fills with whole-gold rounding, bid limits and the Bank fallback.

func before_each() -> void:
	Game.new_game(1601)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		var t: Town = Game.town(id)
		for r: String in OrderBook.RESOURCES:
			t.stock[r] = 0.0


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func _give(town_id: String, resource: String, units: float) -> Town:
	var t: Town = Game.town(town_id)
	t.stock[resource] = units
	return t


func test_market_rate_is_the_cheapest_ask_then_larger_available_then_town_id() -> void:
	var player: Town = _give("player", "wood", 300.0)
	var baron: Town = _give("baron", "wood", 300.0)
	var merchant: Town = _give("merchant", "wood", 300.0)
	Game.set_ask("player", "wood", 2)
	Game.set_ask("baron", "wood", 5)
	Game.set_ask("merchant", "wood", 4)
	var rate: Dictionary = Game.market_rate("wood")
	assert_eq(int(rate["ratio"]), 5, "5:1 is the cheapest (0.2g/unit)")
	assert_eq(String(rate["seller_town_id"]), "baron")
	assert_eq(int(rate["available"]), 175, "300 stock - 125 reserve")
	# Cheapest tie: the larger pile wins.
	Game.set_ask("baron", "wood", 4)
	baron.stock["wood"] = 400.0
	merchant.stock["wood"] = 300.0
	rate = Game.market_rate("wood")
	assert_eq(String(rate["seller_town_id"]), "baron", "larger available pile breaks the tie")
	# Same ratio and same pile: the lower town id wins.
	baron.stock["wood"] = 300.0
	rate = Game.market_rate("wood")
	assert_eq(String(rate["seller_town_id"]), "baron", "baron < merchant by id")
	assert_false(rate.is_empty())
	assert_eq(int(Game.market_rate("stone")["ratio"]), 0, "no stock: dry book")


func test_ask_ratio_clamps_to_one_through_five_and_defaults_to_three() -> void:
	var t: Town = _give("player", "wood", 300.0)
	assert_eq(int(Game.ask_of("player", "wood")["ratio"]), 3, "default 3:1")
	assert_eq(int(Game.set_ask("player", "wood", 0)["ratio"]), 1)
	assert_eq(int(Game.set_ask("player", "wood", 9)["ratio"]), 5)
	assert_eq(int(Game.set_ask("player", "wood", 4)["ratio"]), 4)
	assert_eq(int(Game.ask_of("player", "iron")["ratio"]), 3, "each resource has its own ask")
	assert_eq(int(Game.ask_of("player", "wood")["reserve"]), 125, "max(50, 25% of TH1's 500 cap)")
	assert_true(bool(Game.ask_of("player", "wood")["automatic_reserve"]), "no explicit reserve yet")


func test_reserves_default_and_explicit_are_respected() -> void:
	var player: Town = _give("player", "wood", 300.0)
	Game.set_ask("player", "wood", 3, 200)
	assert_eq(int(Game.ask_of("player", "wood")["reserve"]), 200)
	assert_eq(int(Game.ask_of("player", "wood")["available"]), 100, "300 - explicit 200")
	player.stock["wood"] = 180.0
	assert_eq(int(Game.ask_of("player", "wood")["available"]), 0, "below reserve: nothing for sale")
	# Automatic reserve again.
	Game.set_ask("player", "wood", 3, -1)
	assert_eq(int(Game.ask_of("player", "wood")["reserve"]), 125)
	# Grain: the player keeps two minutes of upkeep; AI towns use the smaller
	# Round-4 buffer so their granaries can actually trade with each other.
	var g: Town = _give("merchant", "grain", 2000.0)
	g.units = {"footman": 300}
	var p: Town = _give("player", "grain", 2000.0)
	p.units = {"footman": 300}
	var player_expected: int = maxi(125, int(ceili(Economy.upkeep(p) * 2.0)))
	var ai_expected: int = maxi(30, int(ceili(Economy.upkeep(g) * 0.75)))
	assert_eq(int(Game.ask_of("player", "grain")["reserve"]), player_expected, "player reserve unchanged")
	assert_eq(int(Game.ask_of("merchant", "grain")["reserve"]), ai_expected, "AI grain buffer")
	assert_eq(OrderBook.default_reserve(g, "grain"), player_expected, "AI buyers still target the full reserve")
	assert_true(ai_expected < player_expected, "AI sells grain above a smaller reserve")
	assert_true(player_expected > 125, "the upkeep reserve raises the player grain reserve")


func test_buy_fills_from_the_cheapest_sellers_with_whole_gold_rounding() -> void:
	_give("baron", "wood", 300.0)
	_give("merchant", "wood", 300.0)
	Game.town("baron").stock["gold"] = 0
	Game.town("merchant").stock["gold"] = 0
	Game.set_ask("baron", "wood", 5)
	Game.set_ask("merchant", "wood", 3)
	var player: Town = _give("player", "wood", 0.0)
	player.stock["gold"] = 100
	var result: Dictionary = Game.buy_resource("player", "wood", 200.0, 3)
	assert_eq(int(result["bought"]), 200)
	assert_eq(int(result["gold_spent"]), 44, "ceil(175/5)=35 then ceil(25/3)=9")
	var fills: Array = result["fills"]
	assert_eq(fills.size(), 2)
	assert_eq(String(fills[0]["seller_town_id"]), "baron", "5:1 is cheaper than 3:1")
	assert_eq(int(fills[0]["units"]), 175)
	assert_eq(int(fills[0]["gold"]), 35)
	assert_eq(String(fills[1]["seller_town_id"]), "merchant")
	assert_eq(int(fills[1]["units"]), 25)
	assert_eq(int(fills[1]["gold"]), 9)
	assert_eq(Treasury.gold(player), 56)
	assert_eq(Treasury.gold(Game.town("baron")), 35)
	assert_eq(Treasury.gold(Game.town("merchant")), 9)
	assert_almost_eq(float(player.stock["wood"]), 0.0, 0.001, "issue #202: the wood is on the road")
	Game.trade_roads.deliver_all()
	assert_almost_eq(float(player.stock["wood"]), 200.0, 0.001)
	assert_almost_eq(float(Game.town("baron").stock["wood"]), 125.0, 0.001)
	# A partial seller fill still rounds up: 4 units at 3:1 costs 2g.
	_give("merchant", "stone", 300.0)
	Game.set_ask("merchant", "stone", 3)
	player.stock["gold"] = 10
	var small: Dictionary = Game.buy_resource("player", "stone", 4.0, 3)
	assert_eq(int(small["gold_spent"]), 2, "ceil(4/3)")
	assert_eq(int(small["bought"]), 4)


func test_bid_limit_only_accepts_sellers_at_or_below_the_bid_price() -> void:
	_give("baron", "wood", 300.0)
	_give("merchant", "wood", 300.0)
	Game.set_ask("baron", "wood", 5)
	Game.set_ask("merchant", "wood", 2)
	var player: Town = _give("player", "wood", 0.0)
	player.stock["gold"] = 100
	var result: Dictionary = Game.buy_resource("player", "wood", 200.0, 4)
	assert_eq(int(result["bought"]), 175, "bid 4 rejects the 2:1 ask")
	assert_eq(int(result["gold_spent"]), 35)
	assert_eq((result["fills"] as Array).size(), 1)
	# Bid 1 accepts everything (1/N <= 1 for every N).
	var all: Dictionary = Game.buy_resource("player", "wood", 20.0, 1)
	assert_eq(int(all["bought"]), 20, "the 2:1 seller is acceptable at bid 1")


func test_storage_room_and_no_self_purchase() -> void:
	var player: Town = _give("player", "wood", 125.0)
	Game.set_ask("player", "wood", 5)
	player.stock["gold"] = 100
	var mine: Dictionary = Game.buy_resource("player", "wood", 10.0, 1)
	assert_eq(int(mine["bought"]), 0, "can't buy from your own ask")
	_give("merchant", "wood", 300.0)
	Game.set_ask("merchant", "wood", 5)
	player.stock["wood"] = Economy.cap(player, "wood") - 10.0
	var room: Dictionary = Game.buy_resource("player", "wood", 50.0, 0)
	assert_eq(int(room["bought"]), 10, "only the free room is bought")
	Game.trade_roads.deliver_all()
	assert_almost_eq(float(player.stock["wood"]), Economy.cap(player, "wood"), 0.001)
	assert_eq(int(room["gold_spent"]), 2, "ceil(10/5)")


func test_empty_book_falls_back_to_the_bank_only_for_any_price() -> void:
	var player: Town = _give("player", "wood", 0.0)
	player.stock["gold"] = 100
	var limited: Dictionary = Game.buy_resource("player", "wood", 10.0, 1)
	assert_eq(int(limited["bought"]), 0, "a real bid never pays the 1.5g fallback")
	assert_eq(int(limited["gold_spent"]), 0)
	var any: Dictionary = Game.buy_resource("player", "wood", 10.0, 0)
	assert_eq(int(any["bought"]), 10)
	assert_eq(int(any["gold_spent"]), 15, "ceil(10 x 1.5)")
	assert_eq(Treasury.gold(player), 85)
	var fill: Dictionary = (any["fills"] as Array)[0]
	assert_true(bool(fill["bank"]))
	assert_eq(int(fill["units"]), 10)


func test_bank_fallback_buyer_pays_one_gold_per_eight_units_floored() -> void:
	var t: Town = _give("player", "wood", 87.0)
	t.stock["gold"] = 0
	assert_eq(Game.bank_gain("player", "wood", 87.0), 10, "floor(87/8)")
	assert_true(Game.bank_sell("player", "wood", 87.0), "selling is always possible")
	assert_almost_eq(float(t.stock["wood"]), 0.0, 0.001)
	assert_eq(Treasury.gold(t), 10)
	assert_true(Game.bank_sell("player", "wood", 0.0) == false, "nothing to sell")
	t.stock["wood"] = 7.0
	assert_true(Game.bank_sell("player", "wood", 7.0), "7 units can be sold for 0g")
	assert_eq(Treasury.gold(t), 10)
	assert_eq(Game.bank_surplus_amount("player", "wood"), 0.0, "below reserve")


func test_asks_and_buys_need_no_market() -> void:
	var player: Town = Game.player_town()
	assert_eq(player.level("market"), 0, "no Market built")
	_give("player", "wood", 300.0)
	assert_false(Game.set_ask("player", "wood", 4).is_empty(), "asks from minute one")
	assert_eq(int(Game.ask_of("player", "wood")["ratio"]), 4)
	_give("merchant", "stone", 300.0)
	Game.set_ask("merchant", "stone", 4)
	player.stock["gold"] = 10
	var result: Dictionary = Game.buy_resource("player", "stone", 8.0, 4)
	assert_eq(int(result["bought"]), 8, "buying needs no Market")
	assert_eq(int(result["gold_spent"]), 2)


func test_list_surplus_sets_asks_without_selling() -> void:
	var t: Town = _give("player", "wood", 400.0)
	t.stock["stone"] = 20.0
	var listed: int = Game.list_surplus("player", "wood")
	assert_eq(listed, 1)
	assert_eq(int(Game.ask_of("player", "wood")["ratio"]), 5, "big surplus lists cheap")
	assert_almost_eq(float(t.stock["wood"]), 400.0, 0.001, "listing does not sell")
	assert_eq(int(Game.ask_of("player", "stone")["ratio"]), 3, "the other resource was untouched")
	assert_eq(Game.list_surplus("player", "stone"), 0, "stone is below its reserve")


## Issue #187: List surplus keeps the AI's small buffer on wood / stone / iron.
func test_list_surplus_uses_player_ask_reserve() -> void:
	var t: Town = _give("player", "stone", 0.0)
	var reserve: int = int(OrderBook.config()["player_ask_reserve"])
	assert_eq(reserve, int(OrderBook.config()["ai_ask_reserve"]), "same buffer as the AI lords")
	t.stock["stone"] = float(reserve + 40)
	assert_eq(Game.list_surplus("player", "stone"), 1, "stone above the small reserve lists")
	assert_eq(int(Game.ask_of("player", "stone")["reserve"]), reserve)
	assert_eq(Game.list_reserve(t, "grain"), -1, "grain keeps its automatic upkeep reserve")

extends GutTest
## Issue #232: the one Market screen (MarketDesk sim + MarketPanel UI).


func before_each() -> void:
	Game.new_game(1713)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		var t: Town = Game.town(id)
		for r: String in MarketDesk.RESOURCES:
			t.stock[r] = 0.0


func after_each() -> void:
	Game.paused = false
	Game.campaign.mission_id = ""


func test_three_line_explanation() -> void:
	assert_eq(MarketDesk.EXPLAIN.size(), 3)
	for line: String in MarketDesk.EXPLAIN:
		assert_lt(line.length(), 90, "short line: " + line)


func test_sell_ten_pays_gold_at_once() -> void:
	var p: Town = Game.player_town()
	p.stock["wood"] = 25.0
	var gold_before: int = Treasury.gold(p)
	var quote: int = MarketDesk.sell_gold("wood", 10.0)
	assert_gt(quote, 0)
	assert_eq(Game.market_sell(p.id, "wood"), quote)
	assert_eq(Treasury.gold(p), gold_before + quote)
	assert_almost_eq(float(p.stock["wood"]), 15.0, 0.001)
	p.stock["wood"] = 5.0
	assert_eq(Game.market_sell(p.id, "wood"), 0, "need 10 to sell 10")
	assert_ne(MarketDesk.sell_block_reason(p, "wood"), "")


func test_sell_price_follows_supply_and_never_drops_below_the_bank() -> void:
	assert_gte(MarketDesk.sell_gold("stone", 10.0), Bank.sell_gain("stone", 10.0))
	var dear: int = MarketDesk.sell_gold("stone", 100.0)
	# A cheap seller floods the book: the going rate (and sell price) falls.
	Game.town("baron").stock["stone"] = 500.0
	Game.set_ask("baron", "stone", OrderBook.ratio_max())
	assert_lte(MarketDesk.sell_gold("stone", 100.0), dear)


func test_buy_ten_uses_a_lords_goods_then_the_bank_at_the_quoted_price() -> void:
	var p: Town = Game.player_town()
	Treasury.add(p, 200)
	var baron: Town = Game.town("baron")
	baron.stock["wood"] = 300.0
	Game.set_ask("baron", "wood", 5)
	var quote: int = MarketDesk.buy_cost(p.id, "wood", 10.0)
	assert_gt(quote, 0)
	var gold_before: int = Treasury.gold(p)
	var got: Dictionary = Game.market_buy(p.id, "wood")
	assert_eq(int(got["bought"]), 10)
	assert_eq(int(got["gold_spent"]), quote, "charged what the row showed")
	assert_eq(Treasury.gold(p), gold_before - quote)
	Game.trade_roads.deliver_all()
	assert_almost_eq(float(p.stock["wood"]), 10.0, 0.001, "the cart arrives")
	# Empty book: the Bank still sells.
	assert_gt(MarketDesk.buy_cost(p.id, "iron", 10.0), 0)
	assert_eq(int(Game.market_buy(p.id, "iron")["bought"]), 10)


func test_market_panel_rows_buttons_and_no_scrolling() -> void:
	var p: Town = Game.player_town()
	p.stock["grain"] = 40.0
	var panel := MarketPanel.new()
	add_child_autofree(panel)
	await wait_process_frames(1)
	for r: String in MarketDesk.RESOURCES:
		for n: String in ["Have_", "SellPrice_", "BuyPrice_", "Sell_", "Buy_"]:
			assert_not_null(panel.find_child(n + r, true, false), n + r)
	assert_eq((panel.find_child("Have_grain", true, false) as Label).text, "40")
	assert_eq(panel.find_children("*", "ScrollContainer", true, false).size(), 0, "nothing scrolls")
	var sell: Button = panel.find_child("Sell_grain", true, false)
	assert_false(sell.disabled)
	assert_true((panel.find_child("Sell_wood", true, false) as Button).disabled, "no wood to sell")
	sell.pressed.emit()
	assert_almost_eq(float(p.stock["grain"]), 30.0, 0.001)
	assert_string_contains(panel.status.text, "Sold 10 grain")


func test_ai_sells_surplus_through_the_desk() -> void:
	var baron: Town = Game.town("baron")
	baron.stock["stone"] = 400.0
	var gold_before: int = Treasury.gold(baron)
	assert_true(Game.ai_bank_sell("baron", true))
	assert_gt(Treasury.gold(baron), gold_before)
	assert_eq(int(float(baron.stock["stone"])) % MarketDesk.lot(), 0, "sold in lots of 10")

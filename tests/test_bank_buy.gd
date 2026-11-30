extends GutTest
## Bank buy side (owner 23:03, docs/REDESIGN_ECONOMY_SLOTS.md section 13):
## the Bank sells every resource at 130% of the market mid rounded up, paid
## through Treasury (silver first), sharing the Exchange volume cap; the sell
## side stays at 45%. Also covers the one buy price, grain reserves and the
## quick grain button and price board.

func before_each() -> void:
	Game.new_game(7301)
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func _player() -> Town:
	return Game.player_town()


func _stock(gold: int, silver: int) -> Town:
	var t: Town = _player()
	t.stock["gold"] = gold
	t.stock["silver"] = silver
	return t


func test_bank_buy_price_is_130_percent_rounded_up_and_above_market_and_sell() -> void:
	var t: Town = _player()
	t.set_level("market", 1)
	assert_eq(float(Bank.config().get("buy_markup", 0.0)), 1.3, "data: bank.buy_markup")
	assert_eq(Game.bank_buy_price("wood"), 13, "ceil(10 x 1.30)")
	assert_eq(Game.bank_buy_price("stone"), 13)
	assert_eq(Game.bank_buy_price("iron"), 26, "ceil(20 x 1.30)")
	assert_eq(Game.bank_buy_price("grain"), 13)
	assert_eq(Game.bank_sell_price("wood"), 4, "the poor 45% buy-from-you rate stays")
	assert_eq(Game.bank_sell_price("iron"), 9)
	for r: String in Bank.RESOURCES:
		assert_gt(Game.bank_buy_price(r), int(Game.market.price(r)), r + " buy > market")
		assert_gt(int(Game.market.price(r)), Game.bank_sell_price(r), r + " market > sell")
	Game.market.prices["wood"] = 10.05
	assert_eq(Game.bank_buy_price("wood"), 14, "13.065 rounds up to 14")
	assert_eq(Game.bank_sell_price("wood"), 4, "4.5225 floors to 4")


func test_bank_buy_pays_silver_first_then_breaks_gold() -> void:
	var t: Town = _stock(1, 5)
	t.set_level("market", 1)
	t.stock["wood"] = 0.0
	assert_true(Game.bank_buy("player", "wood", 1.0), "1 wood at 13s from 1g 5s")
	assert_almost_eq(float(t.stock["wood"]), 1.0, 0.001)
	assert_eq([t.gold(), t.silver()], [0, 2], "5s first, then one 1g coin broken, 2s change")
	assert_almost_eq(t.exchange_volume_used(Game.clock), 1.0, 0.001, "buying counts against the Exchange cap")


func test_bank_buy_is_blocked_when_short_or_no_market_or_no_room_or_volume_used() -> void:
	var t: Town = _stock(0, 12)
	t.set_level("market", 1)
	t.stock["wood"] = 0.0
	assert_false(Game.bank_buy("player", "wood", 1.0), "12s cannot pay 13s")
	assert_eq(Treasury.total_silver(t), 12, "a failed buy moves nothing")
	assert_string_contains(Game.bank_buy_block_reason("player", "wood", 1.0), "money")

	t.set_level("market", 0)
	assert_false(Game.bank_buy("player", "wood", 1.0))
	assert_string_contains(Game.bank_buy_block_reason("player", "wood", 1.0), "Build a Market")

	t.set_level("market", 1)
	t.stock["gold"] = 20
	t.stock["wood"] = Economy.cap(t, "wood")
	assert_false(Game.bank_buy("player", "wood", 1.0), "the store is full")
	assert_string_contains(Game.bank_buy_block_reason("player", "wood", 1.0), "Storage full")

	t.stock["wood"] = 0.0
	assert_true(t.spend_exchange_volume(40.0, Game.clock), "fill the L1 40-unit window")
	assert_false(Game.bank_buy("player", "wood", 1.0))
	assert_string_contains(Game.bank_buy_block_reason("player", "wood", 1.0), "volume")


func test_bank_buy_never_fills_beyond_the_storage_cap() -> void:
	var t: Town = _stock(20, 0)
	t.set_level("market", 1)
	t.stock["wood"] = Economy.cap(t, "wood") - 2.0
	assert_true(Game.bank_buy("player", "wood", 10.0), "the Bank fills only the 2 units of room")
	assert_almost_eq(float(t.stock["wood"]), Economy.cap(t, "wood"), 0.001)
	assert_eq(Treasury.total_silver(t), 200 - 26, "charged for the 2 units that fit at 13s")


func test_old_exchange_buy_path_uses_the_same_bank_price() -> void:
	var t: Town = _stock(20, 0)
	t.set_level("market", 1)
	t.stock["wood"] = 0.0
	assert_eq(Game.exchange.buy_cost("wood", 1.0), 13, "Exchange helpers read the one buy price")
	assert_true(Game.exchange_trade("player", "wood", 1.0, true))
	assert_eq(Treasury.total_silver(t), 187, "200 - the Bank's 13s, not the old 11s spread")
	assert_almost_eq(float(t.stock["wood"]), 1.0, 0.001)
	assert_string_contains(Game.exchange_block_reason("baron", "wood", 1.0, true), "Build a Market")


func test_sell_surplus_grain_keeps_the_reserve_and_two_minutes_of_upkeep() -> void:
	var t: Town = _player()
	t.set_level("market", 3)
	t.units = {"footman": 100}
	t.stock["grain"] = 300.0
	# max(50, 25% of the 300 cap = 75, 2 minutes x 60 grain/min = 120) = 120.
	assert_eq(Bank.surplus_reserve(t, "grain"), 120.0)
	assert_eq(Game.bank_surplus_amount("player", "grain"), 180.0)
	assert_eq(Game.bank_sell_surplus_grain_units("player"), 180, "the whole surplus moves")
	assert_almost_eq(float(t.stock["grain"]), 120.0, 0.001, "two minutes of upkeep kept")
	assert_true(Game.bank_sell_surplus_grain_units("player") == 0, "nothing above the reserve is left")
	t.units = {}
	t.stock["grain"] = 100.0
	assert_eq(Game.bank_sell_surplus_grain_units("player"), 25, "without an army the 25% cap reserve applies")
	assert_almost_eq(float(t.stock["grain"]), 75.0, 0.001)


func test_top_bar_quick_sell_grain_button_works_without_the_bank_panel() -> void:
	Game.player_town().set_level("market", 1)
	Game.player_town().units = {}
	Game.player_town().stock["grain"] = 100.0
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.ui
	ui.top_bar.call("refresh")
	var quick: Button = ui.top_bar.find_child("SellSurplusGrain", true, false)
	assert_not_null(quick, "the top bar carries a one-click grain sale")
	assert_false(quick.disabled, "grain above the reserve enables it")
	quick.pressed.emit()
	assert_almost_eq(float(Game.player_town().stock["grain"]), 75.0, 0.001, "reserve kept")
	assert_string_contains(str(Game.events), "Sold 25 surplus grain")


func test_bank_price_board_shows_both_prices_for_all_four_resources() -> void:
	Game.player_town().set_level("market", 1)
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.ui
	ui.call("open_modal", "bank")
	await wait_process_frames(1)
	var panel: Node = ui.modal.find_child("Bank", true, false)
	assert_not_null(panel)
	for r: String in Bank.RESOURCES:
		assert_not_null(panel.find_child("Row_" + r, true, false), "row " + r)
		var buy_at: Label = panel.find_child("Price_" + r, true, false)
		var sell_at: Label = panel.find_child("BuyPrice_" + r, true, false)
		assert_not_null(buy_at, "We buy at " + r)
		assert_not_null(sell_at, "We sell at " + r)
		assert_eq(buy_at.text, Currency.format(Game.bank_sell_price(r)), r + " buy-from-you price")
		assert_eq(sell_at.text, Currency.format(Game.bank_buy_price(r)), r + " sell-to-you price")
		assert_not_null(panel.find_child("Buy_%s_1" % r, true, false), "Buy 1 " + r)
		assert_not_null(panel.find_child("Buy_%s_5" % r, true, false), "Buy 5 " + r)
		assert_not_null(panel.find_child("Buy_%s_10" % r, true, false), "Buy 10 " + r)
		assert_not_null(panel.find_child("Sell_%s_all" % r, true, false), "Sell all " + r)
	assert_not_null(panel.find_child("SellSurplusGrain", true, false), "the prominent grain button lives on the panel")
	assert_not_null(panel.find_child("SellSurplus", true, false), "the all-resources surplus button stays")


func test_ai_bank_buy_is_shortfall_driven_and_obeys_coin_room_and_volume_caps() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("market", 1)
	baron.units = {}
	baron.stock = {"wood": 0.0, "stone": 100.0, "iron": 100.0, "grain": 100.0, "gold": 50, "silver": 0}
	assert_true(Game.ai_bank_buy("baron", true), "rich in coin and short of wood")
	assert_gt(float(baron.stock["wood"]), 0.0)
	assert_lte(float(baron.stock["wood"]), Economy.cap(baron, "wood"))
	assert_gt(float(baron.exchange_volume_used(Game.clock)), 0.0)
	assert_lte(float(baron.exchange_volume_used(Game.clock)), 40.0, "the AI obeys the Exchange cap")
	assert_lt(Treasury.total_silver(baron), 500, "it paid the Bank price")
	# Poor coin: no buy.
	baron.stock["gold"] = 10
	baron.stock["silver"] = 0
	baron.stock["wood"] = 0.0
	assert_false(Game.ai_bank_buy("baron", true), "not rich enough")
	# Volume exhausted: no buy.
	baron.stock["gold"] = 50
	baron.exchange_volume_events.clear()
	assert_true(baron.spend_exchange_volume(40.0, Game.clock))
	assert_false(Game.ai_bank_buy("baron", true), "the volume window is used up")
	# No Market: no buy.
	baron.set_level("market", 0)
	assert_false(Game.ai_bank_buy("baron", true))

extends GutTest
## Bank buy side (owner 23:03, docs/REDESIGN_ECONOMY_SLOTS.md sections 13 and
## 15): the Bank sells every resource at 130% of the market mid with the whole
## gold total rounded up, paid through Treasury, sharing the Exchange volume
## cap; the sell side stays at 45% of the whole total. Also covers the one buy
## price, grain reserves, the quick grain button and the price board.

func before_each() -> void:
	Game.new_game(7301)
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func _player() -> Town:
	return Game.player_town()


func _gold(gold: int) -> Town:
	var t: Town = _player()
	t.stock["gold"] = gold
	return t


func test_bank_prices_are_market_ratios_and_whole_gold_totals() -> void:
	var t: Town = _player()
	t.set_level("market", 1)
	assert_eq(float(Bank.config().get("buy_markup", 0.0)), 1.3, "data: bank.buy_markup")
	assert_almost_eq(Game.bank_buy_price("wood"), 1.3, 0.0001, "1g mid x 130%")
	assert_almost_eq(Game.bank_buy_price("iron"), 2.6, 0.0001, "2g mid x 130%")
	assert_almost_eq(Game.bank_sell_price("wood"), 0.45, 0.0001, "the poor 45% buy-from-you rate stays")
	assert_eq(Game.bank_gain("player", "wood", 10.0), 4, "10 x 0.45 floors to 4g")
	assert_eq(Bank.buy_cost("wood", 1.0), 2, "1.3g rounds the whole total up to 2g")
	assert_eq(Bank.buy_cost("wood", 10.0), 13, "10 x 1.3 = 13g exactly")
	assert_eq(Bank.buy_cost("iron", 1.0), 3, "2.6g rounds up to 3g")


func test_bank_buy_pays_whole_gold() -> void:
	var t: Town = _gold(5)
	t.set_level("market", 1)
	t.stock["wood"] = 0.0
	assert_true(Game.bank_buy("player", "wood", 1.0), "1 wood at 2g from 5g")
	assert_almost_eq(float(t.stock["wood"]), 1.0, 0.001)
	assert_eq(Treasury.gold(t), 3)
	assert_almost_eq(t.exchange_volume_used(Game.clock), 1.0, 0.001, "buying counts against the Exchange cap")


func test_bank_buy_is_blocked_when_short_or_no_market_or_no_room_or_volume_used() -> void:
	var t: Town = _gold(1)
	t.set_level("market", 1)
	t.stock["wood"] = 0.0
	assert_false(Game.bank_buy("player", "wood", 1.0), "1g cannot pay the 2g whole total")
	assert_eq(Treasury.gold(t), 1, "a failed buy moves nothing")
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
	var t: Town = _gold(20)
	t.set_level("market", 1)
	t.stock["wood"] = Economy.cap(t, "wood") - 2.0
	assert_true(Game.bank_buy("player", "wood", 10.0), "the Bank fills only the 2 units of room")
	assert_almost_eq(float(t.stock["wood"]), Economy.cap(t, "wood"), 0.001)
	assert_eq(Treasury.gold(t), 20 - 3, "2 units x 1.3g = 2.6g, whole total rounded up to 3g")


func test_old_exchange_buy_path_uses_the_same_bank_price() -> void:
	var t: Town = _gold(20)
	t.set_level("market", 1)
	t.stock["wood"] = 0.0
	assert_eq(Game.exchange.buy_cost("wood", 1.0), 2, "Exchange helpers read the one buy price")
	assert_true(Game.exchange_trade("player", "wood", 1.0, true))
	assert_eq(Treasury.gold(t), 18, "20 - the Bank's whole 2g")
	assert_almost_eq(float(t.stock["wood"]), 1.0, 0.001)
	assert_string_contains(Game.exchange_block_reason("baron", "wood", 1.0, true), "Build a Market")


func test_sell_surplus_grain_keeps_the_reserve_and_two_minutes_of_upkeep() -> void:
	var t: Town = _player()
	t.set_level("market", 3)
	t.units = {"footman": 100}
	t.stock["grain"] = 300.0
	# max(50, 25% of the 500 TH1 cap = 125, 2 minutes x 60 grain/min = 120) = 125.
	assert_eq(Bank.surplus_reserve(t, "grain"), 125.0)
	assert_eq(Game.bank_surplus_amount("player", "grain"), 175.0)
	assert_eq(Game.bank_sell_surplus_grain_units("player"), 175, "the whole surplus moves")
	assert_almost_eq(float(t.stock["grain"]), 125.0, 0.001, "the reserve is kept")
	assert_true(Game.bank_sell_surplus_grain_units("player") == 0, "nothing above the reserve is left")
	t.units = {}
	t.stock["grain"] = 200.0
	assert_eq(Game.bank_sell_surplus_grain_units("player"), 75, "without an army the 25% cap reserve applies")
	assert_almost_eq(float(t.stock["grain"]), 125.0, 0.001)


func test_top_bar_quick_sell_grain_button_works_without_the_bank_panel() -> void:
	Game.player_town().set_level("market", 1)
	Game.player_town().units = {}
	Game.player_town().stock["grain"] = 200.0
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.ui
	ui.top_bar.call("refresh")
	var quick: Button = ui.top_bar.find_child("SellSurplusGrain", true, false)
	assert_not_null(quick, "the top bar carries a one-click grain sale")
	assert_false(quick.disabled, "grain above the reserve enables it")
	quick.pressed.emit()
	assert_almost_eq(float(Game.player_town().stock["grain"]), 160.0, 0.001, "the L1 40-unit volume cap sold 40")
	assert_string_contains(str(Game.events), "Sold 40 surplus grain")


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
		assert_eq(buy_at.text, Currency.format_price(Game.bank_sell_price(r)), r + " buy-from-you price")
		assert_eq(sell_at.text, Currency.format_price(Game.bank_buy_price(r)), r + " sell-to-you price")
		assert_not_null(panel.find_child("Buy_%s_1" % r, true, false), "Buy 1 " + r)
		assert_not_null(panel.find_child("Sell_%s_all" % r, true, false), "Sell all " + r)
	assert_not_null(panel.find_child("SellSurplusGrain", true, false), "the prominent grain button lives on the panel")
	assert_not_null(panel.find_child("SellSurplus", true, false), "the all-resources surplus button stays")


func test_ai_bank_buy_is_shortfall_driven_and_obeys_gold_room_and_volume_caps() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("market", 1)
	baron.units = {}
	baron.stock = {"wood": 0.0, "stone": 100.0, "iron": 100.0, "grain": 100.0, "gold": 50}
	assert_true(Game.ai_bank_buy("baron", true), "rich in gold and short of wood")
	assert_gt(float(baron.stock["wood"]), 0.0)
	assert_lte(float(baron.stock["wood"]), Economy.cap(baron, "wood"))
	assert_gt(float(baron.exchange_volume_used(Game.clock)), 0.0)
	assert_lte(float(baron.exchange_volume_used(Game.clock)), 40.0, "the AI obeys the Exchange cap")
	assert_lt(Treasury.gold(baron), 50, "it paid the Bank price")
	baron.stock["gold"] = 1
	baron.stock["wood"] = 0.0
	assert_false(Game.ai_bank_buy("baron", true), "not rich enough")
	baron.stock["gold"] = 50
	baron.exchange_volume_events.clear()
	assert_true(baron.spend_exchange_volume(40.0, Game.clock))
	assert_false(Game.ai_bank_buy("baron", true), "the volume window is used up")
	baron.set_level("market", 0)
	assert_false(Game.ai_bank_buy("baron", true))

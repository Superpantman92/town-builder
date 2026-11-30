extends GutTest
## Gold-only treasury and Bank (docs/REDESIGN_ECONOMY_SLOTS.md sections 11,
## 13 and 15): no silver key, no cap, whole-gold payments, the poor 45% Bank
## rate, the top bar's one Gold label and a new game resetting the balance.

func before_each() -> void:
	Game.new_game(4242)
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func _balance(gold: int) -> Town:
	var t: Town = Game.player_town()
	t.stock["gold"] = gold
	return t


func test_new_game_has_only_gold_and_no_silver_key() -> void:
	var t: Town = Game.player_town()
	assert_false(t.stock.has("silver"), "no silver key in a new game")
	assert_eq(Treasury.gold(t), 30, "the opening treasury is 30 whole gold")
	assert_eq(t.gold(), 30)
	assert_eq(Currency.format(30), "30g")


func test_gold_is_uncapped_and_adds_whole_gold() -> void:
	var t: Town = _balance(0)
	Treasury.add(t, 95)
	assert_eq(Treasury.gold(t), 95)
	Treasury.add(t, 10)
	assert_eq(Treasury.gold(t), 105, "gold has no 100 cap and no conversion")
	Treasury.add(t, 1000)
	assert_eq(Treasury.gold(t), 1105)


func test_pay_is_whole_gold_and_a_short_payment_moves_nothing() -> void:
	var t: Town = _balance(1105)
	assert_true(Treasury.pay(t, 105))
	assert_eq(Treasury.gold(t), 1000)
	assert_false(Treasury.pay(t, 1001), "a short payment fails")
	assert_eq(Treasury.gold(t), 1000, "a failed payment changes nothing")


func test_blocked_cost_says_needs_gold() -> void:
	_balance(0)
	assert_eq(Game.send_cost_block_reason("player", {"footman": 5}, Army.Mode.RAID),
		"Needs 3g", "2g base + 0.2g/unit, whole total rounded up")
	Game.player_town().set_level("barracks", 1)
	assert_eq(Military.train_block_reason(Game.player_town(), "footman", 1), "No money")


func test_bank_needs_market_l1_and_has_no_plot() -> void:
	Game.player_town().set_level("market", 0)
	assert_false(Game.bank_unlocked("player"))
	assert_eq(Game.bank_block_reason("player", "wood", 1.0), "Build a Market")
	assert_false(Game.bank_sell("player", "wood", 1.0))
	assert_false(Defs.building_order.has("bank"), "the Bank is a town-centre service, not a plot building")


func test_bank_pays_45_percent_on_the_whole_gold_total() -> void:
	var t: Town = _balance(0)
	t.set_level("market", 1)
	t.stock["wood"] = 100.0
	t.stock["iron"] = 100.0
	assert_eq(Game.bank_sell_price("wood"), 0.45, "45% of the 1g mid, per unit")
	assert_eq(Game.bank_gain("player", "wood", 10.0), 4, "10 wood x 0.45 = 4.5 floored to 4g")
	assert_eq(Game.bank_gain("player", "iron", 10.0), 9, "10 iron x 2g x 0.45 = 9g")
	assert_true(Game.bank_sell("player", "wood", 10.0))
	assert_almost_eq(float(t.stock["wood"]), 90.0, 0.001)
	assert_eq(Treasury.gold(t), 4)
	assert_almost_eq(t.exchange_volume_used(Game.clock), 10.0, 0.001, "the sale uses the Exchange window")
	assert_true(t.spend_exchange_volume(30.0, Game.clock))
	assert_string_contains(Game.bank_block_reason("player", "wood", 1.0), "volume")
	assert_false(Game.bank_sell("player", "wood", 1.0))


func test_ai_uses_the_same_bank_and_balance_rules() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("market", 1)
	baron.stock["gold"] = 0
	baron.stock["wood"] = 100.0
	assert_true(Game.ai_bank_sell("baron", true), "the AI sells its surplus at the Bank")
	assert_gt(Treasury.gold(baron), 0, "the AI was paid in gold")
	assert_lt(float(baron.stock["wood"]), 100.0)
	assert_gt(baron.exchange_volume_used(Game.clock), 0.0, "the AI obeys the Exchange volume cap")
	baron.set_level("market", 0)
	baron.stock["wood"] = 100.0
	assert_false(Game.ai_bank_sell("baron", true))


func test_top_bar_shows_only_gold_and_net_rate() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.ui
	ui.top_bar.call("refresh")
	var gold := ui.top_bar.find_child("Gold", true, false) as Label
	assert_not_null(gold, "Gold label")
	assert_null(ui.top_bar.find_child("Silver", true, false), "no silver label")
	assert_string_contains(gold.text, "30")
	assert_eq(Game.gold_of("player"), 30)
	assert_false(Game.has_method("silver_of"), "Game.silver_of is gone")
	assert_not_null(ui.top_bar.find_child("NetRate", true, false), "net rate label")
	Game.player_town().set_level("town_hall", 2)
	ui.top_bar.call("refresh")
	assert_eq((ui.top_bar.find_child("NetRate", true, false) as Label).text, "+1g")


func test_new_game_resets_the_gold_balance() -> void:
	var t: Town = _balance(999)
	assert_eq(t.gold(), 999)
	Game.new_game(4243)
	t = Game.player_town()
	assert_eq(t.gold(), 30, "New Game resets the treasury")
	assert_false(t.stock.has("silver"))


func test_bank_panel_lists_prices_and_sell_amounts_that_yield_gold() -> void:
	Game.player_town().set_level("market", 1)
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.ui
	assert_eq(ActionCatalog.run(ActionCatalog.sel_site("player"), "bank"), "modal:bank")
	ui.call("open_modal", "bank")
	await wait_process_frames(1)
	assert_eq(ui.modal.call("current"), "bank")
	var panel: Node = ui.modal.find_child("Bank", true, false)
	assert_not_null(panel, "the Bank panel is a town-centre tab")
	for r: String in Bank.RESOURCES:
		assert_not_null(panel.find_child("Price_" + r, true, false), "price row " + r)
		for amount: String in ["5", "10", "25", "max", "all"]:
			assert_not_null(panel.find_child("Sell_%s_%s" % [r, amount], true, false), "sell %s %s" % [r, amount])
		assert_null(panel.find_child("Sell_%s_1" % r, true, false), "1 unit would pay 0g and is gone")


func test_data_prices_in_whole_gold_and_send_costs_round_up() -> void:
	assert_false(Defs.unit("footman")["cost"].has("silver"), "no silver unit price")
	assert_true(Defs.unit("footman")["cost"].has("gold"), "gold unit price")
	assert_eq(int(Defs.unit("footman")["cost"]["gold"]), 7)
	assert_eq(int(Defs.unit("trained_footman")["cost"]["gold"]), 25)
	assert_eq(Game.send_cost_gold({"footman": 5}, Army.Mode.RAID), 3, "2g + 0.2 x 5 = 3g")
	assert_eq(Game.send_cost_gold({"footman": 10}, Army.Mode.RAID), 4, "2g + 2g = 4g")
	assert_eq(Game.send_cost_gold({"trained_footman": 10}, Army.Mode.CAPTURE), 20,
		"15g + 0.5 x 10 = 20g")
	assert_true(Defs.econ("army_send_cost")["capture"]["base"].has("gold"), "capture base is stated in gold")

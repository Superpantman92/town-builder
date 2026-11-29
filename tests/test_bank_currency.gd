extends GutTest
## Bank and two-coin treasury (docs/REDESIGN_ECONOMY_SLOTS.md section 11/13):
## the 100s cap and 10s -> 1g conversion, silver-first payment, blocked costs,
## the Bank's standing BUY price / Exchange volume, the AI using it, the top
## bar's two labels and a new game resetting the balances.

func before_each() -> void:
	Game.new_game(4242)
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func _balances(gold: int, silver: int) -> Town:
	var t: Town = Game.player_town()
	t.stock["gold"] = gold
	t.stock["silver"] = silver
	return t


func test_silver_is_capped_at_100_and_converts_10s_to_1g() -> void:
	var t: Town = _balances(0, 0)
	Treasury.add(t, 95)
	assert_eq(t.gold(), 0)
	assert_eq(t.silver(), 95)
	Treasury.add(t, 10)
	assert_eq([t.gold(), t.silver()], [1, 95], "105 -> 1g 95s")
	Treasury.add(t, 5)
	assert_eq([t.gold(), t.silver()], [1, 100], "exactly 100s is allowed, no conversion")
	Treasury.add(t, 1)
	assert_eq([t.gold(), t.silver()], [2, 91], "101 -> 2g 91s")
	assert_eq(t.total_silver_value(), 111)


func test_large_single_deposits_apply_the_same_while_rule() -> void:
	var t: Town = _balances(0, 0)
	Treasury.add(t, 1000)
	assert_eq([t.gold(), t.silver()], [90, 100], "1000s -> 90g + the full 100s stack")
	assert_eq(t.total_silver_value(), 1000)
	Treasury.add(t, 250)
	assert_eq([t.gold(), t.silver()], [115, 100], "1250s -> 115g + 100s")
	assert_eq(t.total_silver_value(), 1250)
	Treasury.add(t, 1)
	assert_eq([t.gold(), t.silver()], [116, 91], "every overflow converts in 10s steps")
	assert_eq(t.total_silver_value(), 1251)


func test_pay_spends_silver_first_then_breaks_gold() -> void:
	var t: Town = _balances(3, 45)
	assert_true(Treasury.pay(t, 60), "3g 45s = 75s covers 60s")
	assert_eq([t.gold(), t.silver()], [1, 5], "45s first, then 2 gold broken")
	t = _balances(1, 3)
	assert_true(Treasury.pay(t, 5))
	assert_eq([t.gold(), t.silver()], [0, 8], "1g 3s -> break 1g, keep the 8s change")
	t = _balances(0, 3)
	assert_false(Treasury.pay(t, 5), "not enough and no gold to break")
	assert_eq([t.gold(), t.silver()], [0, 3], "a failed payment changes nothing")
	t = _balances(1, 100)
	assert_true(Treasury.pay(t, 105))
	assert_eq([t.gold(), t.silver()], [0, 5], "110s - 105s leaves 5s")


func test_blocked_cost_says_needs_gold_and_silver() -> void:
	_balances(0, 0)
	assert_eq(Game.send_cost_block_reason("player", {"footman": 5}, Army.Mode.RAID),
		"Needs 3g", "20s base + 2s x 5 units, formatted Xg Ys")
	Game.player_town().set_level("barracks", 1)
	assert_eq(Military.train_block_reason(Game.player_town(), "footman", 1), "No money")


func test_bank_needs_market_l1_and_has_no_plot() -> void:
	Game.player_town().set_level("market", 0)
	assert_false(Game.bank_unlocked("player"))
	assert_eq(Game.bank_block_reason("player", "wood", 1.0), "Build a Market")
	assert_false(Game.bank_sell("player", "wood", 1.0))
	assert_false(Defs.building_order.has("bank"), "the Bank is a town-centre service, not a plot building")


func test_bank_pays_the_exchange_sell_price_and_counts_volume() -> void:
	var t: Town = _balances(0, 0)
	t.set_level("market", 1)
	t.stock["wood"] = 100.0
	assert_eq(Game.bank_price("player", "wood"), 9, "L1 5% spread: floor(10 x 0.975)")
	assert_eq(Game.bank_price("player", "wood"), Game.exchange.sell_gain("wood", 1.0, 1),
		"the Bank IS the Exchange sell side")
	assert_true(Game.bank_sell("player", "wood", 10.0))
	assert_almost_eq(float(t.stock["wood"]), 90.0, 0.001)
	assert_eq(Treasury.total_silver(t), 90, "10 wood x 9s")
	assert_almost_eq(t.exchange_volume_used(Game.clock), 10.0, 0.001, "the sale uses the Exchange window")
	# Fill the L1 40 unit window and the next sale is blocked by the same cap.
	assert_true(t.spend_exchange_volume(30.0, Game.clock))
	assert_string_contains(Game.bank_block_reason("player", "wood", 1.0), "volume")
	assert_false(Game.bank_sell("player", "wood", 1.0))


func test_ai_uses_the_same_bank_and_balance_rules() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("market", 1)
	baron.stock["gold"] = 0
	baron.stock["silver"] = 0
	baron.stock["wood"] = 100.0
	assert_true(Game.ai_bank_sell("baron", true), "the AI sells its surplus at the Bank")
	assert_gt(Treasury.total_silver(baron), 0, "the AI was paid in silver/gold")
	assert_lt(float(baron.stock["wood"]), 100.0)
	assert_gt(baron.exchange_volume_used(Game.clock), 0.0, "the AI obeys the Exchange volume cap")
	# No Market: the AI cannot use the Bank either.
	baron.set_level("market", 0)
	baron.stock["wood"] = 100.0
	assert_false(Game.ai_bank_sell("baron", true))


func test_top_bar_shows_gold_silver_and_net_rate() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.ui
	ui.top_bar.call("refresh")
	var gold := ui.top_bar.find_child("Gold", true, false) as Label
	var silver := ui.top_bar.find_child("Silver", true, false) as Label
	assert_not_null(gold, "Gold label")
	assert_not_null(silver, "Silver label")
	assert_string_contains(gold.text, "20")
	assert_string_contains(silver.text, "100")
	assert_eq(Game.gold_of("player"), 20)
	assert_eq(Game.silver_of("player"), 100)
	assert_eq(Game.total_silver_value_of("player"), 300)
	assert_not_null(ui.top_bar.find_child("NetRate", true, false), "net rate label")
	# TH2 taxes make the rate visible as +1g/min.
	Game.player_town().set_level("town_hall", 2)
	ui.top_bar.call("refresh")
	assert_eq((ui.top_bar.find_child("NetRate", true, false) as Label).text, "+1g")


func test_new_game_resets_balances_and_migration_accepts_old_saves() -> void:
	var t: Town = _balances(999, 77)
	assert_eq([t.gold(), t.silver()], [999, 77])
	Game.new_game(4243)
	t = Game.player_town()
	assert_eq([t.gold(), t.silver(), t.total_silver_value()], [20, 100, 300], "New Game resets both coins")
	# Old saves stored one integer-silver `gold` key.
	var legacy: Dictionary = {"gold": 305}
	Treasury.migrate_stock(legacy)
	assert_eq([int(legacy["gold"]), int(legacy["silver"])], [30, 5])
	assert_eq(int(legacy["gold"]) * 10 + int(legacy["silver"]), 305, "purchasing power is preserved")


func test_bank_panel_lists_prices_and_sell_one_five_ten_max() -> void:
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
		for amount: String in ["1", "5", "10", "max"]:
			assert_not_null(panel.find_child("Sell_%s_%s" % [r, amount], true, false), "sell %s %s" % [r, amount])


func test_data_prices_early_in_silver_and_late_in_gold() -> void:
	assert_true(Defs.unit("footman")["cost"].has("silver"), "early unit in silver")
	assert_true(Defs.unit("trained_footman")["cost"].has("gold"), "trained unit in whole gold")
	assert_eq(int(Defs.unit("trained_footman")["cost"]["gold"]), 20, "200s of old purchasing power")
	assert_eq(Game.send_cost_silver({"footman": 5}, Army.Mode.RAID), 30, "RAID stays early silver")
	assert_eq(Game.send_cost_silver({"trained_footman": 10}, Army.Mode.CAPTURE), 200,
		"CAPTURE is 15g base + 5s per unit, the same 200s")
	assert_true(Defs.econ("army_send_cost")["capture"]["base"].has("gold"), "capture base is stated in gold")

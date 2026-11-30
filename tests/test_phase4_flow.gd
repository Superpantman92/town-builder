extends GutTest
## Phase 4 milestones 3 and 4: win / lose, menu, trade and alliances.


func before_each() -> void:
	Game.new_game(8)
	Game.paused = true


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func test_win_when_holding_three_towns() -> void:
	watch_signals(Game)
	Game.town("baron").owner = "player"
	Game.check_match_end()
	assert_false(Game.match_over)
	Game.town("warlord").owner = "player"
	Game.check_match_end()
	assert_true(Game.match_over)
	assert_signal_emitted_with_parameters(Game, "match_ended", [true])


func test_lose_when_no_town_left() -> void:
	watch_signals(Game)
	Game.player_town().owner = "warlord"
	Game.check_match_end()
	assert_signal_emitted_with_parameters(Game, "match_ended", [false])


func test_capture_of_last_town_ends_match() -> void:
	watch_signals(Game)
	Game.player_town().units = {}
	Game.town("warlord").units = {"trained_footman": 40}
	Game.town("warlord").stock["gold"] = 2000
	var a: Army = Game.send_army("warlord", "player", {"trained_footman": 40}, Army.Mode.CAPTURE)
	for i: int in 2400:
		Game.step(0.5)
		if Game.match_over:
			break
	assert_eq(Game.player_town().owner, "warlord")
	assert_signal_emitted_with_parameters(Game, "match_ended", [false])
	assert_gt(int(Game.stats["battles_lost"]), 0)
	assert_not_null(a)


func test_menu_scene_has_buttons() -> void:
	var menu: Node3D = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	add_child_autofree(menu)
	await wait_process_frames(1)
	for n: String in ["NewGame", "HowToPlayButton", "SettingsButton", "CreditsButton", "StressTest", "Difficulty", "AiCount", "Seed"]:
		assert_not_null(menu.find_child(n, true, false), n)
	assert_eq(menu.difficulty(), "normal")


func test_main_scene_has_phase4_ui() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(1)
	for n: String in ["WarningBanner", "Tutorial", "DiplomacyPanel", "EndScreen", "TradeStrip", "PlaceTradePanel", "DiplomacyButton"]:
		assert_not_null(main.find_child(n, true, false), n)
	Game.town("warlord").units = {"footman": 4}
	Game.send_army("warlord", "player", {"footman": 4}, Army.Mode.RAID)
	var banner: PanelContainer = main.find_child("WarningBanner", true, false)
	banner.refresh()
	assert_true(banner.visible)
	assert_true(banner.meet())
	Game.paused = true


func test_swap_ratios() -> void:
	var t: Town = Game.player_town()
	assert_false(Trade.swap(t, "wood", "iron", 90.0), "needs a Market")
	t.set_level("market", 1)
	var iron: float = float(t.stock["iron"])
	assert_true(Trade.swap(t, "wood", "iron", 30.0))
	assert_almost_eq(float(t.stock["iron"]), iron + 10.0, 0.01, "Quick Swap 3:1")
	t.set_level("market", 3)
	assert_almost_eq(Trade.swap_ratio(t), 2.0, 0.001, "2:1 at Market L3")
	assert_eq(Trade.capacity(t), 300.0)


func test_exchange_pricing_and_clamp() -> void:
	var ex := Exchange.new(Game.market)
	assert_almost_eq(ex.mid_price("wood"), 1.0, 0.001, "market base in gold")
	assert_almost_eq(ex.mid_price("iron"), 2.0, 0.001)
	assert_gt(ex.buy_price("wood"), ex.sell_price("wood"))
	assert_eq(ex.buy_cost("wood", 1.0), 2, "the Bank sells at 130% of the 1g mid, rounded up")
	assert_eq(ex.sell_gain("wood", 10.0), 9, "5% spread rounds the 10g total down")
	var t: Town = Game.player_town()
	t.set_level("market", 1)
	var gold: int = Treasury.gold(t)
	assert_true(ex.sell(t, "wood", 20.0))
	assert_eq(Treasury.gold(t), gold + 19, "20 wood x 0.975g floors to 19g")
	var mid: float = ex.mid_price("wood")
	assert_true(ex.buy(t, "wood", 1))
	assert_gt(ex.mid_price("wood"), mid, "a buy nudges the shared market up")
	ex.market.prices["wood"] = 1.5
	ex.drift(600.0)
	assert_lt(ex.mid_price("wood"), 1.5, "mean reversion pulls a shifted price back toward base")


func test_relation_changes_and_alliance_threshold() -> void:
	var d: Diplomacy = Game.diplomacy
	Game.player_town().set_level("embassy", 1)
	Game.player_town().stock["gold"] = 500
	assert_false(Game.propose_alliance("player", "merchant"), "relation 0 < 30")
	assert_eq(int(Game.player_town().stock["gold"]), 500, "proposing is free since Phase E2")
	assert_true(Game.gift("player", "merchant", "wood", 25.0))
	assert_eq(d.relation("player", "merchant"), 5)
	d.on_fair_trade("player", "merchant")
	assert_eq(d.relation("player", "merchant"), 10)
	d.change("player", "merchant", 20)
	assert_true(Game.propose_alliance("player", "merchant"))
	assert_true(d.allied("player", "merchant"))
	assert_eq(Game.alliance_block_reason("player", "baron"), "Needs an Embassy slot")
	# Raiding an ally breaks the alliance and costs 60 with everyone, not 110
	# with the victim (GDD 7b / 15).
	d.change("player", "baron", 10)
	Game.player_town().units = {"footman": 6}
	d.break_alliance("player", "merchant")
	d.make_alliance("player", "merchant")
	var victim_before: int = d.relation("player", "merchant")
	var third_before: int = d.relation("player", "baron")
	d.on_raid("player", "merchant", Game.all_owners())
	assert_false(d.allied("player", "merchant"))
	assert_eq(d.relation("player", "baron"), third_before - 60, "a third party still loses 60")
	assert_eq(d.relation("player", "merchant"), victim_before - 60, "the ally victim loses 60, not 110")
	# A normal, non-ally raid costs 50 with the victim only.
	var non_ally_before: int = d.relation("player", "merchant")
	var other_before: int = d.relation("player", "baron")
	d.on_raid("player", "merchant", Game.all_owners())
	assert_eq(d.relation("player", "merchant"), non_ally_before - 50, "non-ally raid is -50")
	assert_eq(d.relation("player", "baron"), other_before, "non-ally raid leaves third parties alone")


func test_ai_accepts_trade_by_deficit_and_relation() -> void:
	var m: Town = Game.town("merchant")
	m.stock["iron"] = 60.0
	m.stock["wood"] = 5.0
	assert_true(Trade.ai_accepts(m, "wood", 20.0, "iron", 10.0, 0))
	assert_false(Trade.ai_accepts(m, "wood", 20.0, "iron", 10.0, -10), "hostile")
	assert_false(Trade.ai_accepts(m, "wood", 5.0, "iron", 10.0, 0), "unfair")
	Game.player_town().set_level("market", 1)
	assert_true(Game.propose_trade("player", "merchant", "wood", 20.0, "iron", 10.0))
	assert_eq(Game.diplomacy.relation("player", "merchant"), 5)


func test_deficit_is_empty_when_every_store_is_full() -> void:
	var t: Town = Game.town("merchant")
	t.units = {}
	for r: String in Economy.PRODUCED:
		t.stock[r] = Economy.cap(t, r)
	assert_eq(Trade.deficit(t), "", "nothing is short")
	t.stock["iron"] = Economy.cap(t, "iron") - 10.0
	assert_eq(Trade.deficit(t), "iron", "the lowest store is the deficit")


func test_zero_and_negative_trades_are_refused_without_relation() -> void:
	var m: Town = Game.town("merchant")
	m.stock["iron"] = 60.0
	m.stock["wood"] = 60.0
	var relation: int = Game.diplomacy.relation("player", "merchant")
	Game.player_town().set_level("market", 1)
	assert_eq(Game.trade_block_reason("player", 0.0), "Choose an amount")
	assert_false(Game.propose_trade("player", "merchant", "wood", 0.0, "iron", 0.0))
	assert_false(Game.propose_trade("player", "merchant", "wood", -10.0, "iron", 0.0))
	assert_false(Game.propose_trade("player", "merchant", "wood", 10.0, "iron", -10.0))
	assert_false(Trade.execute(Game.player_town(), "wood", 0.0, m, "iron", 0.0))
	assert_eq(Game.diplomacy.relation("player", "merchant"), relation, "no free relation points")

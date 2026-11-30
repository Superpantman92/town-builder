extends GutTest
## Phase E3b (docs/REDESIGN_ECONOMY_SLOTS.md section 8): Spy Network (L4),
## Royal Cartographers (L5), each AI on its own intel, and the player's
## managed town after the capital falls.


func before_each() -> void:
	Game.new_game(21, "normal", 3)
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	Game.paused = false


func _rich(t: Town) -> void:
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = 2000.0


## Finishes `line` at `t` through the real research path.
func _research(t: Town, line: String) -> void:
	_rich(t)
	assert_true(Game.request_research(t.id, line), "%s queued" % line)
	Military.advance_research(t, 10000.0)


func _cartographers(t: Town) -> void:
	t.set_level("watchtower", 3)
	_research(t, "spy_network")
	_research(t, "royal_cartographers")


func test_spy_network_needs_watchtower_3_and_costs_resources() -> void:
	var t: Town = Game.player_town()
	_rich(t)
	assert_eq(Intel.research_block_reason(t, "spy_network"), "Needs Watchtower 3")
	t.set_level("watchtower", 2)
	assert_eq(Intel.research_block_reason(t, "spy_network"), "Needs Watchtower 3")
	t.set_level("watchtower", 3)
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = 0.0
	assert_eq(Intel.research_block_reason(t, "spy_network"), "Not enough resources")
	_rich(t)
	var cost: Dictionary = Intel.config()["research"]["spy_network"]["cost"]
	var total: float = 0.0
	for r: String in cost:
		total += float(cost[r])
	assert_almost_eq(total, 150.0, 0.01, "about 150 resources (section 8)")
	assert_false(cost.has("gold"), "no gold in research")
	var before: Dictionary = t.stock.duplicate()
	assert_true(Game.request_research(t.id, "spy_network"))
	for r: String in cost:
		assert_almost_eq(float(t.stock[r]), float(before[r]) - float(cost[r]), 0.01)
	assert_eq(Game.intel_level("player"), 3, "not before it finishes")
	Military.advance_research(t, 10000.0)
	assert_eq(Game.intel_level("player"), 4)
	assert_eq(t.level("watchtower"), 3, "L4 is research, not a Watchtower level")
	assert_eq(Intel.research_block_reason(t, "spy_network"), "Researched")


func test_royal_cartographers_needs_spy_network() -> void:
	var t: Town = Game.player_town()
	t.set_level("watchtower", 3)
	_rich(t)
	assert_eq(Intel.research_block_reason(t, "royal_cartographers"), "Needs Spy Network")
	var cost: Dictionary = Intel.research_cost("royal_cartographers")
	assert_almost_eq(float(cost.get("wood", 0)) + float(cost.get("stone", 0)) + float(cost.get("iron", 0)), 250.0, 0.01)
	_research(t, "spy_network")
	_research(t, "royal_cartographers")
	assert_eq(Game.intel_level("player"), 5)
	# The research needs its Watchtower: a Watchtower knocked down to L2 drops it.
	t.set_level("watchtower", 2)
	assert_eq(Game.intel_level("player"), 2)


func test_allies_share_spy_network() -> void:
	var a: Army = Game.send_army("warlord", "merchant", {"footman": 3}, Army.Mode.RAID)
	Game.diplomacy.make_alliance("player", "merchant")
	var m: Town = Game.town("merchant")
	m.set_level("watchtower", 3)
	assert_false(Game.intel_report(a.id, "player").has("units"))
	_research(m, "spy_network")
	assert_eq(Game.intel_level("player"), 4)
	assert_eq(Game.intel_report(a.id, "player")["units"], {"footman": 3})
	assert_true(Intel.describe(Game.intel_report(a.id, "player")).contains("3 Footman"))


func test_inspect_enemy_town_at_l4() -> void:
	var baron: Town = Game.town("baron")
	baron.stock["wood"] = 137.0
	baron.units = {"footman": 5, "bowman": 2}
	var sel: Dictionary = ActionCatalog.sel_site("baron")
	assert_eq(sel["kind"], "enemy_town")
	assert_true(Game.inspect_town("baron").is_empty(), "no inspect below L4")
	Game.player_town().set_level("watchtower", 3)
	assert_eq(ActionCatalog.run(sel, "intel"), "advisor", "L3 still opens the report")
	_research(Game.player_town(), "spy_network")
	var d: Dictionary = Game.inspect_town("baron")
	assert_eq(int(d["town_hall"]), baron.level("town_hall"))
	assert_eq(d["garrison"], {"footman": 5, "bowman": 2}, "exact unit counts")
	assert_eq(int(d["stock_estimate"]["wood"]), 125, "stock is rounded to an estimate")
	var names: Array = []
	for b: Dictionary in d["buildings"]:
		names.append(b["id"])
	for i: int in baron.plots.size():
		if String(baron.plots[i]["building"]) != "":
			assert_has(names, String(baron.plots[i]["building"]))
	assert_eq(ActionCatalog.run(sel, "intel"), "modal:info")
	var text: String = InfoText.describe(sel)
	assert_true(text.contains("Town Hall L"), text)
	assert_true(text.contains("Stock (estimate)"), text)
	assert_true(text.contains("5 Footman"), text)
	assert_true(Game.inspect_town("player").is_empty(), "no inspect of your own town")


func test_l4_report_lists_rival_towns_and_exact_units() -> void:
	_research_l4_player()
	Game.step(600.0)
	var report: Dictionary = Game.advisor_reports.back()
	assert_eq(int(report["level"]), 4)
	assert_eq((report["towns"] as Array).size(), 3, "every rival town")
	assert_eq(report["sample_at"], 300.0, "L4 still uses the 5-minute-old snapshot")
	for row: Dictionary in report["military"]["rows"]:
		assert_true(row.has("units"))
	var t3: Dictionary = AdvisorReport.reveal(Game._take_advisor_snapshot(), Game._take_advisor_snapshot(), "player", 3, 0.0)
	assert_false(t3.has("towns"))


func _research_l4_player() -> void:
	Game.player_town().set_level("watchtower", 3)
	_research(Game.player_town(), "spy_network")


func test_l5_reports_every_five_minutes_live_with_intent() -> void:
	_cartographers(Game.player_town())
	Game.step(600.0)
	assert_eq(Game.advisor_reports.size(), 1)
	var first: Dictionary = Game.advisor_reports[0]
	assert_eq(first["at"], 600.0, "first report can stay at 10:00")
	assert_eq(first["sample_at"], 600.0, "live data, no delay")
	assert_true(bool(first["live"]))
	assert_true(first.has("intents"))
	# The Warlord is marching on Greywatch: the next report names it.
	Game.step(280.0)
	assert_eq(Game.advisor_reports.size(), 1)
	Game.town("warlord").units = {"footman": 12}
	assert_not_null(Game.send_army("warlord", "baron", {"footman": 12}, Army.Mode.RAID))
	Game.step(20.0)
	assert_eq(Game.advisor_reports.size(), 2)
	var second: Dictionary = Game.advisor_reports[1]
	assert_eq(second["at"], 900.0, "every 5 minutes")
	assert_eq(second["sample_at"], 900.0)
	var found: bool = false
	for line: String in second["intents"]:
		if line.contains("The Warlord") and line.contains("raid") and line.contains("Greywatch"):
			found = true
	assert_true(found, str(second["intents"]))


func test_l5_mid_cycle_switches_to_live_cadence() -> void:
	var t: Town = Game.player_town()
	t.set_level("watchtower", 3)
	_research(t, "spy_network")
	_rich(t)
	Game.step(620.0)
	assert_eq(Game.advisor_reports.size(), 1)
	assert_true(Game.request_research(t.id, "royal_cartographers"))
	Game.step(Intel.research_time("royal_cartographers") + 1.0)
	var done_at: float = Game.clock
	Game.step(301.0)
	assert_eq(Game.advisor_reports.size(), 2)
	assert_lte(float(Game.advisor_reports[1]["at"]), done_at + 300.0 + 0.01)
	assert_true(bool(Game.advisor_reports[1]["live"]))


func test_massing_intent_line() -> void:
	var ai: AiController = Game.ai["baron"]
	var b: Town = Game.town("baron")
	b.units = {}
	_rich(b)
	b.set_level("military", 1)
	assert_true(Game.request_training("baron", "footman", 2, "garrison"))
	assert_true(ai.intent_text().contains("massing"), ai.intent_text())


func test_visible_road_nodes_safe_at_l4_and_l5() -> void:
	var l3: Dictionary = Game._visible_road_nodes("player", 3)
	for level: int in [4, 5, 9]:
		var nodes: Dictionary = Game._visible_road_nodes("player", level)
		for n: String in l3:
			assert_true(nodes.has(n))
	var a: Army = Game.send_army("warlord", "baron", {"footman": 3}, Army.Mode.RAID)
	_research_l4_player()
	assert_eq(Game.intel_level("player"), 4)
	assert_true(Game.army_visible(a, "player"), "L4 keeps map-wide sight")
	assert_eq(Game.visible_armies("player").size(), Game.armies.size())
	_research(Game.player_town(), "royal_cartographers")
	assert_true(Game.army_visible(a, "player"), "L5 keeps map-wide sight")


func test_ai_below_l4_does_not_see_true_garrisons() -> void:
	var ai: AiController = Game.ai["warlord"]
	var baron: Town = Game.town("baron")
	for level: int in [0, 1, 2]:
		Game.town("warlord").set_level("watchtower", level)
		baron.units = {"footman": 1}
		var low: float = ai.known_defence(baron)
		baron.units = {"footman": 200}
		assert_almost_eq(ai.known_defence(baron), low, 0.01, "L%d: no peeking at the garrison" % level)
		baron.units = {}
		assert_false(ai.known_empty(baron), "L%d: cannot know the town is empty" % level)
	baron.units = {"footman": 1}
	var force: Dictionary = {"footman": 6}
	var ranked: Array[Dictionary] = ai.rank_targets(Game.town("warlord"), force)
	baron.units = {"footman": 200}
	assert_eq(ai.rank_targets(Game.town("warlord"), force), ranked, "target order ignores hidden garrisons")


func test_ai_at_l4_uses_exact_counts() -> void:
	var ai: AiController = Game.ai["warlord"]
	var w: Town = Game.town("warlord")
	w.set_level("watchtower", 3)
	_research(w, "spy_network")
	var baron: Town = Game.town("baron")
	baron.units = {"footman": 7}
	assert_almost_eq(ai.known_defence(baron), AiController.defence(baron), 0.01)
	baron.units = {}
	assert_true(ai.known_empty(baron))


func test_ai_defend_uses_exact_units_at_l4_else_estimates() -> void:
	var ai: AiController = Game.ai["warlord"]
	var w: Town = Game.town("warlord")
	w.units = {"footman": 6}
	Game.player_town().units = {"footman": 4, "bowman": 2}
	var a: Army = Game.send_army("player", "warlord", {"footman": 4, "bowman": 2}, Army.Mode.RAID)
	var r: Dictionary = Game.intel_report(a.id, "warlord")
	assert_false(r.has("units"))
	assert_almost_eq(ai.attacker_estimate(a, r, w), 6.0 * AiController.power({"footman": 1}), 0.01,
		"sighted column x a footman")
	w.set_level("watchtower", 3)
	_research(w, "spy_network")
	r = Game.intel_report(a.id, "warlord")
	assert_almost_eq(ai.attacker_estimate(a, r, w), AiController.power({"footman": 4, "bowman": 2}), 0.01)


func test_capital_loss_switches_managed_town() -> void:
	var baron: Town = Game.town("baron")
	baron.owner = "player"
	baron.stock["wood"] = 333.0
	var capital: Town = Game.town("player")
	capital.stock["wood"] = 111.0
	assert_eq(Game.player_town_id(), "player", "defaults to the capital")
	assert_false(Game.select_player_town("warlord"), "cannot manage a rival town")
	assert_true(Game.select_player_town("baron"))
	assert_eq(Game.player_town().id, "baron")
	assert_true(Game.select_player_town("player"))
	watch_signals(Game)
	War.apply_capture(capital, "warlord", Color.RED, {"footman": 3})
	assert_eq(Game.player_town_id(), "baron", "switches to a town still held")
	assert_signal_emitted(Game, "player_town_changed")
	var build: BuildTab = BuildTab.new()
	add_child_autofree(build)
	assert_eq(build.town_id, "baron")
	var mil: MilitaryTab = MilitaryTab.new()
	add_child_autofree(mil)
	assert_eq(mil.town_id, "baron")
	var bar: Control = preload("res://scripts/ui/top_bar.gd").new()
	add_child_autofree(bar)
	bar.call("refresh")
	var chip: Label = bar.get("chips")["wood"]
	assert_true(chip.text.begins_with("333"), chip.text)
	assert_eq(ActionCatalog.sel_none()["site"], "baron")
	# Spending goes to the held town, never the lost capital.
	var lost_wood: float = float(capital.stock["wood"])
	var plot: int = Game.player_town().free_plot(false)
	assert_true(Game.request_build(build.town_id, plot, "woodcutter"))
	assert_almost_eq(float(capital.stock["wood"]), lost_wood, 0.01)
	assert_lt(float(baron.stock["wood"]), 333.0)
	assert_false(Game.match_over)


func test_town_list_and_advisor_panel_show_e3b_data() -> void:
	Game.town("baron").owner = "player"
	assert_eq(preload("res://scripts/ui/match_ui.gd").held_towns(), ["player", "baron"] as Array[String])
	_cartographers(Game.player_town())
	Game.town("baron").owner = "baron"
	Game.step(600.0)
	var panel: ScreenPanel = preload("res://scripts/ui/advisor_panel.gd").new()
	add_child_autofree(panel)
	panel.call("show_report", Game.advisor_reports.back())
	var intel: VBoxContainer = panel.get("_intel")
	assert_true(intel.visible)
	var texts: PackedStringArray = []
	for c: Node in intel.get_children():
		texts.append((c as Label).text)
	var all: String = "\n".join(texts)
	assert_true(all.contains("Spy Network"), all)
	assert_true(all.contains("Stock (estimate)"), all)
	assert_true(all.contains("Intent"), all)


func test_research_tab_opens_from_a_watchtower_l3() -> void:
	var t: Town = Game.player_town()
	var sel: Dictionary = ActionCatalog.sel_site("player")
	assert_ne(ActionCatalog.disabled_reason(sel, "research"), "")
	t.set_level("watchtower", 3)
	assert_eq(ActionCatalog.disabled_reason(sel, "research"), "")
	var tab: MilitaryTab = MilitaryTab.new()
	tab.section = "research"
	add_child_autofree(tab)
	tab.refresh()
	_rich(t)
	tab.refresh()
	var row: Dictionary = tab.get("_research_rows")["spy_network"]
	assert_false((row["button"] as Button).disabled)
	(row["button"] as Button).pressed.emit()
	assert_eq(t.research_queue.size(), 1)
	assert_eq(String(t.research_queue[0]["line"]), "spy_network")

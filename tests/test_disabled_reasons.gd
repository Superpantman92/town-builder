extends GutTest
## Issue #170 UX audit: every command-panel action either runs or says why
## not. For each selection in several match states, an action whose
## ActionCatalog.disabled_reason is "" must not come back "blocked" from
## ActionCatalog.run, and a blocked one must give a non-empty reason. The
## match is restored (SaveGame snapshot) between actions so each runs on
## the same state. Resource shortfalls name the numbers.


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	Game.new_game(17)
	Game.paused = true
	Game.ai_enabled = false


func after_each() -> void:
	MapGen.set_forts_enabled(false)
	Game.paused = false


func _selections() -> Array[Dictionary]:
	var out: Array[Dictionary] = [ActionCatalog.sel_none(), ActionCatalog.sel_site("player"),
		ActionCatalog.sel_site("baron"), ActionCatalog.sel_site("fort_west"), ActionCatalog.sel_site("exchange")]
	var t: Town = Game.player_town()
	for i: int in t.plots.size():
		out.append(ActionCatalog.sel_building("player", Town.plot_target(i)))
	out.append(ActionCatalog.sel_building("player", "wall"))
	for a: Army in Game.armies:
		out.append(ActionCatalog.sel_army(a.id))
	return out


func _audit(label: String) -> int:
	var snap: Dictionary = SaveGame.snapshot(Game)
	var checked: int = 0
	for sel: Dictionary in _selections():
		for id: String in ActionCatalog.actions_for(sel):
			assert_eq(SaveGame.restore(Game, snap), "")
			var reason: String = ActionCatalog.disabled_reason(sel, id)
			var result: String = ActionCatalog.run(sel, id)
			if reason == "":
				assert_ne(result, "blocked", "%s: %s on %s is enabled but does nothing" % [label, id, sel["kind"]])
			else:
				assert_eq(result, "blocked", "%s: %s on %s" % [label, id, sel["kind"]])
				assert_gt(reason.strip_edges().length(), 2, "%s: %s on %s has a reason" % [label, id, sel["kind"]])
			checked += 1
	assert_eq(SaveGame.restore(Game, snap), "")
	return checked


func test_fresh_match_every_action_runs_or_explains() -> void:
	assert_gt(_audit("fresh"), 20)


func test_broke_town_reasons_carry_numbers() -> void:
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		for r: String in t.stock:
			t.stock[r] = 0 if r == "gold" else 0.0
	_audit("broke")
	var t: Town = Game.player_town()
	var sel: Dictionary = ActionCatalog.sel_site("player")
	var why: String = ActionCatalog.disabled_reason(sel, "upgrade")
	assert_string_contains(why, "Short", "upgrade names the shortfall")
	assert_true(why.to_lower().contains("wood") or why.to_lower().contains("stone") or why.contains("g"), why)
	var digits := RegEx.create_from_string("\\d")
	assert_not_null(digits.search(why), "with numbers: %s" % why)
	var pop: String = ActionCatalog.disabled_reason(sel, "build_population")
	if pop != "":
		assert_not_null(digits.search(pop), "population reason has numbers: %s" % pop)
	assert_eq(t.owner, "player")


func test_army_states_every_action_runs_or_explains() -> void:
	Game.player_town().research["military_intelligence"] = 1
	var p: Town = Game.player_town()
	p.stock["gold"] = 5000
	Town.add_units(p.units, {"footman": 12, "bowman": 6})
	var home: Army = Game.create_army("player", {"footman": 6})
	var marching: Army = Game.create_army("player", {"footman": 6, "bowman": 6})
	assert_not_null(home)
	assert_not_null(marching)
	assert_true(Game.issue_order(marching.id, Army.Order.HALT, Game.roads.shortest_path("player", "baron")[2]))
	Game.step(2.0)
	var home_id: int = home.id
	_audit("armies")
	# The audit restores the match: fetch the restored army object.
	home = Game.army(home_id)
	# Inside a siege: most orders are locked with a reason, Retreat stays.
	Game.site("baron").set_level("wall", 1)
	Game.site("baron").units = {"footman": 6}
	assert_true(Game.issue_order(home.id, Army.Order.ATTACK, "baron"))
	home.travelled = home.path_length - 0.01
	var t: float = 0.0
	while home.engagement_id < 0 and t < 20.0:
		Game.step(0.1)
		t += 0.1
	assert_gt(home.engagement_id, -1, "in battle")
	_audit("in battle")
	assert_eq(ActionCatalog.disabled_reason(ActionCatalog.sel_army(home.id), "retreat"), "")
	assert_ne(ActionCatalog.disabled_reason(ActionCatalog.sel_army(home.id), "halt"), "")


func test_trade_board_reasons_carry_counts() -> void:
	var t: Town = Game.player_town()
	t.set_level("market", 1)
	for i: int in TradeBoard.board_cap():
		Game.trade_offers.append({"id": 9000 + i, "owner": "baron", "town_id": "baron"})
	var why: String = ActionCatalog.disabled_reason(ActionCatalog.sel_none(), "place_trade")
	assert_string_contains(why, "%d/%d" % [TradeBoard.board_cap(), TradeBoard.board_cap()])
	Game.trade_offers.clear()

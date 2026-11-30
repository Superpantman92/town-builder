extends GutTest
## Phase C (PHASE_C_ADDENDUM C2, C4, C5.7): selection -> button set mapping,
## disabled reasons and what each action does.


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	Game.new_game(3)
	Game.ai_enabled = false



func after_each() -> void:
	MapGen.set_forts_enabled(false)

func _ids(sel: Dictionary) -> Array[String]:
	return ActionCatalog.actions_for(sel)


## Puts `b` (level 1) in the player town and returns its plot selection.
func _sel_of(b: String) -> Dictionary:
	var t: Town = Game.player_town()
	if t.count_of(b) == 0:
		t.set_level(b, 1)
	return ActionCatalog.sel_building("player", Town.plot_target(t.plots_of(b)[0]))


func test_selection_kinds() -> void:
	assert_eq(ActionCatalog.sel_site("player")["kind"], "own_town")
	assert_eq(ActionCatalog.sel_site("baron")["kind"], "enemy_town")
	assert_eq(ActionCatalog.sel_site("fort_west")["kind"], "fort")
	assert_eq(ActionCatalog.sel_site("exchange")["kind"], "exchange")
	assert_eq(ActionCatalog.sel_site("")["kind"], "none")
	assert_eq(_sel_of("military")["kind"], "building")
	assert_eq(ActionCatalog.sel_building("player", "wall")["kind"], "building")
	assert_eq(ActionCatalog.sel_building("player", "town_hall")["kind"], "own_town")
	assert_eq(ActionCatalog.sel_building("player", "plot:5")["kind"], "plot")
	assert_eq(ActionCatalog.sel_building("baron", "plot:0")["kind"], "enemy_town", "rival buildings select the town")
	Game.player_town().units = {"footman": 10}
	var mine: Army = Game.create_army("player", {"footman": 5})
	assert_eq(ActionCatalog.sel_army(mine.id)["kind"], "own_army")
	Game.town("baron").units = {"footman": 10}
	var theirs: Army = Game.create_army("baron", {"footman": 5})
	assert_eq(ActionCatalog.sel_army(theirs.id)["kind"], "enemy_army")


func test_button_sets_per_selection() -> void:
	assert_eq(_ids(ActionCatalog.sel_site("player")), ["build_population", "upgrade", "bank"] as Array[String],
		"town centre: Build Population, Upgrade and the Bank (#144, #141)")
	assert_eq(_ids(ActionCatalog.sel_none()), ["build", "research", "trade", "place_trade", "diplomacy"] as Array[String],
		"empty HUD: no Train, no New Army")
	assert_eq(_ids(ActionCatalog.sel_site("baron")),
		["raid", "capture", "alliance", "trade", "gift", "intel"] as Array[String])
	assert_eq(_ids(ActionCatalog.sel_site("fort_east")), ["capture", "intel"] as Array[String])
	var b: Array[String] = _ids(_sel_of("military"))
	assert_eq(b, ["upgrade", "info", "train", "research", "new_army", "demolish"] as Array[String], "Military: Train, Research, New Army, Demolish")
	for pair: Array in [["market", "trade"], ["market", "bank"], ["embassy", "diplomacy"], ["watchtower", "intel"], ["blacksmith", "research"]]:
		assert_true(_ids(_sel_of(pair[0])).has(pair[1]), "%s: %s" % pair)
	assert_true(_ids(_sel_of("market")).has("place_trade"), "Market: Place Trade")
	var free: int = Game.player_town().free_plot()
	assert_eq(_ids(ActionCatalog.sel_building("player", Town.plot_target(free))), ["build", "info"] as Array[String])
	Game.player_town().units = {"footman": 10}
	var a: Army = Game.create_army("player", {"footman": 5})
	var army_ids: Array[String] = _ids(ActionCatalog.sel_army(a.id))
	for id: String in ["attack", "raid", "defend_outskirts", "defend_walls", "halt", "return", "retreat",
			"split", "merge", "fight_to_last"]:
		assert_true(army_ids.has(id), "army has %s" % id)
	assert_lte(army_ids.size(), 15, "fits the 5x3 grid")
	Game.town("baron").units = {"footman": 10}
	var e: Army = Game.create_army("baron", {"footman": 5})
	assert_eq(_ids(ActionCatalog.sel_army(e.id)), ["intel", "intercept"] as Array[String])


func test_every_set_fits_the_grid_and_has_tooltips_with_hotkeys() -> void:
	for kind: String in ActionCatalog.SETS:
		assert_lte((ActionCatalog.SETS[kind] as Array).size(), 15, kind)
	var sel: Dictionary = ActionCatalog.sel_site("baron")
	for id: String in _ids(sel):
		assert_string_contains(ActionCatalog.tooltip_text(sel, id), "(%s)" % ActionCatalog.key_label(id))


func test_repair_shows_only_when_burned() -> void:
	var sel: Dictionary = _sel_of("farm")
	assert_false(_ids(sel).has("repair"))
	Game.player_town().plots[Town.plot_index(sel["target"])]["burned"] = true
	assert_true(_ids(sel).has("repair"))
	assert_string_contains(ActionCatalog.disabled_reason(sel, "upgrade"), "Burned")
	assert_eq(ActionCatalog.disabled_reason(sel, "repair"), "")
	assert_eq(ActionCatalog.run(sel, "repair"), "")
	assert_eq(Game.player_town().queue.size(), 1, "repair is queued")


func test_plot_build_reasons() -> void:
	var t: Town = Game.player_town()
	var sel: Dictionary = ActionCatalog.sel_building("player", Town.plot_target(t.outside_plots()[0]))
	assert_eq(ActionCatalog.disabled_reason(sel, "build"), "")
	assert_eq(ActionCatalog.run(sel, "build"), "modal:build")
	for b: String in ["woodcutter", "quarry", "farm", "iron_mine", "military", "sawmill", "storehouse", "mill"]:
		t.set_level(b, 1)
	assert_eq(t.plots_used(), 8)
	assert_eq(ActionCatalog.disabled_reason(sel, "build"), "Plots 8/8")


func test_demolish_action() -> void:
	var t: Town = Game.player_town()
	var sel: Dictionary = _sel_of("woodcutter")
	assert_eq(ActionCatalog.disabled_reason(sel, "demolish"), "")
	assert_eq(ActionCatalog.run(sel, "demolish"), "deselect")
	assert_eq(t.count_of("woodcutter"), 0)
	assert_eq(float(t.stock["wood"]), 57.0, "refund 50% of 15 wood")


func test_disabled_reasons() -> void:
	var t: Town = Game.player_town()
	t.set_level("town_hall", 2)
	t.stock["wood"] = 200.0
	t.stock["stone"] = 200.0
	t.stock["iron"] = 200.0
	var field: Dictionary = _sel_of("farm")
	assert_eq(ActionCatalog.disabled_reason(field, "upgrade"), "")
	assert_eq(ActionCatalog.disabled_reason(ActionCatalog.sel_site("player"), "trade"), "", "Trade opens from Town Hall 1")
	assert_eq(ActionCatalog.disabled_reason(ActionCatalog.sel_site("player"), "place_trade"), "Build a Market", "Place Trade needs a Market")
	t.set_level("market", 1)
	assert_eq(ActionCatalog.disabled_reason(ActionCatalog.sel_site("player"), "place_trade"), "", "Market L1 unlocks Place Trade")
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = 0.0
	var reason: String = ActionCatalog.disabled_reason(field, "upgrade")
	assert_string_starts_with(reason, "Short ")
	var tip: String = ActionCatalog.tooltip_text(field, "upgrade")
	assert_string_starts_with(tip, reason, "tooltip leads with the reason")
	assert_string_contains(ActionCatalog.tooltip_bbcode(field, "upgrade"), "[color=#ff6b5e]Short")
	# No army, no garrison: Raid has nothing to send.
	t.units = {}
	var baron: Dictionary = ActionCatalog.sel_site("baron")
	assert_eq(ActionCatalog.disabled_reason(baron, "raid"), "No army available")
	assert_eq(ActionCatalog.disabled_reason(ActionCatalog.sel_site("player"), "new_army"), "No units in the garrison")
	t.set_level("blacksmith", 0)
	assert_eq(ActionCatalog.disabled_reason(ActionCatalog.sel_site("player"), "research"), "Needs Blacksmith 1, Watchtower 2 or Military 2")
	t.set_level("watchtower", 0)
	assert_eq(ActionCatalog.disabled_reason(baron, "intel"), "Needs Watchtower 1")
	assert_ne(ActionCatalog.disabled_reason(baron, "alliance"), "", "alliance needs an Embassy slot and gold")
	assert_string_starts_with(ActionCatalog.disabled_reason(baron, "gift"), "Short")


func test_outcome_band_uses_the_data_wall_bonus() -> void:
	Game.player_town().units = {"footman": 10}
	Game.town("baron").units = {"footman": 10}
	Game.town("baron").set_level("wall", 1)
	# Equal power with the data Wall L1 (+15%): 1 / 1.15 = 0.87, i.e. Risky.
	# The old +10% scalar gave 0.91 (Even), so this proves the new data is used.
	assert_eq(ActionCatalog.outcome_band({"footman": 10}, "baron"), "Risky")


func test_army_reasons() -> void:
	Game.player_town().units = {"footman": 10}
	var a: Army = Game.create_army("player", {"footman": 1})
	var sel: Dictionary = ActionCatalog.sel_army(a.id)
	assert_eq(ActionCatalog.disabled_reason(sel, "split"), "Needs Military Intelligence", "one army early")
	Game.player_town().research[Game.MILITARY_INTEL] = 1
	assert_eq(ActionCatalog.disabled_reason(sel, "split"), "Needs 2+ units")
	assert_eq(ActionCatalog.disabled_reason(sel, "merge"), "No army here to merge with")
	assert_eq(ActionCatalog.disabled_reason(sel, "attack"), "")
	assert_true(Game.issue_order(a.id, Army.Order.RAID, "baron"))
	a.travelled = a.path_length * 0.9
	assert_string_contains(ActionCatalog.disabled_reason(sel, "return"), "recall")
	assert_string_contains(ActionCatalog.tooltip_text(sel, "return"), "Return (B)")


func test_run_actions() -> void:
	var t: Town = Game.player_town()
	t.stock["stone"] = 100.0
	var field: Dictionary = ActionCatalog.sel_building("player", "wall")
	assert_eq(ActionCatalog.run(field, "upgrade"), "")
	assert_eq(t.queue.size(), 1, "Upgrade queues the build (1 click)")
	assert_eq(ActionCatalog.run(ActionCatalog.sel_site("player"), "train"), "blocked", "no Train at the town centre")
	assert_eq(ActionCatalog.run(ActionCatalog.sel_none(), "train"), "blocked", "no Train on the empty HUD")
	t.set_level("military", 1)
	assert_eq(ActionCatalog.run(ActionCatalog.sel_site("player"), "train"), "blocked", "still not at the town centre")
	assert_eq(ActionCatalog.run(_sel_of("military"), "train"), "modal:train", "the Military trains")
	t.set_level("market", 1)
	assert_eq(ActionCatalog.run(ActionCatalog.sel_none(), "place_trade"), "panel:place_trade")
	t.units = {"footman": 10}
	assert_eq(ActionCatalog.run(ActionCatalog.sel_site("baron"), "raid"), "picker:raid")
	var a: Army = Game.create_army("player", {"footman": 4})
	var sel: Dictionary = ActionCatalog.sel_army(a.id)
	assert_eq(ActionCatalog.run(sel, "attack"), "target:attack")
	assert_eq(ActionCatalog.run(sel, "halt"), "")
	assert_eq(a.order, Army.Order.HALT)
	assert_eq(ActionCatalog.run(sel, "unknown"), "blocked")


func test_picker_sends_army_or_garrison_with_eta_and_band() -> void:
	var t: Town = Game.player_town()
	t.units = {"footman": 10}
	var a: Army = Game.create_army("player", {"footman": 4})
	var rows: Array[Dictionary] = ActionCatalog.picker_options("raid", "baron")
	assert_eq(rows.size(), 2, "one army and the garrison")
	assert_gt(float(rows[0]["eta"]), 0.0)
	assert_true(rows[0]["band"] in ["Favourable", "Even", "Risky"])
	assert_eq(int(rows[1]["army"]), -1)
	var sent: Army = ActionCatalog.send_picked("raid", "baron", rows[0])
	assert_eq(sent, a)
	assert_eq(a.order, Army.Order.RAID)
	var g: Army = ActionCatalog.send_picked("capture", "baron", ActionCatalog.picker_options("capture", "baron")[-1])
	assert_not_null(g, "the garrison marches too")
	assert_eq(t.unit_count(), 0)


func test_intercept_halts_ahead_of_the_enemy() -> void:
	Game.player_town().units = {"footman": 10}
	var mine: Army = Game.create_army("player", {"footman": 8})
	Game.town("warlord").units = {"footman": 10}
	var e: Army = Game.create_army("warlord", {"footman": 5})
	Game.issue_order(e.id, Army.Order.RAID, "player")
	var rows: Array[Dictionary] = ActionCatalog.picker_options("intercept", "", e.id)
	assert_eq(rows.size(), 1)
	var sent: Army = ActionCatalog.send_picked("intercept", "", rows[0])
	assert_eq(sent, mine)
	assert_eq(mine.order, Army.Order.HALT)


func test_defend_walls_all_garrison() -> void:
	Game.player_town().units = {"footman": 6}
	assert_gt(ActionCatalog.defend_walls_all("player"), 0)
	var found: bool = false
	for a: Army in Game.armies_of(Game.PLAYER_TOWN):
		if a.order == Army.Order.DEFEND_WALLS:
			found = true
	assert_true(found)


func test_cancel_upgrade_refunds() -> void:
	var t: Town = Game.player_town()
	var before: float = float(t.stock["wood"])
	assert_true(Game.request_build("player", t.outside_plots()[0], "woodcutter"))
	assert_lt(float(t.stock["wood"]), before)
	assert_true(Game.cancel_upgrade("player", 0))
	assert_almost_eq(float(t.stock["wood"]), before, 0.01)
	assert_true(t.queue.is_empty())

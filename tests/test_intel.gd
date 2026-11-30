extends GutTest
## Phase 4 milestone 1: intel per Watchtower level, ETA skew, size bands,
## warnings and the defender choice.


func before_each() -> void:
	Game.new_game(21)
	# These tests were written for a 6-footman garrison (E1 starts with 4).
	for id: String in Game.town_order:
		(Game.towns[id] as Town).units = {"footman": 6}
	Game.paused = true


func after_each() -> void:
	Game.paused = false


func _attack(units: Dictionary = {"footman": 6}, mode: Army.Mode = Army.Mode.RAID) -> Army:
	Game.town("warlord").units = units.duplicate()
	return Game.send_army("warlord", "player", units, mode)


func test_size_bands() -> void:
	assert_eq(Intel.size_band(3, 10), "Smaller")
	assert_eq(Intel.size_band(10, 10), "Similar")
	assert_eq(Intel.size_band(20, 10), "Larger")
	assert_eq(Intel.size_band(40, 10), "Overwhelming")
	assert_eq(Intel.size_band(5, 0), "Overwhelming")


func test_skew_bounds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i: int in 200:
		var s: float = Intel.roll_skew(rng)
		assert_between(s, 0.5, 1.5)


func test_levels_reveal_more() -> void:
	var a: Army = _attack({"footman": 4, "bowman": 2, "catapult": 1}, Army.Mode.CAPTURE)
	var r0: Dictionary = Intel.report(a, 0, 6, 1.4)
	assert_false(r0.has("attacker"))
	assert_false(r0["eta_exact"])
	assert_almost_eq(float(r0["eta"]), a.eta() * 1.4, 0.01)
	var r1: Dictionary = Intel.report(a, 1, 6, 1.4)
	assert_almost_eq(float(r1["eta"]), a.eta(), 0.01)
	assert_eq(r1["attacker"], "warlord")
	assert_false(r1.has("band"))
	var r2: Dictionary = Intel.report(a, 2, 6, 1.4)
	assert_eq(r2["band"], "Similar")
	assert_false(r2.has("composition"))
	var r3: Dictionary = Intel.report(a, 3, 6, 1.4)
	assert_eq(r3["mode"], "Capture")
	assert_eq(r3["composition"], {"infantry": 57, "ranged": 29, "siege": 14})
	assert_false(r3.has("units"))
	var r4: Dictionary = Intel.report(a, 4, 6, 1.4)
	assert_eq(r4["units"], {"footman": 4, "bowman": 2, "catapult": 1})


func test_warning_raised_and_uses_watchtower_level() -> void:
	watch_signals(Game)
	var a: Army = _attack()
	assert_signal_emitted(Game, "attack_warned")
	assert_eq(Game.warnings_for("player").size(), 1)
	assert_true(Game.events[-1].contains("WARNING"))
	var w: float = float(Game.warnings[a.id]["skew"])
	assert_between(w, 0.5, 1.5)
	assert_false(Game.intel_report(a.id, "player").has("attacker"))
	Game.player_town().set_level("watchtower", 3)
	assert_eq(Game.intel_report(a.id, "player")["mode"], "Raid")


func test_allies_share_intel_and_warnings() -> void:
	var a: Army = Game.send_army("warlord", "merchant", {"footman": 3}, Army.Mode.RAID)
	assert_eq(Game.warnings_for("player").size(), 0)
	Game.diplomacy.make_alliance("player", "merchant")
	# L4 is Spy Network research at a Watchtower L3 (E3b), shared by allies.
	var m: Town = Game.town("merchant")
	m.set_level("watchtower", 3)
	for r: String in Defs.RESOURCE_IDS:
		m.stock[r] = 1000.0
	assert_true(Game.request_research("merchant", "spy_network"))
	Military.advance_research(m, 10000.0)
	assert_eq(Game.intel_level("player"), 4)
	assert_eq(Game.warnings_for("player").size(), 1)
	assert_true(Game.intel_report(a.id, "player").has("units"))


func test_recall_marker_and_warning_cleared_on_return() -> void:
	var a: Army = _attack()
	assert_true(Game.intel_report(a.id, "player")["recallable"])
	a.travelled = a.path_length * 0.8
	assert_false(Game.intel_report(a.id, "player")["recallable"])
	a.travelled = a.path_length * 0.2
	Game.recall_army(a.id)
	Game.step(0.1)
	assert_false(Game.warnings.has(a.id))


func test_warning_cleared_when_a_raid_starts() -> void:
	var a: Army = _attack()
	assert_true(Game.warnings.has(a.id))
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	# E1: a starting town may have no lootable outside plots, so the raid
	# can finish and turn for home in the same tick. The warning still ends
	# the moment the army arrives.
	assert_true(a.state == Army.State.RAIDING or a.order == Army.Order.RETURN,
		"raid starts on arrival (or ends at once if there is nothing to loot)")
	assert_false(Game.warnings.has(a.id), "warning ends when the army arrives to raid")


func test_warning_cleared_when_a_siege_starts() -> void:
	var a: Army = _attack({"footman": 6}, Army.Mode.CAPTURE)
	assert_true(Game.warnings.has(a.id))
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	assert_not_null(Game.siege_at("player"))
	assert_false(Game.warnings.has(a.id), "warning ends when the army arrives to besiege")


func test_meet_on_road_intercepts() -> void:
	var a: Army = _attack({"footman": 4})
	var ahead: Array[String] = a.nodes_ahead()
	assert_false(ahead.is_empty())
	var node: String = ahead[ahead.size() - 1]
	var def: Army = Game.meet_on_road(a.id, node, {"footman": 6})
	assert_not_null(def)
	assert_eq(def.mode, Army.Mode.INTERCEPT)
	assert_eq(def.target, node)
	assert_eq(int(Game.player_town().units.get("footman", 0)), 0)


func test_army_sight_by_level() -> void:
	var a: Army = Game.create_army("baron", {"footman": 1})
	var nodes: Array[String] = ["baron", "wp_nw", "fort_west", "exchange", "wp_n_in"]
	var first_visible_at: Array[int] = [0, 0, 1, 2, 3]
	var own: Army = Game.create_army("player", {"footman": 1})
	own.station("wp_n_in")
	for level: int in 4:
		Game.player_town().set_level("watchtower", level)
		for i: int in nodes.size():
			a.station(nodes[i])
			var expected: bool = level >= first_visible_at[i]
			assert_eq(Game.visible_armies("player").has(a), expected, "L%d at %s" % [level, nodes[i]])
			assert_eq(Game.army_visible(a, "player"), expected)
			assert_true(Game.army_visible(own, "player"))
			assert_true(Game.roads.nodes.has(nodes[i]), "map locations stay known")


func test_army_sight_changes_when_it_marches_across_the_boundary() -> void:
	var a: Army = Game.send_army("baron", "player", {"footman": 3}, Army.Mode.RAID)
	a.travelled = Game.roads.edge_length("baron", "wp_nw")
	assert_true(Game.army_visible(a, "player"), "the boundary node is visible")
	a.travelled += 3.0
	assert_true(Game.army_visible(a, "player"), "the army is still in the town outskirts")
	a.travelled += 9.0
	assert_false(Game.army_visible(a, "player"), "beyond both the outskirts and the boundary node is fogged")
	Game.diplomacy.make_alliance("player", "merchant")
	Game.town("merchant").set_level("watchtower", 1)
	Game.town("baron").set_level("watchtower", 3)
	assert_eq(Game.intel_level("player"), 1, "only direct allies share Watchtower levels")
	assert_true(Game.army_visible(a, "player"), "the ally extends sight from Ashford")
	Game.break_alliance("player", "merchant")
	assert_false(Game.army_visible(a, "player"), "the alliance benefit ends immediately")


func test_warning_banner_observes_level_gates() -> void:
	var banner: PanelContainer = preload("res://scripts/ui/warning_banner.gd").new()
	add_child_autofree(banner)
	var a: Army = _attack({"footman": 4, "bowman": 2, "catapult": 1}, Army.Mode.CAPTURE)
	a.name = "Private Army Name"
	var detail: Label = banner.find_child("Detail", true, false)
	for level: int in 4:
		Game.player_town().set_level("watchtower", level)
		banner.refresh()
		assert_eq(banner.title.text.contains("The Warlord"), level >= 1)
		assert_false(banner.title.text.contains(a.name))
		assert_eq(detail.text.contains("ETA ~"), level == 0)
		assert_eq(detail.text.contains("Size:"), level >= 2)
		assert_eq(detail.text.contains("inf 57%"), level >= 3)
		assert_eq(detail.text.contains("Capture"), level >= 3)
		assert_false(detail.text.contains("Footman"))
	assert_true(Game.intel_report(a.id, "merchant").is_empty(), "uninvolved lords receive no warning")


func test_map_applies_fog_to_army_picking_and_battle_markers() -> void:
	var main: Node3D = preload("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	Game.ai_enabled = false
	var a: Army = Game.create_army("baron", {"footman": 2})
	a.station("exchange", Army.State.MARCHING)
	var pos: Vector3 = a.position(Game.roads)
	var layer: Node3D = main.armies
	layer.sync()
	assert_false(layer.visuals.has(a.id))
	assert_ne(main.selection_at(pos)["kind"], "enemy_army")
	Game.player_town().set_level("watchtower", 2)
	layer.sync()
	assert_true((layer.visuals[a.id] as Node3D).visible)
	assert_eq(main.selection_at(pos)["army"], a.id)
	main.ui.select(ActionCatalog.sel_army(a.id))
	Game.player_town().set_level("watchtower", 0)
	main.ui.refresh()
	assert_eq(main.ui.selection["kind"], "none")
	var b: Army = Game.create_army("warlord", {"footman": 2})
	b.station("exchange")
	var battle: Engagement = Game._start_engagement(a, pos, b, pos + Vector3(0, 0, 3))
	var battles: Node3D = main.get_node("EngagementLayer")
	battles.sync()
	assert_false(Game.has_latest_battle)
	assert_null(battles.get_node_or_null("Engagement%d" % battle.id))
	Game.player_town().set_level("watchtower", 3)
	battles.sync()
	assert_not_null(battles.get_node_or_null("Engagement%d" % battle.id))


func test_watchtower_costs_resources_at_each_level() -> void:
	for level: int in range(1, 4):
		var cost: Dictionary = Town.level_cost("watchtower", level)
		assert_false(cost.is_empty())
		var expected_gold: float = 0.0 if level == 1 else (5.0 if level == 2 else 15.0)
		assert_eq(float(cost.get("gold", 0.0)), expected_gold)


func test_town_visual_keeps_inner_plots_private_until_capture() -> void:
	var rival: Town = Game.town("baron")
	rival.set_level("town_hall", 3)
	rival.set_level("military", 1)
	var outside: Dictionary = rival.plots[rival.free_plot(false)]
	outside["building"] = "market"
	outside["level"] = 1
	var visual: Node3D = preload("res://scenes/art/town.tscn").instantiate()
	visual.town_id = rival.id
	add_child_autofree(visual)
	Game.player_town().set_level("watchtower", 3)
	assert_eq(_visual_buildings(visual), {"town_hall": 1, "market": 1})
	rival.owner = Game.PLAYER_TOWN
	Game.site_captured.emit(rival.id, rival.owner)
	assert_eq(_visual_buildings(visual), {"town_hall": 3, "military": 1, "market": 1})


func _visual_buildings(town: Node3D) -> Dictionary:
	var buildings: Dictionary = {}
	for child: Node in town._content.get_children():
		if child.get_script() == preload("res://scripts/world/building_visual.gd"):
			buildings[child.get("building_id")] = child.get("level")
	return buildings


func test_allies_cannot_attack_each_other() -> void:
	Game.diplomacy.make_alliance("player", "baron")
	assert_eq(Game.send_block_reason("player", "baron", {"footman": 2}, Army.Mode.RAID), "Allies can't attack each other")
	assert_eq(Game.send_block_reason("player", "baron", {"footman": 2}, Army.Mode.REINFORCE), "")

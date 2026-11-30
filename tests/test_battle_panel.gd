extends GutTest
## Issue #170: live battle panel data and the mid-battle commands (stance,
## Retreat, Commit reserves, Focus target from data/tactics.json).

var _saved_reach: Variant = null


func before_each() -> void:
	Game.new_game(41)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		t.units = {}
		t.stock["gold"] = 10000
	# Military Intelligence: the player may field several armies.
	Game.player_town().research["military_intelligence"] = 1


func after_each() -> void:
	if _saved_reach != null:
		Tactics.cfg()["reserves"]["max_distance"] = _saved_reach
		_saved_reach = null
	Game.paused = false


func _army(units: Dictionary) -> Army:
	Town.add_units(Game.player_town().units, units)
	return Game.create_army("player", units)


## Player army assaulting the Baron's walls; returns it once the siege runs.
func _siege() -> Army:
	var dest: Town = Game.site("baron")
	dest.set_level("wall", 1)
	dest.units = {"footman": 6, "bowman": 4}
	var a: Army = _army({"footman": 20, "spearman": 6})
	assert_true(Game.issue_order(a.id, Army.Order.ATTACK, "baron"))
	a.travelled = a.path_length - 0.01
	var t: float = 0.0
	while Game.siege_at("baron") == null and t < 30.0:
		Game.step(0.1)
		t += 0.1
	assert_not_null(Game.siege_at("baron"), "siege started")
	return a


func test_panel_data_lists_both_sides_with_groups_and_outcome() -> void:
	var a: Army = _siege()
	Game.step(3.0)
	var e: Engagement = Game.siege_at("baron")
	var d: Dictionary = Game.battle_panel_data(e.id)
	assert_true(bool(d["siege"]))
	assert_ne(String(d["terrain"]), "")
	assert_eq(int(d["my_side"]), e.side_of(a))
	assert_between(float(d["projected"]), 0.0, 1.0)
	var mine: Dictionary = (d["sides"] as Array)[e.side_of(a)]
	assert_true(bool(mine["mine"]))
	var row: Dictionary = (mine["armies"] as Array)[0]
	assert_eq(int(row["id"]), a.id)
	assert_eq(String(row["stance"]), a.stance)
	assert_ne(String(row["veterancy"]), "")
	var units: Dictionary = {}
	for g: Dictionary in row["groups"]:
		units[String(g["unit"])] = g
		assert_between(float(g["hp"]), 0.0, 1.0)
		assert_between(float(g["morale"]), 0.0, 1.0)
	assert_true(units.has("footman") and units.has("spearman"), "one row per unit type")
	var enemy: Dictionary = (d["sides"] as Array)[1 - e.side_of(a)]
	var garrison: Dictionary = (enemy["armies"] as Array)[-1]
	assert_string_contains(String(garrison["name"]), "garrison")
	assert_false((garrison["groups"] as Array).is_empty())
	assert_string_contains(BattleIntel.outcome_text(d), "Projected")


func test_counter_feed_merges_repeats_and_caps_its_length() -> void:
	var a: Army = _siege()
	var e: Engagement = Game.siege_at("baron")
	Game.battle_feed.erase(e.id)
	for i: int in 3:
		Game._note_battle_hit(e.id, a.id, Engagement.GARRISON_KEY, "spearman", 5.0, true, "counter", Vector3.ZERO)
	var feed: Array = Game.battle_feed[e.id]
	assert_eq(feed.size(), 1, "repeats merge")
	assert_eq(int(feed[0]["n"]), 3)
	Game._note_battle_hit(e.id, a.id, Engagement.GARRISON_KEY, "spearman", 5.0, false, "", Vector3.ZERO)
	assert_eq((Game.battle_feed[e.id] as Array).size(), 1, "plain hits are not logged")
	var cap: int = int(Tactics.value("panel", "recent_events", 6))
	for u: String in ["footman", "bowman", "slinger", "trained_footman", "crossbowman", "trained_spearman", "skilled_bowman"]:
		Game._note_battle_hit(e.id, a.id, Engagement.GARRISON_KEY, u, 5.0, true, "counter", Vector3.ZERO)
	assert_eq((Game.battle_feed[e.id] as Array).size(), cap)
	var events: Array = Game.battle_panel_data(e.id)["events"]
	assert_string_contains(String(events[-1]), "COUNTER!")


func test_stance_command_changes_the_soldiers() -> void:
	var a: Army = _siege()
	var e: Engagement = Game.siege_at("baron")
	var other: String = Combat.stance_ids()[0] if Combat.stance_ids()[0] != a.stance else Combat.stance_ids()[1]
	var panel := BattlePanel.new()
	add_child_autofree(panel)
	panel.open_for(e.id)
	assert_true(panel.set_stance(a.id, other))
	assert_eq(a.stance, other)
	for s: BattleSim.Soldier in e.soldiers_of(a):
		assert_eq(s.stance, other)


func test_retreat_command_pulls_the_army_out() -> void:
	var a: Army = _siege()
	var panel := BattlePanel.new()
	add_child_autofree(panel)
	panel.open_for(Game.siege_at("baron").id)
	assert_not_null(panel.commands.find_child("Retreat", true, false))
	assert_true(panel.retreat(a.id))
	var e: Engagement = Game.siege_at("baron")
	assert_true(a.order == Army.Order.RETREAT or (e != null and e.retreating.has(a.id)), "retreating")


func test_focus_target_sets_the_sim_bias_and_needs_melee() -> void:
	var a: Army = _siege()
	var e: Engagement = Game.siege_at("baron")
	assert_true(Game.set_focus_target(a.id, true))
	assert_true(e.sim.focus_armies.has(a.id))
	assert_true(Game.set_focus_target(a.id, false))
	assert_false(e.sim.focus_armies.has(a.id))
	var b: Army = _army({"bowman": 5})
	assert_ne(Game.focus_block_reason(b.id), "", "ranged-only army has a reason")
	assert_false(Game.set_focus_target(b.id, true))


func test_focus_bias_makes_melee_pick_the_archer_over_a_closer_footman() -> void:
	for focus: bool in [false, true]:
		var sim := BattleSim.new(BattleSim.Context.ROAD, 0, 7)
		var s: BattleSim.Soldier = sim.add_soldier("footman", BattleSim.ATTACKER, Vector2(0, 0))
		s.army_id = 1
		var near: BattleSim.Soldier = sim.add_soldier("footman", BattleSim.DEFENDER, Vector2(0, 4))
		var archer: BattleSim.Soldier = sim.add_soldier("bowman", BattleSim.DEFENDER, Vector2(0, 7))
		if focus:
			sim.focus_armies[1] = true
		sim._retarget(s)
		assert_eq(s.target, archer if focus else near, "focus %s" % focus)


func test_commit_reserves_sends_the_nearest_idle_army() -> void:
	var a: Army = _siege()
	var e: Engagement = Game.siege_at("baron")
	_saved_reach = Tactics.cfg()["reserves"]["max_distance"]
	Tactics.cfg()["reserves"]["max_distance"] = 0.0
	assert_ne(Game.commit_reserves_block_reason(e.id), "", "nothing in reach")
	var r: Army = _army({"footman": 8})
	assert_string_contains(Game.commit_reserves_block_reason(e.id), "No idle army")
	Tactics.cfg()["reserves"]["max_distance"] = 100000.0
	assert_eq(Game.reserve_candidates(e.id), [r] as Array[Army])
	assert_eq(Game.commit_reserves_block_reason(e.id), "")
	assert_eq(Game.commit_reserves(e.id), r)
	assert_eq(r.order, Army.Order.ATTACK)
	assert_eq(r.order_target, "baron")
	r.travelled = r.path_length - 0.01
	var t: float = 0.0
	while not e.has_army(r) and t < 20.0 and not e.sim.finished:
		Game.step(0.1)
		t += 0.1
	assert_true(e.has_army(r), "reserves join the fight")
	assert_true(e.has_army(a))


func test_main_scene_opens_the_panel_with_period_and_esc_closes_it() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	Game.ai_enabled = false
	for id: String in Game.town_order:
		(Game.towns[id] as Town).units = {}
	_siege()
	var ui: Control = main.get_node("UI/MatchUI")
	main.focus_latest_battle()
	assert_true(ui.battle_panel.visible, ". opens the latest battle")
	assert_not_null(ui.battle_panel.commands.find_child("CommitReserves", true, false))
	assert_not_null(ui.battle_panel.commands.find_child("Focus", true, false))
	assert_eq(main.engagement_at(Game.siege_at("baron").center), Game.siege_at("baron").id)
	assert_true(ui.handle_key(KEY_ESCAPE))
	assert_false(ui.battle_panel.visible, "Esc closes it")

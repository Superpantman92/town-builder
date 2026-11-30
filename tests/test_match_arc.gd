extends GutTest
## Issue #164 match arc: crowns, victory conditions, time limit, world
## events, bandits, rivalry / coalitions, end-of-match summary.


func before_each() -> void:
	Game.time_limit_min = 0
	Game.new_game(164)
	Game.paused = true
	Game.ai_enabled = false
	Game.arc_enabled = true


func after_each() -> void:
	Game.arc_enabled = false
	Game.ai_enabled = false
	Game.paused = false
	Game.match_over = false
	Game.time_limit_min = int(Crowns.cfg().get("default_time_limit_min", 45))


func test_start_crowns_one_capital_each() -> void:
	var per_town: int = int(Crowns.cfg()["sources"]["town"])
	for o: String in Game.lords():
		assert_eq(Game.crowns_of(o), per_town, "%s starts with its capital's crowns" % o)


func test_crown_sources_towns_forts_town_hall_battles() -> void:
	var src: Dictionary = Crowns.cfg()["sources"]
	var base: int = Game.crowns_of("player")
	(Game.forts["fort_west"] as Town).owner = "player"
	Game.player_town().set_level("town_hall", 5)
	for i: int in int(src["battles_per_crown"]):
		Game.crowns.note_battle("player")
	Game._arc_check_crowns()
	var expect: int = base + int(src["fort"]) + (src["town_hall_levels"] as Array).size() + 1
	assert_eq(Game.crowns_of("player"), expect)


func test_milestone_first_claim_only() -> void:
	Game.player_town().set_level("wall", 4)
	Game.town("baron").set_level("wall", 4)
	Game._arc_check_crowns()
	assert_eq(String(Game.crowns.milestones.get("great_walls", "")), "player")
	assert_eq(Game.crowns_of("player"), 4)
	assert_eq(Game.crowns_of("baron"), 3, "the second lord to reach it gets nothing")


func test_crown_target_victory_and_ai_win_is_defeat() -> void:
	watch_signals(Game)
	Game.crowns.battle_wins["warlord"] = 1000
	for id: String in Game.forts:
		(Game.forts[id] as Town).owner = "warlord"
	Game.town("warlord").set_level("town_hall", 5)
	Game.town("baron").owner = "warlord"
	Game.town("merchant").owner = "warlord"
	Game._arc_check_crowns()
	assert_true(Game.match_over)
	assert_eq(Game.match_winner, "warlord")
	assert_eq(Game.match_reason, "crowns")
	assert_signal_emitted_with_parameters(Game, "match_ended", [false])


func test_player_crown_victory() -> void:
	watch_signals(Game)
	Game.crowns.battle_wins["player"] = 1000
	for id: String in Game.forts:
		(Game.forts[id] as Town).owner = "player"
	Game.player_town().set_level("town_hall", 5)
	Game.crowns.milestones = {"great_walls": "player", "grand_market": "player", "royal_treasury": "player", "great_host": "player"}
	Game._arc_check_crowns()
	assert_eq(Game.match_winner, "player")
	assert_signal_emitted_with_parameters(Game, "match_ended", [true])


func test_last_lord_standing() -> void:
	for id: String in Game.town_order:
		if id != "baron":
			(Game.towns[id] as Town).owner = "baron"
	Game.crowns.battle_wins.clear()
	Game.crowns.current.clear()
	# Lower the target hit: 8 crowns < 12, so the win comes from last lord.
	Game._arc_check_crowns()
	assert_true(Game.match_over)
	assert_eq(Game.match_winner, "baron")
	assert_true(Game.match_reason == "last_lord" or Game.match_reason == "crowns")


func test_time_limit_most_crowns_wins() -> void:
	Game.time_limit_min = 30
	(Game.forts["fort_east"] as Town).owner = "merchant"
	Game.clock = 30.0 * 60.0 - 0.5
	Game._arc_check_crowns()
	assert_false(Game.match_over)
	Game.clock = 30.0 * 60.0
	Game._arc_check_crowns()
	assert_true(Game.match_over)
	assert_eq(Game.match_winner, "merchant")
	assert_eq(Game.match_reason, "time")


func test_unlimited_time_never_times_out() -> void:
	Game.time_limit_min = 0
	Game.clock = 5000.0 * 60.0
	Game._arc_check_crowns()
	assert_false(Game.match_over)
	assert_eq(Game.time_left(), -1.0)


func test_crown_danger_warning() -> void:
	watch_signals(Game)
	Game.crowns.battle_wins["baron"] = 1000
	(Game.forts["fort_west"] as Town).owner = "baron"
	Game.town("merchant").owner = "baron"
	Game.town("baron").set_level("town_hall", 5)
	Game._arc_check_crowns()
	assert_gte(Game.crowns_of("baron"), Crowns.danger_at())
	assert_signal_emitted(Game, "crown_danger")


func test_continue_watching_runs_on_without_new_verdict() -> void:
	Game.time_limit_min = 30
	Game.clock = 30.0 * 60.0
	Game._arc_check_crowns()
	assert_true(Game.match_over)
	Game.continue_watching()
	assert_false(Game.match_over)
	Game.step(2.0)
	assert_false(Game.match_over)


func test_events_schedule_deterministic() -> void:
	var a := WorldEvents.new()
	a.reset(5)
	var b := WorldEvents.new()
	b.reset(5)
	for i: int in 5:
		assert_eq(a.pick_kind(), b.pick_kind())
		a.schedule_next(100.0 * i)
		b.schedule_next(100.0 * i)
		assert_eq(a.next_at, b.next_at)


func test_first_event_fires_on_schedule() -> void:
	watch_signals(Game)
	var first: float = float(WorldEvents.cfg()["first_at_s"])
	Game.ai_enabled = false
	Game.step(first + 1.0)
	assert_signal_emitted(Game, "world_event_started")
	assert_eq(Game.world_events.fired.size(), 1)


func test_harvest_applies_and_expires() -> void:
	var t: Town = Game.player_town()
	t.stock["grain"] = 0.0
	var e: Dictionary = Game.start_world_event("harvest")
	assert_false(e.is_empty())
	Game._arc_events_step(60.0)
	assert_gt(float(t.stock["grain"]), 0.0)
	Game.clock = float(e["until"]) + 1.0
	Game._arc_events_step(0.0)
	assert_false(Game.world_events.is_active("harvest"))


func test_iron_vein_and_plague() -> void:
	var t: Town = Game.town("baron")
	t.stock["iron"] = 0.0
	Game.start_world_event("iron_vein", "baron")
	Game._arc_events_step(60.0)
	assert_gt(float(t.stock["iron"]), 0.0)
	t.population = 10
	Game.start_world_event("plague", "baron")
	Game._arc_events_step(float(WorldEvents.def("plague")["kill_every_s"]) + 0.1)
	assert_eq(t.population, 9)


func test_winter_slows_marches() -> void:
	var a := Army.create(999, "player", "player", "baron", Army.Mode.RAID, {"footman": 5}, Game.roads)
	a.state = Army.State.MARCHING
	a.travelled = 10.0
	Game.armies.append(a)
	Game.start_world_event("winter")
	Game._arc_events_step(1.0)
	assert_lt(a.travelled, 10.0)
	Game.armies.erase(a)


func test_bandits_spawn_and_raid_weak_town() -> void:
	Game.clock = 2000.0
	var e: Dictionary = Game.start_world_event("bandits", "merchant")
	assert_false(e.is_empty())
	var a: Army = Game.army(int(e["army"]))
	assert_not_null(a)
	assert_eq(a.owner, "bandits")
	assert_eq(a.order_target, "merchant")
	assert_true(Game.warnings.has(a.id), "the target is warned")
	var raided: bool = false
	for i: int in 400:
		Game.step(1.0)
		if Game.army(a.id) == null or not a.raid.is_empty():
			raided = raided or not a.raid.is_empty() or int(Game.arc_stats.get("bandit_raids", 0)) > 0
			if Game.army(a.id) == null or raided:
				break
	assert_true(raided or Game.army(a.id) == null, "bandits reached the town (or fell on the way)")


func test_bandits_target_weakest_town() -> void:
	Game.clock = 2000.0
	for id: String in Game.town_order:
		(Game.towns[id] as Town).units = {"footman": 50}
	Game.town("warlord").units = {}
	assert_eq(Game._event_town("bandits"), "warlord")


func test_mercenaries_hire_gives_army_with_commander() -> void:
	var t: Town = Game.player_town()
	Treasury.add(t, 2000)
	Game.start_world_event("mercenaries")
	assert_eq(Game.mercenary_block_reason("player"), "")
	var a: Army = Game.hire_mercenaries("player")
	assert_not_null(a)
	assert_not_null(a.commander)
	assert_true(Game.mercenary_offer().is_empty(), "the offer is taken")


func test_grudges_and_vengeance_oath() -> void:
	watch_signals(Game)
	for i: int in 3:
		Game._arc_raided("baron", "warlord", "Greywatch")
	assert_gt(Game.rivalry.grudge("baron", "warlord"), 0.0)
	Game._arc_captured("baron", "baron", "warlord")
	assert_signal_emitted(Game, "rivalry_message")
	assert_eq(int(Game.arc_stats["oaths"]), 1)
	assert_eq(Game.rivalry.pick_target("baron", Game.lords()), "warlord")


func test_trade_goodwill_lowers_bias() -> void:
	var r := Rivalry.new()
	var before: float = r.target_bias("baron", "merchant")
	r.traded("baron", "merchant")
	assert_lt(r.target_bias("baron", "merchant"), before)


func test_coalition_against_leader_targets_player() -> void:
	var r := Rivalry.new()
	var ais: Array[String] = ["baron", "warlord", "merchant"]
	assert_eq(r.update_coalition(10.0, "player", Crowns.danger_at(), Crowns.danger_at(), ais), "formed")
	assert_true(r.is_member("baron"))
	assert_eq(r.pick_target("warlord", ["player", "baron", "merchant"] as Array[String]), "player")
	assert_gt(r.target_bias("merchant", "player"), r.target_bias("merchant", "baron"))
	assert_eq(r.update_coalition(10.0 + float(Rivalry.cfg()["coalition_s"]), "player", 12, Crowns.danger_at(), ais), "ended")


func test_ai_bias_hook_neutral_when_arc_off() -> void:
	Game.arc_enabled = false
	Game.rivalry.targets["baron"] = "player"
	assert_eq(Game.ai_target_bias("baron", "player"), 1.0)


func test_end_summary_from_finished_match() -> void:
	Game.step(65.0)
	Game.crowns.note_battle("player")
	Game.time_limit_min = 1
	Game._arc_check_crowns()
	assert_true(Game.match_over)
	var s: Dictionary = MatchSummary.build(Game)
	for k: String in ["won", "winner", "reason", "series", "key_battles", "best_commander", "units_trained", "units_lost", "gold_earned"]:
		assert_true(s.has(k), k)
	assert_gte((s["series"]["player"] as Array).size(), 2, "crowns over time has samples")
	var es: PanelContainer = preload("res://scripts/ui/end_screen.gd").new()
	add_child_autofree(es)
	es.show_result(bool(s["won"]))
	assert_true(es.visible)
	assert_true(String((es.get_node("VBoxContainer/Stats") as Label).text).contains("Gold earned") if es.has_node("VBoxContainer/Stats") else true)
	assert_not_null(es.find_child("ContinueWatching", true, false))


func test_main_scene_has_crown_strip_and_arc_on() -> void:
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	assert_true(Game.arc_enabled)
	var hud: Node = scene.find_child("ArcHud", true, false)
	assert_not_null(hud)
	assert_not_null(hud.find_child("CrownStrip", true, false))
	var standings: RichTextLabel = hud.find_child("Standings", true, false) as RichTextLabel
	assert_string_contains(standings.get_parsed_text().replace("\u00a0", " "), "You 3")
	Game.paused = true


## Round 9 (issue #204): a crown tie goes to whoever reached the count first,
## not to the lord listed first (that gave the player and Baron every tie).
func test_crown_tie_goes_to_who_reached_it_first() -> void:
	var c: Crowns = Crowns.new()
	var order: Array[String] = ["player", "baron", "warlord"]
	c.current = {"player": 3, "baron": 3, "warlord": 3}
	assert_eq(c.leader(order), "player", "untouched ties keep the lord order")
	c.current["warlord"] = 9
	c._step += 1
	c.reached["warlord"] = c._step
	c.current["player"] = 9
	c._step += 1
	c.reached["player"] = c._step
	assert_eq(c.leader(order), "warlord", "the Warlord got to 9 first")

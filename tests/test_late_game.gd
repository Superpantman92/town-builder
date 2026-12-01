extends GutTest
## Issue #195 late game: wonders, royal titles and endgame crises
## (LateGame bookkeeping, Game wiring, AI use, UI text, save / load).


func before_each() -> void:
	Game.time_limit_min = 0
	Game.new_game(195, "normal")
	Game.paused = true
	Game.ai_enabled = false
	Game.arc_enabled = true
	Game.ai.clear()


func after_each() -> void:
	Game.arc_enabled = false
	Game.ai_enabled = false
	Game.paused = false
	Game.match_over = false
	Game.time_limit_min = int(Crowns.cfg().get("default_time_limit_min", 45))


func _town(owner: String) -> Town:
	for id: String in Game.town_order:
		if (Game.towns[id] as Town).owner == owner:
			return Game.towns[id]
	return null


func _th3(t: Town) -> void:
	t.levels["town_hall"] = 3
	for r: String in ["wood", "stone", "iron", "grain"]:
		t.stock[r] = 1500.0
	Treasury.add(t, 200)


func _finish_wonder(owner: String) -> void:
	var w: String = String(Game.late_game.project_of(owner)["wonder"])
	for i: int in LateGame.stages_needed(w) * 2:
		if Game.late_game.built.has(w):
			return
		var p: Dictionary = Game.late_game.project_of(owner)
		if float(p["working_until"]) <= 0.0:
			assert_true(Game.fund_wonder_stage(owner), "stage %d funded" % int(p["stages"]))
		Game.clock += float(LateGame.wonder_def(w).get("stage_time_s", 60)) + 1.0
		Game._late_step(0.1)


func test_data_has_three_wonders_titles_and_four_crises() -> void:
	assert_eq(LateGame.wonder_ids().size(), 3)
	assert_eq(LateGame.title_ids().size(), 3)
	for k: String in ["succession", "revolt", "invasion", "famine"]:
		assert_false(LateGame.crisis_def(k).is_empty(), k)
	assert_eq(LateGame.favourite_wonder("merchant"), "market_hall")
	assert_eq(LateGame.favourite_wonder("warlord"), "citadel")
	assert_eq(LateGame.favourite_wonder("baron"), "cathedral")
	assert_eq(LateGame.favourite_title("merchant"), "treasurer")
	assert_eq(LateGame.favourite_title("warlord"), "marshal")
	assert_eq(LateGame.favourite_title("baron"), "chancellor")


func test_wonder_needs_town_hall_3_and_one_project_per_lord() -> void:
	var t: Town = Game.player_town()
	assert_ne(Game.wonder_start_reason(t.id, "cathedral"), "", "Town Hall 1 cannot")
	_th3(t)
	assert_eq(Game.wonder_start_reason(t.id, "cathedral"), "")
	assert_true(Game.start_wonder(t.id, "cathedral"))
	assert_eq(Game.wonder_start_reason(t.id, "citadel"), "Already building a wonder")


func test_contributions_fill_stages_and_only_one_lord_finishes() -> void:
	var me: Town = Game.player_town()
	var rival: Town = _town("baron")
	_th3(me)
	_th3(rival)
	assert_true(Game.start_wonder(me.id, "cathedral"))
	assert_true(Game.start_wonder(rival.id, "cathedral"))
	var wood: float = float(me.stock["wood"])
	assert_true(Game.fund_wonder_stage(Game.PLAYER_TOWN))
	assert_lt(float(me.stock["wood"]), wood, "resources paid in")
	var p: Dictionary = Game.late_game.project_of(Game.PLAYER_TOWN)
	assert_gt(float(p["working_until"]), 0.0, "a fully paid stage starts")
	assert_gt(LateGame.progress(p, Game.clock), 0.0)
	_finish_wonder(Game.PLAYER_TOWN)
	assert_true(Game.has_wonder(Game.PLAYER_TOWN, "cathedral"))
	assert_true(Game.late_game.project_of("baron").is_empty(), "the rival's works are abandoned")
	assert_ne(Game.wonder_start_reason(rival.id, "cathedral"), "", "nobody can build it again")
	Game._arc_check_crowns()
	assert_eq(int(Game.crowns.late.get(Game.PLAYER_TOWN, 0)), int(LateGame.wonder_def("cathedral").get("crowns", 2)))


func test_partial_contribution_keeps_a_reserve() -> void:
	var t: Town = Game.player_town()
	_th3(t)
	t.stock["stone"] = 50.0
	Game.start_wonder(t.id, "cathedral")
	Game.contribute_wonder(Game.PLAYER_TOWN, 0.5, {"stone": 20.0})
	assert_almost_eq(float(t.stock["stone"]), 35.0, 0.01, "half of what lies above the reserve")
	assert_lt(LateGame.paid_share(Game.late_game.project_of(Game.PLAYER_TOWN)), 1.0)


func test_raid_sets_back_the_stage_and_capture_hands_over_the_works() -> void:
	var t: Town = Game.player_town()
	_th3(t)
	Game.start_wonder(t.id, "citadel")
	Game.fund_wonder_stage(Game.PLAYER_TOWN)
	var p: Dictionary = Game.late_game.project_of(Game.PLAYER_TOWN)
	var before: float = float(p["working_until"])
	Game._late_raided(t, "baron")
	assert_gt(float(p["working_until"]), before, "a raid delays the stage")
	t.owner = "warlord"
	Game._late_captured(t.id, Game.PLAYER_TOWN, "warlord")
	assert_eq(String(p["owner"]), "warlord")
	assert_eq(Game.late_game.project_of(Game.PLAYER_TOWN), {})


func test_wonder_effects_market_hall_gold_and_citadel_garrison() -> void:
	var t: Town = Game.player_town()
	_th3(t)
	Game.late_game.built["market_hall"] = t.id
	var g: int = Treasury.gold(t)
	Game._late_effects(60.0)
	assert_eq(Treasury.gold(t), g + int(LateGame.wonder_def("market_hall").get("gold_per_min", 3)))
	Game.late_game.built["citadel"] = t.id
	var n: int = Town.count_units(t.units)
	Game._late_effects(float(LateGame.wonder_def("citadel").get("garrison_every_s", 60)) + 1.0)
	assert_eq(Town.count_units(t.units), n + 1, "a free garrison unit")


func test_cathedral_spares_plague() -> void:
	var t: Town = Game.player_town()
	Game.late_game.built["cathedral"] = t.id
	t.population = 10
	var e: Dictionary = Game.start_world_event("plague", t.id)
	Game._apply_world_event(e, 200.0)
	assert_eq(t.population, 10)


func test_titles_claim_rules_and_crowns() -> void:
	var lg: LateGame = Game.late_game
	Game.clock = LateGame.rule("title_rules", "min_clock_s", 900.0) + 1.0
	Game.crowns.current = {"player": 7, "baron": 5, "warlord": 3, "merchant": 3}
	assert_eq(Game.title_claim_reason("baron", "marshal").substr(0, 4), "Need", "baron needs more crowns")
	assert_true(Game.claim_title(Game.PLAYER_TOWN, "marshal"))
	assert_eq(lg.holder("marshal"), Game.PLAYER_TOWN)
	assert_eq(Game.title_claim_reason(Game.PLAYER_TOWN, "treasurer"), "You already hold a title")
	assert_eq(lg.bonus_crowns(Game.PLAYER_TOWN, Game._late_town_owner()), 1)
	assert_eq(Game._late_army_cap_bonus(Game.PLAYER_TOWN), 1, "Marshal gives +1 army cap")
	lg.strip("marshal", Game.clock)
	assert_eq(Game._late_army_cap_bonus(Game.PLAYER_TOWN), 0)
	assert_ne(Game.title_claim_reason(Game.PLAYER_TOWN, "marshal"), "", "a stripped lord waits")


func test_title_too_early_is_refused() -> void:
	Game.clock = 10.0
	Game.crowns.current = {"player": 9}
	assert_string_contains(Game.title_claim_reason(Game.PLAYER_TOWN, "chancellor"), "Titles open")


func test_contest_vote_with_weights_and_battles() -> void:
	var lg := LateGame.new()
	lg.reset(1)
	lg.claim("chancellor", "baron", 0.0)
	var crowns: Dictionary = {"baron": 8, "warlord": 7, "merchant": 4, "player": 4}
	assert_eq(lg.contest_block_reason("warlord", "chancellor", crowns, 10.0).substr(0, 7), "Contest", "min hold time")
	assert_eq(lg.contest_block_reason("warlord", "chancellor", crowns, 1000.0), "")
	lg.open_contest("chancellor", "warlord", 1000.0)
	assert_true(lg.vote("chancellor", "merchant", "warlord"))
	assert_false(lg.vote("chancellor", "baron", "warlord"), "contestants do not vote")
	assert_true(lg.vote("chancellor", "player", "baron"))
	lg.note_battle("warlord", "baron")
	var even: Callable = func(_v: String) -> float: return 1.0
	var res: Array[Dictionary] = lg.resolve_contests(2000.0, even)
	assert_eq(res.size(), 1)
	assert_eq(String(res[0]["winner"]), "warlord", "a battle win breaks the tie")
	assert_eq(lg.holder("chancellor"), "warlord")


func test_tie_keeps_the_holder() -> void:
	var lg := LateGame.new()
	lg.reset(1)
	lg.claim("treasurer", "merchant", 0.0)
	lg.open_contest("treasurer", "baron", 1000.0)
	var res: Array[Dictionary] = lg.resolve_contests(5000.0, func(_v: String) -> float: return 1.0)
	assert_eq(String(res[0]["winner"]), "merchant")


func test_game_ai_votes_and_vote_weight() -> void:
	Game.late_game.claim("chancellor", "baron", 0.0)
	assert_almost_eq(Game.title_vote_weight("baron"), float(LateGame.title_def("chancellor").get("vote_weight", 2)), 0.001)
	Game.late_game.built["cathedral"] = _town("merchant").id
	assert_almost_eq(Game.title_vote_weight("merchant"), 2.0, 0.001)


func test_obligations_chancellor_betrayal_and_treasurer_levy() -> void:
	Game.late_game.claim("chancellor", "baron", 0.0)
	var t: Dictionary = Game.treaties.make("pact", "baron", "warlord", {}, Game.clock)
	assert_true(Game.break_treaty("baron", int(t["id"])))
	assert_eq(Game.late_game.holder("chancellor"), "")
	var home: Town = _town("merchant")
	Game.late_game.claim("treasurer", "merchant", 0.0)
	Treasury.pay(home, Treasury.gold(home))
	Game._late_levy("merchant", home, 6)
	assert_eq(Game.late_game.holder("treasurer"), "", "an unpaid levy loses the title")


func test_crisis_roll_waits_for_30_minutes_and_caps() -> void:
	var lg := LateGame.new()
	lg.reset(3)
	assert_eq(lg.roll_crisis(100.0, true), "", "never before start_after_s")
	var fired: int = 0
	var t: float = LateGame.rule("crises", "start_after_s", 1800.0)
	for i: int in 400:
		var k: String = lg.roll_crisis(t, true)
		if k != "":
			lg.start_crisis(k, t, "", "")
			lg.end_crisis()
			fired += 1
		t += 30.0
	assert_eq(fired, int(LateGame.rule("crises", "max_per_match", 2)))
	assert_ne(String(lg.crises_fired[0]["kind"]), String(lg.crises_fired[1]["kind"]), "no repeats")


func test_succession_costs_a_crown_until_settled() -> void:
	Game.crowns.current = {"player": 2, "baron": 9, "warlord": 3, "merchant": 3}
	var c: Dictionary = Game.start_crisis("succession")
	assert_eq(String(c["target"]), "baron")
	assert_eq(Game.late_game.bonus_crowns("baron", Game._late_town_owner()), -1)
	Treasury.add(_town("baron"), 50)
	assert_true(Game.settle_succession("baron"))
	assert_true(Game.late_game.crisis.is_empty())
	assert_eq(Game.late_game.bonus_crowns("baron", Game._late_town_owner()), 0)


func test_revolt_hits_the_largest_town_and_invasion_spawns_a_host() -> void:
	var big: Town = _town("warlord")
	big.population = 40
	var c: Dictionary = Game.start_crisis("revolt")
	assert_eq(String(c["town"]), big.id)
	assert_not_null(Game.army(int(c["army"])))
	Game.late_game.end_crisis()
	Game.crowns.current = {"player": 2, "baron": 3, "warlord": 3, "merchant": 9}
	var inv: Dictionary = Game.start_crisis("invasion")
	assert_eq(String(inv["target"]), "merchant", "the host marches on the crown leader")
	var host: Army = Game.army(int(inv["army"]))
	assert_eq(host.owner, "invaders")
	assert_eq(host.name, "Foreign host")


func test_beaten_invasion_pays_defender_crowns_and_strips_an_absent_marshal() -> void:
	Game.late_game.claim("marshal", "warlord", 0.0)
	var inv: Dictionary = Game.start_crisis("invasion")
	inv["participants"] = {"player": true, "baron": true}
	inv["beaten"] = true
	Game._late_end_crisis()
	assert_eq(int(Game.late_game.defender_crowns.get("player", 0)), 1)
	assert_eq(int(Game.late_game.defender_crowns.get("baron", 0)), 1)
	assert_eq(Game.late_game.holder("marshal"), "", "the Marshal stayed home")


func test_famine_drains_grain() -> void:
	var t: Town = Game.player_town()
	t.stock["grain"] = 200.0
	t.population = 10
	Game.start_crisis("famine")
	Game._late_effects(60.0)
	assert_lt(float(t.stock["grain"]), 200.0)


func test_wonder_alarm_forms_a_coalition_and_biases_attacks() -> void:
	var w: Town = _town("warlord")
	_th3(w)
	Game.start_wonder(w.id, "citadel")
	var p: Dictionary = Game.late_game.project_of("warlord")
	p["stages"] = int(LateGame.rule("wonder_rules", "alarm_stage", 2))
	Game.ai[_town("baron").id] = AiController.new(_town("baron").id, "baron")
	Game.ai[_town("merchant").id] = AiController.new(_town("merchant").id, "merchant")
	Game._late_wonder_alarm()
	assert_eq(String(Game.rivalry.coalition.get("against", "")), "warlord")
	assert_eq(String(Game.rivalry.coalition.get("reason", "")), "wonder")
	assert_gt(Game._late_target_bias("baron", "warlord"), 1.0)
	assert_eq(Game.rivalry.update_coalition(Game.clock + 1.0, "baron", 9, 8, ["baron", "merchant"]), "", "a wonder coalition is not ended by the leader rule")


func test_ai_pursues_its_favourite_wonder_and_title() -> void:
	var m: Town = _town("merchant")
	_th3(m)
	m.plots[0]["building"] = "military"
	m.plots[0]["level"] = 2
	m.plots[0]["burned"] = false
	var c := AiController.new(m.id, "merchant")
	Game.ai[m.id] = c
	Game.clock = LateGame.rule("title_rules", "min_clock_s", 900.0) + 1.0
	Game.crowns.current = {"player": 3, "baron": 3, "warlord": 3, "merchant": 7}
	assert_eq(LateGameAi.act(c, m), "claim:treasurer")
	assert_eq(LateGameAi.act(c, m), "wonder:market_hall")
	assert_string_starts_with(LateGameAi.act(c, m), "give:")


func test_human_like_bot_has_a_late_step_personality() -> void:
	var t: Town = Game.player_town()
	var bot := HumanLikePlayer.new(t.id, Game.PLAYER_TOWN)
	assert_true(LateGameAi.personality_of(bot) in LateGameAi.PERSONALITIES)


func test_realm_panel_text_and_end_screen_lines() -> void:
	var t: Town = Game.player_town()
	_th3(t)
	Game.start_wonder(t.id, "market_hall")
	var lines: PackedStringArray = RealmPanel.wonder_lines("market_hall")
	assert_string_contains(lines[0], "%")
	Game.late_game.built["cathedral"] = t.id
	Game.late_game.built_by["cathedral"] = {"owner": Game.PLAYER_TOWN, "t": 1.0}
	assert_string_contains(RealmPanel.wonder_lines("cathedral")[0], "Built by")
	assert_string_contains(RealmPanel.title_lines("marshal")[0], "Vacant")
	assert_string_contains(RealmPanel.crisis_text(), "No crisis")
	var summary: Dictionary = MatchSummary.build(Game)
	var end_screen: GDScript = load("res://scripts/ui/end_screen.gd")
	assert_string_contains(end_screen.stats_text(summary), "Great Cathedral")
	var panel := RealmPanel.new()
	add_child_autofree(panel)
	panel.refresh()
	assert_gt(panel._body.get_child_count(), 5)


func test_wonder_layer_builds_models() -> void:
	for w: String in LateGame.wonder_ids():
		var m: Node3D = WonderLayer.build_model(w, 0.5, false, Color.RED)
		assert_gt(m.get_child_count(), 2, w)
		m.free()


func test_save_round_trip_keeps_late_game() -> void:
	var t: Town = Game.player_town()
	_th3(t)
	Game.start_wonder(t.id, "cathedral")
	Game.fund_wonder_stage(Game.PLAYER_TOWN)
	Game.late_game.claim("marshal", "baron", 5.0)
	var snap: Dictionary = SaveGame.snapshot(Game)
	Game.new_game(1, "normal")
	assert_eq(SaveGame.restore(Game, snap), "")
	assert_eq(Game.late_game.holder("marshal"), "baron")
	assert_eq(String(Game.late_game.project_of(Game.PLAYER_TOWN)["wonder"]), "cathedral")


func test_old_save_gets_a_fresh_late_game() -> void:
	var snap: Dictionary = SaveGame.snapshot(Game)
	(snap["root"] as Dictionary).erase("late_game")
	Game.late_game.claim("marshal", "baron", 5.0)
	assert_eq(SaveGame.restore(Game, snap, 3), "")
	assert_eq(Game.late_game.holder("marshal"), "", "a version 3 save starts with no titles")
	assert_eq(SaveGame.VERSION, 10)

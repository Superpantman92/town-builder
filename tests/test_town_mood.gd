extends GutTest
## Issue #209: town mood, edicts and realm reputation (TownMood bookkeeping,
## Game wiring, AI edict choices, UI text, save / load).


func before_each() -> void:
	Game.time_limit_min = 0
	Game.new_game(209, "normal")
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


func _home() -> Town:
	return Game.player_town()


func test_edicts_data_has_six_to_eight_edicts() -> void:
	var ids: Array[String] = TownMood.edict_ids()
	assert_between(ids.size(), 6, 8)
	for id: String in ["harvest_tithe", "conscription", "market_charter", "festival", "martial_law", "open_roads"]:
		assert_true(ids.has(id), id)
		assert_ne(String(TownMood.edict_def(id).get("name", "")), "")
	assert_eq(int(TownMood.num("rules", "max_active", 0)), 3)


func test_mood_target_reacts_to_food_market_taxes_and_edicts() -> void:
	var tm := TownMood.new()
	tm.reset()
	var fed: float = float(tm.target("player", {"fed": true}, 0.0)[0])
	var hungry: float = float(tm.target("player", {"hungry": true}, 0.0)[0])
	var market: float = float(tm.target("player", {"fed": true, "market": 1}, 0.0)[0])
	var taxed: float = float(tm.target("player", {"fed": true, "taxes": 2.0}, 0.0)[0])
	assert_lt(hungry, fed)
	assert_gt(market, fed, "a second food from the market lifts mood")
	assert_lt(taxed, fed)
	tm.enact("player", "harvest_tithe", 0.0)
	assert_lt(float(tm.target("player", {"fed": true}, 0.0)[0]), fed)
	var reasons: Array = tm.target("player", {"hungry": true, "taxes": 1.0, "crowd": 0.9, "plague": true}, 0.0)[1]
	assert_eq(String((reasons[0] as Dictionary)["label"]), "Hunger", "biggest factor first")


func test_mood_drifts_toward_target() -> void:
	var tm := TownMood.new()
	tm.reset()
	tm.set_mood("x", 60.0)
	tm.step_town("x", "player", {"hungry": true}, 60.0, 0.0)
	assert_almost_eq(tm.mood("x"), 60.0 - TownMood.num("mood", "drift_per_min", 6.0), 0.01)
	assert_eq(tm.top_reasons("x").size(), mini(3, (tm.factors["x"] as Array).size()))


func test_low_mood_strikes_then_revolts_and_martial_law_stops_it() -> void:
	var tm := TownMood.new()
	tm.reset()
	tm.set_mood("x", 5.0)
	var provoked: Dictionary = {"hungry": true, "plague": true, "famine": true, "burned": 6}
	var strike_after: float = TownMood.num("unrest", "strike_after_s", 60.0)
	var revolt_after: float = TownMood.num("unrest", "revolt_after_s", 120.0)
	assert_eq(tm.step_town("x", "player", provoked, strike_after - 1.0, strike_after - 1.0), "")
	assert_eq(tm.step_town("x", "player", provoked, 1.0, strike_after), "strike")
	assert_eq(tm.step_town("x", "player", provoked, revolt_after - 1.0, strike_after + revolt_after - 1.0), "")
	assert_eq(tm.step_town("x", "player", provoked, 1.0, strike_after + revolt_after), "revolt")
	assert_eq(int(tm.stats["revolts"]), 1)
	assert_eq(tm.mood("x"), TownMood.num("unrest", "after_revolt_mood", 45.0), "a revolt vents the anger")
	var tm2 := TownMood.new()
	tm2.reset()
	tm2.enact("player", "martial_law", 0.0)
	tm2.set_mood("y", 5.0)
	for i: int in 400:
		assert_eq(tm2.step_town("y", "player", {"hungry": true, "plague": true}, 1.0, float(i)), "")
	assert_eq(int(tm2.stats["strikes"]), 0)


func test_production_and_train_multipliers() -> void:
	var tm := TownMood.new()
	tm.reset()
	tm.set_mood("x", 60.0)
	assert_almost_eq(tm.production_mult("x", "player", "grain"), 1.0, 0.001)
	tm.enact("player", "harvest_tithe", 0.0)
	assert_almost_eq(tm.production_mult("x", "player", "grain"), 1.25, 0.001)
	tm.set_mood("x", 90.0)
	assert_gt(tm.production_mult("x", "player", "wood"), 1.0, "content towns work harder")
	assert_gt(tm.train_mult("x", "player"), 1.0)
	tm.enact("player", "conscription", 0.0)
	assert_gt(tm.train_mult("x", "player"), 1.3)
	assert_lt(tm.production_mult("x", "player", "wood"), 1.1)


func test_edict_limit_cooldown_and_min_active() -> void:
	var tm := TownMood.new()
	tm.reset()
	for e: String in ["harvest_tithe", "conscription", "open_roads"]:
		assert_eq(tm.block_reason("player", e, 0.0), "")
		tm.enact("player", e, 0.0)
	assert_string_contains(tm.block_reason("player", "forced_labour", 0.0), "At most 3")
	assert_string_contains(tm.block_reason("player", "open_roads", 10.0), "revoke in")
	assert_eq(tm.block_reason("player", "open_roads", 100.0), "")
	tm.revoke("player", "open_roads", 100.0)
	assert_string_contains(tm.block_reason("player", "open_roads", 110.0), "Cooldown")
	assert_eq(int((tm.stats["enacted"] as Dictionary)["player"]), 3)


func test_festival_costs_gold_lifts_mood_and_expires() -> void:
	var t: Town = _home()
	Treasury.add(t, 100)
	t.stock["grain"] = 200.0
	var gold_before: int = int(t.stock["gold"])
	var mood_before: float = Game.town_mood(t.id)
	assert_true(Game.toggle_edict(Game.PLAYER_TOWN, "festival"))
	assert_eq(int(t.stock["gold"]), gold_before - 15)
	assert_gt(Game.town_mood(t.id), mood_before)
	assert_true(Game.town_life.is_active(Game.PLAYER_TOWN, "festival"))
	Game.clock += 200.0
	Game._life_step(1.0)
	assert_false(Game.town_life.is_active(Game.PLAYER_TOWN, "festival"), "the festival ends")


func test_edict_needs_the_cost() -> void:
	var t: Town = _home()
	Treasury.take(t, int(t.stock["gold"]))
	assert_string_contains(Game.edict_block_reason(Game.PLAYER_TOWN, "festival"), "Needs")
	assert_false(Game.toggle_edict(Game.PLAYER_TOWN, "festival"))


func test_harvest_tithe_raises_grain_production_in_game() -> void:
	var t: Town = _home()
	t.plots[t.plots.size() - 1]["building"] = "farm"
	t.plots[t.plots.size() - 1]["level"] = 1
	Game._life_step(1.0)
	var before: float = float(Economy.production(t)["grain"])
	assert_true(Game.toggle_edict(Game.PLAYER_TOWN, "harvest_tithe"))
	var after: float = float(Economy.production(t)["grain"])
	assert_gt(before, 0.0)
	assert_almost_eq(after / before, 1.25, 0.05)


func test_market_charter_lowers_swap_ratio() -> void:
	var t: Town = _home()
	var before: float = Trade.swap_ratio(t)
	Treasury.add(t, 50)
	assert_true(Game.toggle_edict(Game.PLAYER_TOWN, "market_charter"))
	assert_lt(Trade.swap_ratio(t), before)
	assert_gte(Trade.swap_ratio(t), 1.0)


func test_betrayal_lowers_reputation_and_tyrants_cannot_be_chancellor() -> void:
	var t: Dictionary = Game.treaties.make("pact", "baron", "warlord", {}, Game.clock)
	assert_true(Game.break_treaty("baron", int(t["id"])))
	assert_lt(Game.reputation_of("baron"), 0.0)
	Game.town_life.add_rep("baron", TownMood.num("reputation", "tyrant_at", -40.0) - Game.reputation_of("baron"))
	assert_eq(Game.town_life.standing("baron"), "tyrant")
	assert_eq(Game.title_claim_reason("baron", "chancellor"), "A tyrant cannot be Chancellor")
	assert_eq(Game.title_contest_reason("baron", "chancellor"), "A tyrant cannot be Chancellor")
	assert_eq(Game.town_life.crowns_of("baron"), -1)
	Game.town_life.add_rep("merchant", 80.0)
	assert_eq(Game.town_life.crowns_of("merchant"), 1)


func test_martial_law_costs_a_crown() -> void:
	Game._arc_check_crowns()
	var before: int = Game.crowns_of("warlord")
	assert_true(Game.toggle_edict("warlord", "martial_law"))
	Game._arc_check_crowns()
	assert_eq(Game.crowns_of("warlord"), before - 1)


func test_reputation_moves_diplomacy_judgement() -> void:
	var base: Dictionary = {"personality": "baron", "relation": 0, "ratio": 1.0}
	var just: Dictionary = base.duplicate()
	just["reputation"] = 80.0
	var tyrant: Dictionary = base.duplicate()
	tyrant["reputation"] = -80.0
	var s_just: float = float(DiploJudge.evaluate("pact", {}, just)["score"])
	var s_tyrant: float = float(DiploJudge.evaluate("pact", {}, tyrant)["score"])
	assert_gt(s_just, s_tyrant)
	assert_eq(String(DiploJudge.evaluate("alliance", {}, tyrant)["reason"]), "Distrusts a tyrant")
	Game.town_life.add_rep("warlord", -80.0)
	assert_eq(Game.diplo_context("baron", "warlord", "pact", {})["reputation"], -80.0)


func test_revolt_raises_rebels_at_that_town() -> void:
	var t: Town = _home()
	var armies_before: int = Game.armies.size()
	Game._life_revolt(t)
	assert_gt(Game.armies.size(), armies_before, "rebels take the field")
	assert_eq(String(Game.late_game.crisis.get("town", t.id)), t.id)


func test_ai_picks_festival_when_mood_is_low_and_martial_law_when_striking() -> void:
	var t: Town = null
	for id: String in Game.town_order:
		if (Game.towns[id] as Town).owner == "baron":
			t = Game.towns[id]
	Treasury.add(t, 100)
	t.stock["grain"] = 300.0
	Game.town_life.set_mood(t.id, 30.0)
	assert_eq(EdictAi.think(Game, "baron", "baron"), "festival")
	var w: Town = null
	for id: String in Game.town_order:
		if (Game.towns[id] as Town).owner == "warlord":
			w = Game.towns[id]
	Game.town_life.set_mood(w.id, 10.0)
	Game.town_life.unrest[w.id] = {"state": "strike", "low_s": 0.0, "revolt_s": 0.0}
	assert_eq(EdictAi.think(Game, "warlord", "warlord"), "martial_law")


func test_ai_lords_use_edicts_over_a_match_stretch() -> void:
	Game.ai_enabled = true
	for i: int in 600:
		Game._life_step(1.0)
		Game.clock += 1.0
	var enacted: Dictionary = Game.town_life.stats["enacted"]
	assert_gt(enacted.size(), 0, "AI lords proclaim edicts")


func test_ai_uses_harvest_tithe_when_grain_reserves_are_running_out() -> void:
	var t: Town = _home()
	t.units = {"footman": 30}
	t.stock["grain"] = 1000.0
	assert_eq(EdictAi.think(Game, t.owner, "player"), "")
	t.stock["grain"] = 1.0
	assert_eq(EdictAi.think(Game, t.owner, "player"), "harvest_tithe")


func test_human_like_player_uses_one_action_to_proclaim_a_festival() -> void:
	var bot := HumanLikePlayer.new(Game.PLAYER_TOWN, Game.PLAYER_TOWN)
	Game.ai[Game.PLAYER_TOWN] = bot
	Game.clock = TownMood.num("ai", "first_think_s", 60.0)
	var t: Town = _home()
	Treasury.add(t, 100)
	t.stock["grain"] = 200.0
	Game.town_life.set_mood(t.id, 30.0)
	Game._life_ai_step()
	assert_false(Game.town_life.is_active(bot.owner, "festival"), "the AI lord scheduler leaves the bot's edicts to it")
	bot.tokens = 0.0
	bot.think()
	assert_false(Game.town_life.is_active(bot.owner, "festival"))
	bot.tokens = 1.0
	bot.think()
	assert_true(Game.town_life.is_active(bot.owner, "festival"))
	assert_eq(bot.actions_by_kind.get("edict"), 1)
	assert_eq(bot.tokens, 0.0)


func test_save_load_keeps_edicts_moods_and_reputation() -> void:
	var t: Town = _home()
	assert_true(Game.toggle_edict(Game.PLAYER_TOWN, "open_roads"))
	Game.town_life.set_mood(t.id, 33.0)
	Game.town_life.add_rep("baron", -25.0)
	Game.town_life.unrest[t.id] = {"state": "strike", "low_s": 60.0, "revolt_s": 3.0}
	Game.town_life.next_think["baron"] = 45.0
	var snap: Dictionary = bytes_to_var(var_to_bytes(SaveGame.snapshot(Game)))
	Game.new_game(1, "normal")
	assert_eq(SaveGame.restore(Game, snap), "")
	assert_true(Game.town_life.is_active(Game.PLAYER_TOWN, "open_roads"))
	assert_gt(Game.town_life.cooldown_left(Game.PLAYER_TOWN, "open_roads", Game.clock), 0.0)
	assert_almost_eq(Game.town_mood(t.id), 33.0, 0.01)
	assert_almost_eq(Game.reputation_of("baron"), -25.0, 0.01)
	assert_eq(Game.town_life.unrest[t.id]["revolt_s"], 3.0)
	assert_eq(Game.town_life.next_think["baron"], 45.0)
	assert_almost_eq(float(Game.player_town().life_mult["wood"]), Game.town_life.production_mult(t.id, Game.PLAYER_TOWN, "wood"), 0.001)


func test_old_save_gets_a_fresh_town_mood() -> void:
	var snap: Dictionary = SaveGame.snapshot(Game)
	(snap["root"] as Dictionary).erase("town_life")
	(snap["root"] as Dictionary).erase("_life_acc")
	Game.town_life.enact(Game.PLAYER_TOWN, "open_roads", 0.0)
	Game._life_acc = 0.75
	assert_eq(SaveGame.restore(Game, snap, 6), "")
	assert_false(Game.town_life.is_active(Game.PLAYER_TOWN, "open_roads"), "a version 6 save starts with no edicts")
	assert_eq(Game.town_mood(Game.PLAYER_TOWN), TownMood.num("mood", "start", 60.0))
	assert_eq(Game.reputation_of(Game.PLAYER_TOWN), 0.0)
	assert_eq(Game._life_acc, 0.0)
	assert_eq(SaveGame.VERSION, 10)


func test_mood_line_and_panel_text() -> void:
	var t: Town = _home()
	Game._life_step(1.0)
	assert_string_contains(EdictsPanel.mood_line(t.id), "Mood ")
	assert_string_contains(EdictsPanel.edict_line(Game.PLAYER_TOWN, "festival"), "Festival")
	assert_string_contains(InfoText.describe({"kind": "own_town", "site": t.id}), "Mood ")
	var panel := EdictsPanel.new()
	add_child_autofree(panel)
	panel.refresh()
	assert_gt(panel._body.get_child_count(), 10)

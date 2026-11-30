extends GutTest
## Issue #219 Diplomacy 3: peace with terms, vassalage, marriages, hostages,
## inheritance claims, the Diplomacy panel and save / load.


func before_each() -> void:
	MapGen.set_forts_enabled(true)
	Game.new_game(11, "normal", 3)
	Game.ai_enabled = false
	Game.arc_enabled = true
	Game.paused = true
	Game._arc_reset()


func after_each() -> void:
	MapGen.set_forts_enabled(false)
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.paused = false


func _war(a: String, b: String, g: float = 3.0) -> void:
	Game.rivalry.hurt_by(a, b, g)
	Game.rivalry.hurt_by(b, a, g)


func _army(owner_town: String, units: Dictionary) -> Army:
	var t: Town = Game.town(owner_town)
	Game.allow_loose_units = true
	t.units = units.duplicate()
	var a: Army = Game.create_army(owner_town, units)
	Game.allow_loose_units = false
	return a


# --- pure judgement -------------------------------------------------------------

func test_war_score_follows_power_towns_and_crowns() -> void:
	var even: float = Accords.war_score({"ratio": 1.0})
	var ahead: float = Accords.war_score({"ratio": 2.0, "towns": 1, "crowns": 2})
	var behind: float = Accords.war_score({"ratio": 0.5, "towns": -1, "crowns": -2})
	assert_almost_eq(even, 0.0, 0.001)
	assert_gt(ahead, 0.5)
	assert_lt(behind, -0.5)
	assert_almost_eq(ahead, -behind, 0.05, "the score is roughly symmetric")


func test_a_losing_lord_accepts_peace_and_a_winner_wants_terms() -> void:
	var loser: Dictionary = Accords.evaluate_peace({}, {"me": "baron", "personality": "baron", "war_score": -0.6})
	var winner: Dictionary = Accords.evaluate_peace({}, {"me": "warlord", "personality": "warlord", "war_score": 0.6})
	assert_true(loser["accept"], "a beaten Baron takes plain peace")
	assert_false(winner["accept"], "a winning Warlord wants more than plain peace")
	var paid: Dictionary = Accords.evaluate_peace({"gold_per_min": 12, "payer": "player", "payee": "warlord",
		"cede": "fort_east", "cede_from": "player", "hostage_from": "player"},
		{"me": "warlord", "personality": "warlord", "greed": 1.2, "war_score": 0.6})
	assert_gt(float(paid["score"]), float(winner["score"]), "tribute, a fort and a hostage sweeten it")


func test_peace_counter_asks_for_tribute_from_the_proposer() -> void:
	var v: Dictionary = Accords.evaluate_peace({}, {"me": "merchant", "personality": "merchant", "greed": 1.5, "war_score": 0.3})
	assert_false(v["accept"])
	var c: Dictionary = v["counter"]
	assert_eq(String(c.get("kind", "")), "peace")
	assert_eq(String((c["terms"] as Dictionary).get("payer", "")), "from")
	assert_gt(int((c["terms"] as Dictionary).get("gold_per_min", 0)), 0)


func test_reputation_and_personality_shape_peace() -> void:
	var tyrant: Dictionary = Accords.evaluate_peace({}, {"me": "baron", "personality": "baron", "reputation": -80.0})
	var just: Dictionary = Accords.evaluate_peace({}, {"me": "baron", "personality": "baron", "reputation": 80.0})
	assert_gt(float(just["score"]), float(tyrant["score"]))
	var baron: float = float(Accords.evaluate_peace({}, {"me": "baron", "personality": "baron"})["score"])
	var warlord: float = float(Accords.evaluate_peace({}, {"me": "warlord", "personality": "warlord"})["score"])
	assert_gt(baron, warlord, "the Baron likes peace more than the Warlord")


func test_rebellion_needs_a_weak_or_hated_liege() -> void:
	assert_false(Accords.should_rebel("warlord", 0.3, 0.0, 0.0), "too weak to rebel against a respected liege")
	assert_true(Accords.should_rebel("warlord", 1.2, 0.0, 0.0), "rebels when as strong as the liege")
	assert_true(Accords.should_rebel("baron", 0.3, -60.0, 0.0), "rebels against a hated liege")
	assert_false(Accords.should_rebel("baron", 1.2, 0.0, 0.99), "the roll can still say no")


# --- peace treaties in the game ---------------------------------------------------

func test_peace_needs_a_war_and_ends_it_with_terms() -> void:
	assert_true(Game.treaty_block_reason("baron", "warlord", "peace").begins_with("Not at war"))
	_war("baron", "warlord")
	var fort: String = ""
	for id: String in Game.forts:
		fort = id
		break
	Game.forts[fort].owner = "warlord"
	Game.town("warlord").stock["gold"] = 1000
	Game.declare_embargo("baron", "warlord")
	var terms: Dictionary = {"gold_per_min": 5, "payer": "warlord", "payee": "baron", "cede": fort,
		"cede_from": "warlord", "lift_by": "baron", "hostage_from": "warlord"}
	assert_eq(Game.treaty_block_reason("warlord", "baron", "peace", terms), "")
	var t: Dictionary = Game._begin_treaty("peace", "warlord", "baron", terms)
	assert_true(Game.at_peace("baron", "warlord"))
	assert_eq(Game.forts[fort].owner, "baron", "the fort is ceded")
	assert_true(Game.trade_roads.embargo("baron", "warlord").is_empty(), "the embargo is lifted")
	assert_eq(Game.accords.hostages_of_treaty(int(t["id"])).size(), 1, "a hostage guarantees the peace")
	assert_true(Game.accords.guarded("warlord", "baron"))
	var gold: int = Treasury.gold(Game.town("baron"))
	Game.paused = false
	for i: int in 120:
		Game._diplo_step(0.5)
	assert_gt(Treasury.gold(Game.town("baron")), gold, "tribute flows to the payee")
	assert_eq(int(Game.accords.stats["peace_deals"]), 1)
	assert_true(Game.chronicle.stats["by_kind"].has("peace_signed"))


func test_breaking_a_peace_costs_a_lot_of_reputation_and_the_hostage() -> void:
	_war("baron", "warlord")
	var t: Dictionary = Game._begin_treaty("peace", "warlord", "baron", {"hostage_from": "warlord"})
	var rep_before: float = Game.town_life.rep("warlord")
	var rel_merchant: int = Game.diplomacy.relation("warlord", "merchant")
	assert_true(Game.break_treaty("warlord", int(t["id"])))
	var pact_cost: float = -TownMood.num("reputation", "betrayal", 0.0)
	assert_lte(Game.town_life.rep("warlord"), rep_before - pact_cost * 2.0 + 0.01, "a peace costs double a betrayal")
	assert_lt(Game.diplomacy.relation("warlord", "merchant"), rel_merchant + int(Treaties.sub("betrayal", "relation_others", -25)),
		"every lord trusts the breaker less than after a plain betrayal")
	assert_eq(Game.accords.hostages.size(), 0, "the hostage is executed or released")
	var fates: int = int(Game.accords.stats.get("executed", 0)) + int(Game.accords.stats.get("released", 0))
	assert_eq(fates, 1)
	assert_eq(int(Game.accords.stats["peace_breaks"]), 1)


func test_player_judges_a_forfeit_hostage() -> void:
	_war("player", "warlord")
	var t: Dictionary = Game._begin_treaty("peace", "warlord", "player", {"hostage_from": "warlord"})
	Game.break_treaty("warlord", int(t["id"]))
	var held: Array[Dictionary] = Game.accords.held_by("player")
	assert_eq(held.size(), 1, "the player keeps the forfeit hostage to judge")
	assert_eq(int(held[0]["treaty_id"]), -1)
	assert_true(Game.execute_hostage("player", int(held[0]["id"])))
	assert_eq(int(Game.accords.stats["executed"]), 1)
	assert_true(Game.chronicle.stats["by_kind"].has("hostage_executed"))


func test_executing_a_hostage_under_a_live_peace_breaks_it() -> void:
	_war("player", "merchant")
	var t: Dictionary = Game._begin_treaty("peace", "merchant", "player", {"hostage_from": "merchant"})
	var h: Dictionary = Game.accords.held_by("player")[0]
	assert_true(Game.execute_hostage("player", int(h["id"])))
	assert_true(Game.treaties.treaty(int(t["id"])).is_empty(), "the peace is broken")
	assert_eq(Game.treaties.betrayals_by("player"), 1)


func test_releasing_a_hostage_is_a_chronicle_moment() -> void:
	_war("player", "baron")
	Game._begin_treaty("peace", "baron", "player", {"hostage_from": "baron"})
	var h: Dictionary = Game.accords.held_by("player")[0]
	var rep: float = Game.town_life.rep("player")
	assert_true(Game.release_hostage("player", int(h["id"])))
	assert_gt(Game.town_life.rep("player"), rep)
	assert_true(Game.chronicle.stats["by_kind"].has("hostage_released"))


func test_ai_offers_peace_with_terms_to_the_player_as_a_card() -> void:
	_war("player", "baron", 2.0)
	for a: Army in Game.armies_of("baron"):
		Game._remove_army(a)
	Game.town("baron").units = {}
	Game.town("player").units = {"footman": 30, "bowman": 20}
	Game.town("baron").stock["gold"] = 500
	Game.clock = 400.0
	Game.treaties.next_player_proposal = 0.0
	Game._ai_peace("baron")
	var cards: Array = Game.treaties.pending.filter(func(p: Dictionary) -> bool: return String(p["kind"]) == "peace")
	assert_eq(cards.size(), 1, "the losing Baron sues for peace")
	var terms: Dictionary = (cards[0] as Dictionary)["terms"]
	assert_eq(String(terms.get("payer", "")), "baron", "the loser offers tribute")
	var r: Dictionary = Game.answer_proposal(int((cards[0] as Dictionary)["id"]), "accept")
	assert_true(bool(r["ok"]), String(r["text"]))
	assert_true(Game.at_peace("player", "baron"))


func test_peace_does_not_count_toward_the_pact_cap() -> void:
	Game.treaties.make("pact", "baron", "merchant", {}, Game.clock)
	_war("baron", "warlord")
	assert_eq(Game.treaty_block_reason("baron", "warlord", "pact"), "Peace treaties full (1/1)")
	assert_eq(Game.treaty_block_reason("baron", "warlord", "peace"), "")


# --- vassals ------------------------------------------------------------------------

func test_vassal_pays_tribute_is_shielded_and_joins_its_liege_wars() -> void:
	Game.swear_fealty("merchant", "warlord", "Goldmere")
	assert_true(Game.accords.is_vassal("merchant"))
	assert_true(Game.at_peace("merchant", "warlord"), "liege and vassal do not fight")
	assert_true(Game.at_peace("baron", "merchant"), "others may not attack a vassal")
	assert_ne(Game.peace_block_reason("baron", "merchant"), "")
	_war("warlord", "baron")
	assert_false(Game.at_peace("baron", "merchant"), "the liege's enemies may")
	assert_gt(Game.ai_target_bias("merchant", "baron"), Game.ai_target_bias("merchant", "player") * 1.2,
		"the vassal leans into its liege's war")
	assert_false(Game.at_peace("merchant", "neutral"), "neutral forts stay open")
	Game.town("merchant").stock["gold"] = 100
	var g: int = Treasury.gold(Game.town("warlord"))
	Game.paused = false
	for i: int in 120:
		Game._accords_step(0.5)
	assert_gt(Treasury.gold(Game.town("warlord")), g, "tribute flows to the liege")
	assert_eq(Game.accords_crowns("warlord"), 1, "a vassal adds a crown to its liege")


func test_last_town_capture_becomes_fealty_when_the_victor_accepts() -> void:
	var w: Town = Game.town("merchant")
	Game.accords.rng.seed = 1
	# Baron accepts fealty with 85%; find a roll that accepts.
	var spared: bool = false
	for i: int in 10:
		if Game._accords_spare(w, "merchant", "baron"):
			spared = true
			break
	assert_true(spared)
	assert_eq(Game.accords.liege_of("merchant"), "baron")
	assert_eq(w.owner, "merchant", "the beaten lord keeps its last town")
	assert_eq(int(Game.accords.stats["spared"]), 1)
	assert_true(Game.chronicle.stats["by_kind"].has("fealty"))
	assert_false(Game._accords_spare(w, "merchant", "baron"), "a vassal is not spared twice in a row")


func test_player_never_spares_but_can_kneel() -> void:
	assert_false(Game._accords_spare(Game.town("merchant"), "merchant", "player"), "the player takes the town")
	var kneel: bool = false
	for i: int in 10:
		if Game._accords_spare(Game.town("player"), "player", "baron"):
			kneel = true
			break
	assert_true(kneel, "the player's last town is spared as a vassal")
	assert_eq(Game.accords.liege_of("player"), "baron")


func test_vassals_do_not_count_as_standing_lords() -> void:
	Game.time_limit_min = 0
	for o: String in ["merchant", "player"]:
		Game.swear_fealty(o, "baron")
	Game.town("warlord").owner = "baron"
	Game._arc_check_crowns()
	assert_true(Game.match_over)
	assert_eq(Game.match_winner, "baron", "the liege of every standing lord wins")


func test_player_path_to_independence() -> void:
	Game.swear_fealty("player", "warlord")
	assert_ne(Game.independence_block_reason("player", "buy"), "", "the liege refuses at first")
	Game.clock += Accords.sec("vassal", "buyout_min_s", 180.0) + 1.0
	Game.town("player").stock["gold"] = 0
	assert_true(Game.independence_block_reason("player", "buy").begins_with("Needs"))
	Game.town("player").stock["gold"] = 1000
	assert_true(Game.buy_independence("player"))
	assert_false(Game.accords.is_vassal("player"))
	assert_eq(Treasury.gold(Game.town("player")), 1000 - int(Accords.sec("vassal", "buyout_gold", 400)))


func test_rebellion_frees_the_vassal_with_a_grudge() -> void:
	Game.swear_fealty("player", "warlord")
	Game.town("warlord").units = {}
	Game.town("player").units = {"footman": 20}
	assert_eq(Game.independence_block_reason("player", "rebel"), "")
	assert_true(Game.declare_independence("player"))
	assert_false(Game.accords.is_vassal("player"))
	assert_gt(Game.rivalry.grudge("warlord", "player"), 1.0)
	assert_eq(int(Game.accords.stats["rebellions"]), 1)


func test_ai_vassal_rebels_against_a_weak_liege() -> void:
	Game.ai_enabled = true
	Game.swear_fealty("warlord", "baron")
	Game.town("baron").units = {}
	Game.town("warlord").units = {"footman": 30}
	Game.clock = 2000.0
	Game.accords.vassals["warlord"]["since"] = 0.0
	for i: int in 40:
		Game.accords.next_rebel["warlord"] = 0.0
		Game._accords_step(0.1)
		if not Game.accords.is_vassal("warlord"):
			break
	assert_false(Game.accords.is_vassal("warlord"), "the Warlord throws off a toothless Baron")


func test_demand_fealty_of_a_beaten_lord() -> void:
	_war("baron", "merchant", 4.0)
	Game.town("merchant").units = {}
	Game.town("baron").units = {"footman": 40, "bowman": 20}
	for id: String in Game.forts:
		Game.forts[id].owner = "baron"
	assert_eq(Game.fealty_block_reason("baron", "merchant"), "")
	var r: Dictionary = Game.demand_fealty("baron", "merchant")
	assert_true(bool(r["accepted"]), String(r["reason"]))
	assert_eq(Game.accords.liege_of("merchant"), "baron")


func test_fealty_demand_to_the_player_is_a_card() -> void:
	_war("baron", "player", 4.0)
	Game.town("player").units = {}
	Game.town("baron").units = {"footman": 40, "bowman": 20}
	for id: String in Game.forts:
		Game.forts[id].owner = "baron"
	var r: Dictionary = Game.demand_fealty("baron", "player")
	assert_true(r.has("pending"))
	var res: Dictionary = Game.answer_proposal(int((r["pending"] as Dictionary)["id"]), "accept")
	assert_true(bool(res["ok"]), String(res["text"]))
	assert_eq(Game.accords.liege_of("player"), "baron")


# --- marriages and inheritance -----------------------------------------------------------

func test_marriage_needs_good_relations_and_adds_a_crown() -> void:
	assert_true(Game.treaty_block_reason("baron", "merchant", "marriage").begins_with("Needs relation"))
	Game.diplomacy.change("baron", "merchant", 40)
	assert_eq(Game.treaty_block_reason("baron", "merchant", "marriage"), "")
	var v: Dictionary = Game.judge_proposal("merchant", "baron", "marriage", {})
	assert_true(v["accept"], "the Baron likes a good match: %s" % String(v["reason"]))
	Game._begin_treaty("marriage", "merchant", "baron", {})
	assert_eq(Game.accords.spouse_of("baron"), "merchant")
	assert_true(Game.at_peace("baron", "merchant"))
	assert_eq(Game.accords_crowns("baron"), 1)
	assert_ne(Game.treaty_block_reason("baron", "warlord", "marriage"), "", "one marriage at a time")
	assert_true(Game.chronicle.stats["by_kind"].has("marriage"))


func test_marriage_gives_an_inheritance_claim_when_a_spouse_falls() -> void:
	Game.diplomacy.change("baron", "merchant", 40)
	Game._begin_treaty("marriage", "merchant", "baron", {})
	var fort: String = ""
	for id: String in Game.forts:
		fort = id
		break
	Game.forts[fort].owner = "merchant"
	# The warlord takes the merchant's last town.
	Game.accords.kneels["merchant"] = 99
	Game.town("merchant").owner = "warlord"
	Game._accords_captured("merchant", "merchant", "warlord")
	assert_eq(Game.forts[fort].owner, "baron", "the spouse inherits the forts")
	assert_eq(Game.accords.claims_of("baron").size(), 1, "and a claim on the lost town")
	assert_gt(Game.ai_target_bias("baron", "warlord"), 1.0)
	assert_eq(int(Game.accords.stats["inheritances"]), 1)
	# The claim is settled when the Baron takes the town.
	Game.town("merchant").owner = "baron"
	Game._accords_captured("merchant", "warlord", "baron")
	assert_eq(Game.accords.claims_of("baron").size(), 0)
	assert_eq(int(Game.accords.stats["claims_won"]), 1)


func test_ai_arranges_marriages_by_personality() -> void:
	Game.diplomacy.change("baron", "merchant", 60)
	Game.clock = 1000.0
	var married: bool = false
	for i: int in 10:
		Game._ai_marriage("baron")
		if not Game.accords.marriage_of("baron").is_empty():
			married = true
			break
	assert_true(married, "the Baron arranges a marriage with a friend")


# --- save / load, UI, live match ------------------------------------------------------------

func test_save_and_load_keep_vassals_marriages_and_hostages() -> void:
	Game.swear_fealty("merchant", "warlord")
	_war("baron", "player")
	Game._begin_treaty("peace", "baron", "player", {"hostage_from": "baron"})
	Game.diplomacy.change("baron", "warlord", 40)
	Game.accords.add_claim("baron", "merchant", "merchant")
	var snap: Dictionary = SaveGame.snapshot(Game)
	Game.new_game(5, "normal", 3)
	assert_false(Game.accords.is_vassal("merchant"))
	assert_eq(SaveGame.restore(Game, snap), "")
	assert_eq(Game.accords.liege_of("merchant"), "warlord")
	assert_eq(Game.accords.held_by("player").size(), 1)
	assert_eq(Game.accords.claims_of("baron").size(), 1)


func test_old_save_gets_fresh_accords() -> void:
	var snap: Dictionary = SaveGame.snapshot(Game)
	(snap["root"] as Dictionary).erase("accords")
	Game.swear_fealty("merchant", "warlord")
	assert_eq(SaveGame.restore(Game, snap, 9), "")
	assert_false(Game.accords.is_vassal("merchant"), "a version 9 save starts with no vassals")
	assert_eq(SaveGame.VERSION, 10)


func test_diplomacy_panel_has_terms_builder_and_vassal_list() -> void:
	var panel: Control = load("res://scripts/ui/diplomacy_panel.gd").new()
	add_child_autofree(panel)
	assert_not_null(panel.find_child("Peace_warlord", true, false), "a peace terms builder per lord")
	assert_not_null(panel.find_child("Vassals", true, false), "a vassal list")
	_war("player", "warlord")
	Game.swear_fealty("merchant", "warlord")
	panel.refresh()
	var list: Label = panel.find_child("VassalList", true, false)
	assert_string_contains(list.text, "Merchant")
	var terms: Dictionary = panel.peace_terms_for("warlord")
	assert_true(terms.is_empty() or terms.has("gold_per_min") or terms.has("hostage_from") or terms.has("cede"))


func test_live_ai_match_uses_diplomacy3_without_errors() -> void:
	Game.new_game(21, "normal", 3)
	Game.ai_enabled = true
	Game.arc_enabled = true
	Game.paused = false
	Game._arc_reset()
	var t: float = 0.0
	while t < 1500.0 and not Game.match_over:
		Game.step(1.0)
		t += 1.0
	assert_true(Game.accords.stats.has("peace_terms"))
	for v: String in Game.accords.vassals:
		assert_gt(Game.towns_held(v), 0, "vassals hold their town")


# --- the human-like bot, replays and the harness -------------------------------------

func _bot() -> HumanLikePlayer:
	var bot := HumanLikePlayer.new(Game.PLAYER_TOWN, Game.PLAYER_TOWN)
	Game.ai[Game.PLAYER_TOWN] = bot
	return bot


func test_bot_sues_for_peace_when_losing() -> void:
	var bot: HumanLikePlayer = _bot()
	_war("player", "warlord", 4.0)
	Game.town("player").units = {}
	Game.town("player").stock["gold"] = 1000
	Game.town("warlord").units = {"footman": 40, "bowman": 20}
	assert_lt(Game.war_score("player", "warlord"), -0.3)
	bot._peace()
	assert_eq(int(bot.stats.get("peace_tries", 0)), 1, "the losing bot offers peace")
	assert_eq(Game.at_peace("player", "warlord"), int(bot.stats.get("peace_deals", 0)) == 1)


func test_bot_keeps_marching_when_winning() -> void:
	var bot: HumanLikePlayer = _bot()
	_war("player", "warlord", 4.0)
	Game.town("warlord").units = {"footman": 5}
	Game.town("player").units = {"footman": 12}
	assert_gt(Game.war_score("player", "warlord"), -0.3)
	bot._peace()
	assert_eq(int(bot.stats.get("peace_tries", 0)), 0)


func test_bot_demands_fealty_from_a_beaten_lord() -> void:
	var bot: HumanLikePlayer = _bot()
	_war("player", "merchant", 4.0)
	Game.town("merchant").units = {}
	Game.town("player").units = {"footman": 40, "bowman": 20}
	for id: String in Game.forts:
		Game.forts[id].owner = "player"
	assert_eq(bot._peace(), "fealty:merchant")
	assert_eq(Game.accords.liege_of("merchant"), "player")
	assert_eq(int(bot.stats["vassals_won"]), 1)
	assert_eq(bot._peace(), "", "one demand per match")


func test_bot_buys_its_freedom_as_a_vassal() -> void:
	var bot: HumanLikePlayer = _bot()
	Game.swear_fealty("player", "warlord")
	Game.clock += Accords.sec("vassal", "buyout_min_s", 180.0) + 1.0
	Game.town("player").stock["gold"] = 1000
	assert_eq(bot._accords(), "bought_freedom")
	assert_false(Game.accords.is_vassal("player"))
	assert_eq(int(bot.stats["independence"]), 1)


func test_bot_releases_a_hostage_it_has_held_a_while() -> void:
	var bot: HumanLikePlayer = _bot()
	_war("player", "warlord")
	Game._begin_treaty("peace", "warlord", "player", {"hostage_from": "warlord"})
	assert_eq(Game.accords.held_by("player").size(), 1)
	bot._next_peace_try = 1.0e9
	bot._next_marriage_try = 1.0e9
	assert_eq(bot._accords(), "", "kept at first")
	Game.clock += bot._num("hostage_keep_s", 300.0) + 1.0
	assert_eq(bot._accords(), "released")
	assert_eq(Game.accords.held_by("player").size(), 0)
	assert_true(Game.chronicle.stats["by_kind"].has("hostage_released"))


func test_bot_arranges_a_marriage_with_its_best_friend() -> void:
	var bot: HumanLikePlayer = _bot()
	Game.diplomacy.change("player", "baron", 60)
	var out: String = bot._marriage()
	assert_true(out.ends_with(":baron"), out)
	assert_eq(int(bot.stats["marriage_tries"]), 1)
	if out.begins_with("marriage"):
		assert_eq(Game.accords.spouse_of("player"), "baron")


func test_new_player_commands_are_recorded_for_replays() -> void:
	Game.recorder = Replay.new()
	Game.swear_fealty("player", "warlord")
	Game.clock += Accords.sec("vassal", "buyout_min_s", 180.0) + 1.0
	Game.town("player").stock["gold"] = 1000
	assert_true(Game.buy_independence("player"))
	_war("player", "warlord")
	Game._begin_treaty("peace", "warlord", "player", {"hostage_from": "warlord"})
	var h: Dictionary = Game.accords.held_by("player")[0]
	assert_true(Game.release_hostage("player", int(h["id"])))
	var cmds: Array[String] = []
	for c: Dictionary in Game.recorder.commands:
		cmds.append(String(c["cmd"]))
	assert_has(cmds, "buy_independence")
	assert_has(cmds, "release_hostage")


func test_harness_line_sums_accords_and_eliminations() -> void:
	var runs: Array = [
		{"summary": {"winner": "baron", "eliminated_owners": ["merchant"],
			"accords": {"peace_deals": 2, "vassals": 1, "marriages": 1, "peace_terms": {"tribute": 2, "hostage": 1}}}},
		{"summary": {"winner": "", "eliminated_owners": [],
			"accords": {"peace_deals": 1, "rebellions": 1, "peace_terms": {"tribute": 1}}}},
	]
	var line: String = PlaytestRunner.accords_line(runs)
	assert_string_contains(line, "deals 3")
	assert_string_contains(line, "\"tribute\":3")
	assert_string_contains(line, "rebellions 1")
	assert_string_contains(line, "Eliminations 1 (0.50 per match), decisive matches 1/2")

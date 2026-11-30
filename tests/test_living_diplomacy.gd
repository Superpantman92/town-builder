extends GutTest
## Issue #173: proposals, AI judgement, treaty effects, betrayal, AI-sent
## proposals to the player, lord messages and save / load with treaties.


func before_each() -> void:
	Game.new_game(11, "normal", 3)
	Game.ai_enabled = false
	Game.arc_enabled = true
	Game.paused = true
	Game._arc_reset()


func after_each() -> void:
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.paused = false


func _run(seconds: float, dt: float = 0.5) -> void:
	var t: float = 0.0
	while t < seconds and not Game.match_over:
		Game.step(dt)
		t += dt


# --- judgement --------------------------------------------------------------

func test_judge_fears_a_stronger_proposer_and_scorns_a_weak_one() -> void:
	var strong: Dictionary = DiploJudge.evaluate("pact", {}, {"personality": "baron", "ratio": 2.0})
	var weak: Dictionary = DiploJudge.evaluate("pact", {}, {"personality": "warlord", "ratio": 0.4})
	assert_true(strong["accept"], "Baron accepts a pact from a much stronger lord")
	assert_false(weak["accept"], "Warlord laughs off a weak lord's pact")
	assert_gt(float(strong["score"]), float(weak["score"]))


func test_judge_never_helps_the_leader_near_victory() -> void:
	var v: Dictionary = DiploJudge.evaluate("pact", {}, {"personality": "baron", "ratio": 3.0, "from_near_victory": true})
	assert_false(v["accept"])
	assert_eq(String(v["reason"]), "You are too close to the crown")


func test_judge_grudges_and_betrayals_lower_the_score() -> void:
	var base: Dictionary = DiploJudge.evaluate("alliance", {}, {"personality": "merchant", "ratio": 1.0, "relation": 40})
	var grudge: Dictionary = DiploJudge.evaluate("alliance", {}, {"personality": "merchant", "ratio": 1.0, "relation": 40, "grudge": 4.0})
	var oath: Dictionary = DiploJudge.evaluate("alliance", {}, {"personality": "merchant", "ratio": 1.0, "relation": 40, "betrayed_me": 1})
	assert_lt(float(grudge["score"]), float(base["score"]))
	assert_lt(float(oath["score"]), float(base["score"]))
	assert_eq(String(oath["reason"]), "Does not trust an oathbreaker")


func test_personalities_differ_merchant_mercenary_warlord_greedy() -> void:
	var trade: Dictionary = {"personality": "merchant", "trade_gain": 0.3}
	assert_true(DiploJudge.evaluate("trade_deal", {}, trade)["accept"], "Merchant likes a good trade")
	trade["personality"] = "warlord"
	assert_false(DiploJudge.evaluate("trade_deal", {}, trade)["accept"], "Warlord does not care for trade")
	var gold: Dictionary = {"personality": "warlord", "gold_in": 3.0}
	assert_true(DiploJudge.evaluate("tribute", {}, gold)["accept"], "Warlord takes tribute")


func test_close_misses_get_a_counter_offer() -> void:
	var v: Dictionary = DiploJudge.evaluate("pact", {}, {"personality": "warlord", "ratio": 1.0})
	assert_false(v["accept"])
	assert_eq(String((v["counter"] as Dictionary).get("kind", "")), "tribute", "asks for tribute instead")


func test_honourable_baron_never_betrays_warlord_can() -> void:
	assert_false(DiploJudge.should_betray("baron", "pact", 5.0, 0.0))
	assert_true(DiploJudge.should_betray("warlord", "pact", 1.4, 0.0))
	assert_false(DiploJudge.should_betray("warlord", "pact", 1.0, 0.0), "only when much stronger")
	assert_false(DiploJudge.should_betray("warlord", "trade_deal", 2.0, 0.0), "breaking a trade deal does not open a front")
	assert_false(DiploJudge.should_betray("merchant", "pact", 2.0, 0.03), "Merchant has a lower appetite for betrayal")


func test_joint_attack_prefers_a_crown_threat_and_limits_accumulated_grievances() -> void:
	var ctx: Dictionary = {"personality": "warlord", "target_is_leader": true, "target_grudge": 40.0, "goodwill": 10.0}
	var ordinary: Dictionary = DiploJudge.evaluate("joint_attack", {}, ctx)
	assert_lt(float(ordinary["score"]), Treaties.num("propose_desire_at"), "old grudges alone do not drive repeated offers")
	ctx["target_near_victory"] = true
	var threat: Dictionary = DiploJudge.evaluate("joint_attack", {}, ctx)
	assert_gt(float(threat["score"]), Treaties.num("propose_desire_at"), "near-victory targets can draw a joint attack")


# --- treaty effects ---------------------------------------------------------

func _force(kind: String, a: String, b: String, terms: Dictionary = {}) -> Dictionary:
	var t: Dictionary = terms if not terms.is_empty() else Game.default_terms(kind, a, b)
	return Game._begin_treaty(kind, a, b, t)


func test_pact_blocks_attacks_both_ways() -> void:
	_force("pact", "player", "baron")
	var pt: Town = Game.player_town()
	pt.units["footman"] = 10
	var a: Army = Game.create_army("player", {"footman": 10})
	assert_string_contains(Game.order_block_reason(a.id, Army.Order.RAID, "baron"), "Non-aggression pact")
	assert_true(Game.at_peace("baron", "player"))
	var c := AiController.new("baron", "baron")
	for r: Dictionary in c.rank_targets(Game.town("baron"), {"footman": 30}):
		assert_ne(Game.site(String(r["id"])).owner, "player", "AI skips its pact partner")


func test_peace_partners_are_capped_so_the_map_stays_open() -> void:
	_force("pact", "player", "baron")
	assert_string_contains(Game.treaty_block_reason("player", "warlord", "pact"), "Peace treaties full")
	assert_ne(Game.treaty_block_reason("warlord", "merchant", "pact"), "Peace treaties full (1/1)")


func test_tribute_flows_every_minute() -> void:
	var payer: Town = Game.player_town()
	var payee: Town = Game.town("warlord")
	Treasury.add(payer, 50)
	var g0: int = Treasury.gold(payee)
	var p0: int = Treasury.gold(payer)
	_force("tribute", "player", "warlord", {"payer": "player", "payee": "warlord", "gold_per_min": 6})
	Game.ai_enabled = false
	var t: float = 0.0
	while t < 60.0:
		Game._diplo_step(0.5)
		Game.clock += 0.5
		t += 0.5
	assert_eq(Treasury.gold(payee) - g0, 6, "6 gold reached the Warlord")
	assert_eq(p0 - Treasury.gold(payer), 6, "paid by the player")


func test_trade_deal_moves_resources_both_ways() -> void:
	var a: Town = Game.player_town()
	var b: Town = Game.town("merchant")
	a.stock["wood"] = 100.0
	a.stock["grain"] = 0.0
	b.stock["iron"] = 100.0
	a.stock["iron"] = 0.0
	_force("trade_deal", "player", "merchant", {"a_gives": "wood", "b_gives": "iron", "per_min": 10})
	for i: int in 120:
		Game._diplo_step(0.5)
	assert_almost_eq(float(a.stock["iron"]), 10.0, 0.01)
	assert_almost_eq(float(a.stock["wood"]), 90.0, 0.01)
	assert_ne(Game._plenty_resource("player"), "grain", "deals never give grain")


func test_alliance_joins_defence() -> void:
	Game.ai_enabled = true
	Game.town("baron").set_level("embassy", 1)
	Game.town("merchant").set_level("embassy", 1)
	Game.diplomacy.change("baron", "merchant", 100)
	Game.town("baron").units = {"footman": 20}
	Game.town("merchant").units = {"footman": 20}
	Game._ai_propose("baron")
	assert_true(Game.diplomacy.allied("baron", "merchant"))
	var w: Town = Game.town("warlord")
	w.units = {"footman": 10}
	var att: Army = Game.create_army("warlord", {"footman": 10})
	assert_true(Game.issue_order(att.id, Army.Order.RAID, "merchant"), "warlord raids the merchant")
	var helpers: int = 0
	for ar: Army in Game.armies_of("baron"):
		if ar.order == Army.Order.DEFEND_WALLS and ar.order_target == "merchant":
			helpers += 1
	assert_eq(helpers, 1, "the Baron marches to defend his ally")
	assert_eq(int(Game.treaties.stats.get("defence_joins", 0)), 1)


func test_treaties_expire() -> void:
	_force("ceasefire", "player", "warlord")
	Game.clock += Treaties.duration("ceasefire") + 1.0
	Game._diplo_step(0.1)
	assert_false(Game.at_peace("player", "warlord"))


# --- betrayal ---------------------------------------------------------------

func test_betrayal_costs_a_crown_and_is_remembered() -> void:
	var t: Dictionary = _force("pact", "player", "baron")
	Game._arc_check_crowns()
	var before: int = Game.crowns_of("player")
	var rel: int = Game.diplomacy.relation("player", "merchant")
	assert_true(Game.break_treaty("player", int(t["id"])))
	Game._diplo_step(0.1)
	Game._arc_check_crowns()
	assert_eq(Game.crowns_of("player"), before - 1, "Oathbreaker -1 crown")
	assert_gt(Game.rivalry.grudge("baron", "player"), 5.0, "big grudge")
	assert_lt(Game.diplomacy.relation("player", "merchant"), rel, "every lord hears of it")
	assert_eq(Game.treaties.betrayals_by("player", "baron"), 1)
	var v: Dictionary = Game.judge_proposal("player", "baron", "pact", {})
	assert_false(v["accept"], "the Baron remembers")


func test_breaking_an_alliance_from_the_panel_is_a_betrayal() -> void:
	Game.town("baron").set_level("embassy", 1)
	Game.player_town().set_level("embassy", 1)
	_force("alliance", "player", "baron")
	Game.break_alliance("player", "baron")
	assert_false(Game.diplomacy.allied("player", "baron"))
	assert_eq(Game.treaties.betrayals_by("player"), 1)


# --- AI proposals to the player --------------------------------------------

func test_ai_sends_the_player_a_proposal_with_a_deadline() -> void:
	var got: Array = []
	Game.proposal_received.connect(func(p: Dictionary) -> void: got.append(p))
	# Make the player scary so the Baron wants peace.
	Game.player_town().units = {"footman": 200}
	Game.clock = 400.0
	Game.treaties.next_player_proposal = 0.0
	Game._ai_propose("baron")
	assert_eq(got.size(), 1, "proposal card")
	var p: Dictionary = got[0]
	assert_eq(String(p["from"]), "baron")
	assert_gt(float(p["expires"]), Game.clock)
	assert_eq(Game.treaties.pending.size(), 1)
	var r: Dictionary = Game.answer_proposal(int(p["id"]), "accept")
	assert_true(r["ok"])
	assert_true(Game.at_peace("player", "baron") or Game.treaties.has("player", "baron", String(p["kind"])))


func test_unanswered_proposals_expire() -> void:
	var p: Dictionary = Game.treaties.add_proposal("pact", "baron", "player", {}, Game.clock, "a pact")
	Game.clock += Treaties.num("proposal_deadline_s", 60) + 1.0
	Game._diplo_step(0.1)
	assert_true(Game.treaties.proposal(int(p["id"])).is_empty())
	assert_false(Game.answer_proposal(int(p["id"]), "accept")["ok"])


func test_player_proposal_to_ai_is_judged() -> void:
	Game.player_town().units = {"footman": 300}
	var r2: Dictionary = Game.propose_treaty("player", "warlord", "ceasefire")
	assert_false(r2["accepted"])
	assert_string_contains(String(r2["reason"]), "Not at war")
	var r: Dictionary = Game.propose_treaty("player", "baron", "pact")
	assert_true(r["accepted"], "fearful Baron accepts")
	assert_true(Game.at_peace("player", "baron"))


func test_counter_offer_is_judged_by_the_lord() -> void:
	var p: Dictionary = Game.treaties.add_proposal("tribute", "warlord", "player",
		{"payer": "player", "payee": "warlord", "gold_per_min": 8}, Game.clock, "pay")
	var c: Dictionary = Game.counter_terms(p)
	assert_eq(int(c["terms"]["gold_per_min"]), 4, "counter halves the tribute")
	Treasury.add(Game.player_town(), 100)
	var r: Dictionary = Game.answer_proposal(int(p["id"]), "counter")
	assert_true(r.has("text"))


# --- lord messages ----------------------------------------------------------

func test_messages_are_rate_limited() -> void:
	var v := LordVoice.new()
	v.reset(1)
	assert_false(v.say("baron", "taunt", 0.0, {"place": "X", "player": "you"}).is_empty())
	assert_true(v.say("baron", "threat", 5.0).is_empty(), "same lord too soon")
	assert_false(v.say("warlord", "threat", 5.0).is_empty(), "another lord may speak")
	assert_true(v.say("baron", "taunt", 60.0).is_empty(), "same kind too soon")
	assert_false(v.say("baron", "threat", 60.0).is_empty())
	assert_false(v.say("baron", "betrayed", 61.0, {}, true).is_empty(), "forced lines skip the limit")
	assert_eq(v.suppressed, 2)


func test_battle_reactions_reach_the_feed() -> void:
	var got: Array = []
	Game.lord_message.connect(func(m: Dictionary) -> void: got.append(m))
	Game._arc_battle("warlord", "player", "Oakford")
	assert_eq(got.size(), 1)
	assert_eq(String(got[0]["kind"]), "taunt")
	assert_eq(String(got[0]["owner"]), "warlord")
	assert_false(String(got[0]["text"]).contains("{"), "placeholders filled")


# --- save / load ------------------------------------------------------------

func test_save_load_round_trip_with_treaties() -> void:
	_force("pact", "player", "baron")
	_force("trade_deal", "warlord", "merchant", {"a_gives": "wood", "b_gives": "iron", "per_min": 10})
	Game.treaties.add_proposal("tribute", "warlord", "player", {"payer": "player", "payee": "warlord", "gold_per_min": 3}, Game.clock, "pay")
	Game.treaties.record_betrayal("warlord", "baron", "pact", Game.clock)
	Game._lord_say("merchant", "thanks", {}, true)
	var snap: Dictionary = SaveGame.snapshot(Game)
	Game.new_game(99)
	Game._arc_reset()
	assert_eq(Game.treaties.active.size(), 0)
	assert_eq(SaveGame.restore(Game, snap), "")
	assert_eq(Game.treaties.active.size(), 2)
	assert_true(Game.at_peace("player", "baron"))
	assert_eq(Game.treaties.pending.size(), 1)
	assert_eq(Game.treaties.betrayals_by("warlord"), 1)
	assert_eq(Game.voice.feed.size(), 1)
	assert_true(Game.treaties.active.is_typed())


# --- UI ---------------------------------------------------------------------

func test_main_scene_shows_proposal_card_and_feed() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(1)
	Game.paused = true
	Game.arc_enabled = true
	var feed: LordFeed = main.find_child("LordFeed", true, false)
	assert_not_null(feed, "lord feed in the match UI")
	Game.player_town().units = {"footman": 200}
	var r: Dictionary = Game.propose_treaty("baron", "player", "pact")
	assert_true(r.has("pending"), "a human player gets a card")
	feed.refresh()
	assert_true(feed.card.visible, "proposal card shown")
	assert_false(Game.voice.feed.is_empty(), "the Baron said something")
	var res: Dictionary = feed.answer_current("accept")
	assert_true(res["ok"])
	feed.refresh()
	assert_false(feed.card.visible, "card closes after the answer")
	assert_true(Game.at_peace("player", "baron"))


func test_diplomacy_panel_proposes_and_breaks_treaties() -> void:
	var panel: PanelContainer = preload("res://scripts/ui/diplomacy_panel.gd").new()
	add_child_autofree(panel)
	await wait_process_frames(1)
	Game.player_town().units = {"footman": 300}
	panel.refresh()
	var row: Dictionary = panel._rows["baron"]
	(row["deal"] as OptionButton).select(0)
	assert_eq(String(panel.deal_for("baron")["kind"]), "pact")
	assert_false((row["send"] as Button).disabled)
	panel._propose_deal("baron")
	assert_true(Game.at_peace("player", "baron"), "pact via the panel")
	panel.refresh()
	assert_string_contains((row["treaties"] as Label).text, "Non-aggression pact")
	assert_false((row["break_treaty"] as Button).disabled)
	panel._break_treaty("baron")
	assert_false(Game.at_peace("player", "baron"))
	assert_eq(Game.treaties.betrayals_by("player"), 1)
	(row["deal"] as OptionButton).select(6)
	panel.refresh()
	assert_false((row["send"] as Button).disabled, "the betrayal made it a war: ceasefire possible")
	var wrow: Dictionary = panel._rows["warlord"]
	(wrow["deal"] as OptionButton).select(6)
	panel.refresh()
	assert_true((wrow["send"] as Button).disabled, "ceasefire needs a war")


func test_ai_vs_ai_diplomacy_in_a_live_match() -> void:
	Game.new_game(21, "normal", 3)
	Game.ai_enabled = true
	Game.arc_enabled = true
	Game._arc_reset()
	Game.paused = true
	_run(900.0, 1.0)
	var s: Dictionary = Game.treaties.stats
	assert_gt(int(s.get("proposals", 0)), 0, "lords propose deals")
	assert_true(Game.voice.said > 0, "lords talk")
	for o: String in Game.lords():
		assert_lte(Game.treaties.peace_partners(o).size(), int(Treaties.num("max_peace_partners", 1)), "peace cap holds for %s" % o)

extends GutTest
## Issue #191: synced joint attacks, aid requests, always-assigned troops.


func before_each() -> void:
	Game.new_game(11, "normal", 3)
	Game.paused = true
	Game.ai_enabled = false
	Game.arc_enabled = true
	Game._arc_reset()


func after_each() -> void:
	Game.ai_enabled = false
	Game.arc_enabled = false


func _ally(a: String, b: String) -> void:
	Game.diplomacy.make_alliance(a, b)
	Game.diplomacy.change(a, b, 100)


func _army(owner_town: String, units: Dictionary) -> Army:
	var t: Town = Game.town(owner_town)
	t.stock["gold"] = 5000
	Game.allow_loose_units = true
	t.units = units.duplicate()
	var a: Army = Game.create_army(owner_town, units)
	Game.allow_loose_units = false
	return a


# --- pure rules ---

func test_schedule_offsets_departures_so_legs_arrive_together() -> void:
	var legs: Dictionary = {"a": {"travel": 100.0, "stage_travel": 20.0}, "b": {"travel": 40.0, "stage_travel": 15.0}}
	var s: Dictionary = AllianceOps.schedule(legs, 10.0)
	assert_almost_eq(float(s["arrive_at"]), 110.0, 0.01, "slowest route sets the arrival")
	assert_almost_eq(float(s["depart"]["a"]) + 20.0, 110.0, 0.01)
	assert_almost_eq(float(s["depart"]["b"]) + 15.0, 110.0, 0.01, "the faster army waits at its staging node")


func test_judge_joint_gives_reasons() -> void:
	var no_army: Dictionary = AllianceOps.judge_joint({"relation": 80, "ratio": 0.0})
	assert_false(bool(no_army["accept"]))
	assert_eq(String(no_army["reason"]), "I have no army to spare")
	var low_trust: Dictionary = AllianceOps.judge_joint({"relation": -20, "ratio": 1.0})
	assert_false(bool(low_trust["accept"]))
	assert_eq(String(low_trust["reason"]), "I don't trust you enough yet")
	var yes: Dictionary = AllianceOps.judge_joint({"relation": 80, "ratio": 1.5, "grudge": 3.0})
	assert_true(bool(yes["accept"]))
	assert_ne(String(yes["reason"]), "")
	assert_false(bool(AllianceOps.judge_joint({"relation": 90, "ratio": 2.0, "threatened": true})["accept"]))


func test_judge_aid_army_gold_or_refuse() -> void:
	assert_eq(String(AllianceOps.judge_aid({"relation": 90, "ratio": 2.0, "roll": 0.5})["answer"]), "army")
	assert_eq(String(AllianceOps.judge_aid({"relation": 40, "ratio": 0.2, "gold": 500, "roll": 0.5})["answer"]), "gold")
	var r: Dictionary = AllianceOps.judge_aid({"relation": -60, "ratio": 2.0, "roll": 0.5})
	assert_eq(String(r["answer"]), "refuse")
	assert_ne(String(r["reason"]), "")
	assert_eq(String(AllianceOps.judge_aid({"relation": 90, "ratio": 2.0, "threatened": true})["answer"]), "refuse")


# --- joint attacks ---

func test_joint_attack_needs_an_alliance() -> void:
	assert_eq(Game.joint_block_reason("baron", "merchant", "warlord"), "Only allies fight together")
	_ally("baron", "merchant")
	assert_eq(Game.joint_block_reason("baron", "merchant", "warlord"), "")
	assert_eq(Game.joint_block_reason("baron", "merchant", "merchant"), "That site is friendly")


func test_ai_joint_attack_is_planned_synced_and_executed() -> void:
	_ally("baron", "merchant")
	var ba: Army = _army("baron", {"footman": 20})
	var ma: Army = _army("merchant", {"footman": 20})
	assert_not_null(ba)
	assert_not_null(ma)
	var r: Dictionary = Game.propose_joint_attack("baron", "merchant", "warlord")
	assert_true(bool(r["accepted"]), String(r["reason"]))
	var o: Dictionary = r["op"]
	assert_eq(int(Game.ops.stats["joint_accepted"]), 1)
	assert_eq((o["legs"] as Dictionary).size(), 2)
	var t_b: float = float(o["legs"]["baron"]["travel"])
	var t_m: float = float(o["legs"]["merchant"]["travel"])
	assert_almost_eq(float(o["arrive_at"]), Game.clock + maxf(t_b, t_m), 0.5)
	# Run the sim until the op resolves.
	var guard: int = 0
	while AllianceOps.is_open(o) and guard < 6000:
		Game.step(0.5)
		guard += 1
	assert_eq(String(o["state"]), "done", "the joint attack ran")
	assert_eq(int(Game.ops.stats["joint_executed"]), 1)
	var sp: float = float(o.get("spread", -1.0))
	assert_true(sp >= 0.0 and sp <= 20.0, "both armies arrive together (spread %.1f s)" % sp)


## Round 8 (issue #199) bug: the op closed as "ended" the moment both legs
## entered the engagement ring, before either reached the gate, so the
## siege they then fought (and any win) was never credited.
func test_joint_attack_stays_open_through_the_siege_and_credits_the_win() -> void:
	_ally("baron", "merchant")
	var w: Town = Game.town("warlord")
	w.units = {"footman": 2}
	w.set_level("wall", 0)
	var ba: Army = _army("baron", {"footman": 15, "bowman": 5})
	var ma: Army = _army("merchant", {"footman": 15, "bowman": 5})
	assert_not_null(ba)
	assert_not_null(ma)
	var r: Dictionary = Game.propose_joint_attack("baron", "merchant", "warlord")
	assert_true(bool(r["accepted"]), String(r["reason"]))
	var o: Dictionary = r["op"]
	var guard: int = 0
	while AllianceOps.is_open(o) and guard < 8000:
		Game.step(0.5)
		guard += 1
	assert_eq(String(o["state"]), "done")
	assert_gte(int(o.get("sieges", 0)), 1, "the siege at the target is fought while the op is open")
	assert_eq(int(o.get("legs_together", 0)), 2, "both allies fight in the same siege")
	assert_true(bool(o["won"]), "the combined siege win is credited")
	assert_eq(int(Game.ops.stats["joint_won"]), 1)


## Round 8 (issue #199) bug: the capture ring counts every attacker in it,
## but the capture was checked against the lead army alone, so two allied
## legs of 4 (capture needs 6) won the ring and still could not take the town.
func test_two_small_allied_legs_can_take_a_town_together() -> void:
	_ally("baron", "merchant")
	var w: Town = Game.town("warlord")
	w.units = {}
	w.set_level("wall", 0)
	# Issue #219: no fealty here, this test is about the capture itself.
	Game.accords.kneels["warlord"] = 99
	var need: int = int(Defs.mil("capture_min_units"))
	var each: int = need - 2
	assert_lt(each, need, "neither leg could capture alone")
	_army("baron", {"footman": each})
	_army("merchant", {"footman": each})
	var r: Dictionary = Game.propose_joint_attack("baron", "merchant", "warlord")
	assert_true(bool(r["accepted"]), String(r["reason"]))
	var o: Dictionary = r["op"]
	var guard: int = 0
	while AllianceOps.is_open(o) and guard < 8000:
		Game.step(0.5)
		guard += 1
	assert_true(w.owner == "baron" or w.owner == "merchant", "the allies took Redmoor together (owner %s)" % w.owner)
	assert_true(bool(o["won"]))


func test_leg_done_and_op_won_rules() -> void:
	assert_false(AllianceOps.leg_done(false, false, false), "still marching")
	assert_false(AllianceOps.leg_done(true, true, false), "retreating legs still in the fight are not done")
	assert_true(AllianceOps.leg_done(true, false, false), "turned home after the fight")
	assert_true(AllianceOps.leg_done(false, false, true), "standing still after the fight")
	var o: Dictionary = {"a": "baron", "b": "merchant"}
	assert_false(AllianceOps.op_won(o, "warlord"))
	assert_true(AllianceOps.op_won(o, "merchant"), "captured by an ally")
	o["siege_won"] = true
	assert_true(AllianceOps.op_won(o, "warlord"), "a won siege counts without the capture")


## Round 9 (issue #204): a joint raid is won once its legs burned enough fields.
func test_joint_raid_op_won_counts_burned_fields() -> void:
	var need: int = int(AllianceOps.c("joint_ops", "raid_win_fields", 4.0))
	var o: Dictionary = {"a": "baron", "b": "merchant", "mode": "raid", "raided": need - 1}
	assert_false(AllianceOps.op_won(o, "warlord"), "too few fields burned")
	o["raided"] = need
	assert_true(AllianceOps.op_won(o, "warlord"), "enough fields burned")


## Round 9: when the only siege target is too strong (a lord's last town is
## spared, a walled fort is left), allies raid the rival lord's fields together.
func test_joint_plan_falls_back_to_a_raid_and_the_legs_raid() -> void:
	_ally("baron", "merchant")
	for f: String in Game.forts:
		Game.site(f).units = {"footman": 60}
	for id: String in ["player", "warlord"]:
		Game.town(id).units = {"footman": 2}
	_army("baron", {"footman": 8})
	_army("merchant", {"footman": 8})
	var plan: Dictionary = Game.joint_plan("baron", "merchant")
	assert_eq(String(plan.get("mode", "")), "raid", "too weak for a siege: %s" % str(plan))
	var w: Town = Game.town(String(plan.get("target", "")))
	assert_not_null(w, "a rival lord's town")
	if w == null:
		return
	var lord: String = w.owner
	for b: String in ["farm", "woodcutter", "quarry"]:
		w.set_level(b, 1)
	assert_true(lord != "baron" and lord != "merchant" and not w.is_fort)
	var r: Dictionary = Game.propose_joint_attack("baron", "merchant", w.id, -1.0, -1, "raid")
	assert_true(bool(r["accepted"]), String(r["reason"]))
	var o: Dictionary = r["op"]
	assert_eq(String(o["mode"]), "raid")
	var guard: int = 0
	var raided: bool = false
	while AllianceOps.is_open(o) and guard < 8000:
		Game.step(0.5)
		guard += 1
		for k: String in o["legs"]:
			var a: Army = Game.army(int(o["legs"][k]["army"]))
			if a != null and a.mode == Army.Mode.RAID:
				raided = true
	assert_true(raided, "the legs march as raiders")
	assert_eq(String(o["state"]), "done")
	assert_eq(w.owner, lord, "a raid takes no town")
	assert_gt(int(o.get("raided", 0)), 0, "fields burned are credited to the op")


func test_joint_plan_is_empty_when_too_weak_even_to_raid() -> void:
	_ally("baron", "merchant")
	for f: String in Game.forts:
		Game.site(f).units = {"footman": 60}
	for id: String in ["player", "warlord"]:
		Game.town(id).units = {"footman": 60}
	_army("baron", {"footman": 3})
	_army("merchant", {"footman": 3})
	assert_true(Game.joint_plan("baron", "merchant").is_empty())


func test_breaking_a_joint_attack_hurts_trust() -> void:
	_ally("player", "merchant")
	var pa: Army = _army("player", {"footman": 10})
	_army("merchant", {"footman": 20})
	var r: Dictionary = Game.propose_joint_attack("player", "merchant", "warlord", -1.0, pa.id)
	assert_true(bool(r["accepted"]), String(r["reason"]))
	var before: int = Game.diplomacy.relation("player", "merchant")
	assert_true(Game.cancel_joint_attack("player", int(r["op"]["id"])))
	assert_lt(Game.diplomacy.relation("player", "merchant"), before, "trust falls")
	assert_eq(String(r["op"]["state"]), "broken")
	assert_eq(int(Game.ops.stats["joint_broken"]), 1)


func test_ai_requests_joint_attack_from_player_as_a_card() -> void:
	_ally("player", "merchant")
	_army("player", {"footman": 10})
	_army("merchant", {"footman": 20})
	var r: Dictionary = Game.propose_joint_attack("merchant", "player", "warlord", Game.clock + 60.0)
	assert_true(r.has("pending"), "the player gets an accept / decline card")
	var p: Dictionary = r["pending"]
	assert_eq(String(p["kind"]), "joint_op")
	assert_gt(float(p["expires"]), Game.clock, "the card has a timer")
	var ans: Dictionary = Game.answer_proposal(int(p["id"]), "accept")
	assert_true(bool(ans["ok"]), String(ans["text"]))
	assert_eq(Game.player_joint_ops().size(), 1)
	var o: Dictionary = Game.player_joint_ops()[0]
	assert_gte(float(o["launch_at"]), Game.clock + 59.0, "launch at the chosen minute")
	assert_gt(Game.joint_countdown(o), 0.0, "shared countdown")
	assert_eq(Game.joint_op_army_ids().size(), 2)


# --- aid ---

func test_ally_under_attack_alerts_the_player_and_asks_for_aid() -> void:
	_ally("player", "merchant")
	watch_signals(Game)
	var att: Army = _army("warlord", {"footman": 10})
	assert_true(Game.issue_order(att.id, Army.Order.RAID, "merchant"))
	assert_signal_emitted(Game, "ally_under_attack")
	assert_eq(int(Game.ops.stats["ally_attack_alerts"]), 1)
	Game.ai_enabled = true
	var w2: Army = _army("warlord", {"footman": 10})
	Game.ops.aid_cooldown.clear()
	assert_true(Game.issue_order(w2.id, Army.Order.RAID, "merchant"))
	var cards: Array = Game.treaties.pending.filter(func(q: Dictionary) -> bool: return String(q["kind"]) == "aid")
	assert_eq(cards.size(), 1, "the merchant begs the player for aid")
	# Ignoring it costs trust.
	var before: int = Game.diplomacy.relation("player", "merchant")
	Game.clock = float(cards[0]["expires"]) + 1.0
	Game._diplo_step(0.1)
	assert_lt(Game.diplomacy.relation("player", "merchant"), before)
	assert_eq(int(Game.ops.stats["aid_ignored"]), 1)
	assert_eq(Game.ops.honour("player", Game.clock), -1, "ignoring a plea costs honour")


func test_player_requests_aid_and_ai_answers_with_reason() -> void:
	_ally("player", "baron")
	Game.town("baron").units = {"footman": 30}
	var att: Army = _army("warlord", {"footman": 10})
	assert_true(Game.issue_order(att.id, Army.Order.RAID, "player"))
	var r: Dictionary = Game.request_aid("player", "baron")
	assert_true(String(r["answer"]) in ["army", "gold", "grain", "refuse"])
	assert_ne(String(r["reason"]), "")
	assert_eq(int(Game.ops.stats["aid_player_requested"]), 1)
	assert_ne(Game.aid_block_reason("player", "baron"), "", "cooldown after asking")
	assert_eq(Game.request_aid("player", "warlord")["reason"], "Only allies send aid")


# --- always-assigned troops ---

func test_trained_units_always_join_an_army() -> void:
	var t: Town = Game.player_town()
	Game.step(0.1)
	assert_eq(Game.unassigned_units(), 0, "start garrison formed into a home army")
	assert_gt(Game.armies_of_town(t.id).size(), 0)
	t.units["footman"] = 3
	Game.step(0.1)
	assert_eq(Game.unassigned_units(), 0, "invariant: no loose units")


func test_rally_army_gets_new_recruits() -> void:
	var t: Town = Game.player_town()
	t.set_level("military", 3)
	t.research[Game.MILITARY_INTEL] = 1
	Game.step(0.1)
	var home: Army = Game.home_army(t.id)
	assert_not_null(home)
	var second: Army = Game.split_half(home.id)
	assert_not_null(second, "split half")
	assert_true(Game.set_rally_army(t.id, second.id))
	var before: int = second.size()
	Game._assign_trained(t, "footman", 0, "garrison")
	t.units["footman"] = 2
	Game._assign_trained(t, "footman", 2, "garrison")
	assert_eq(second.size(), before + 2, "recruits join the rally army")
	assert_eq(Game.unassigned_units(), 0)


func test_transfer_merge_and_location_rule() -> void:
	var t: Town = Game.player_town()
	t.set_level("military", 3)
	t.research[Game.MILITARY_INTEL] = 1
	Game.step(0.1)
	var home: Army = Game.home_army(t.id)
	var other: Army = Game.split_half(home.id)
	assert_not_null(other)
	var u: String = String(other.units.keys()[0])
	var n_home: int = home.size()
	assert_true(Game.transfer_units(other.id, home.id, {u: 1}))
	assert_eq(home.size(), n_home + 1)
	assert_eq(Game.transfer_partners(home.id).size(), 1)
	# Away armies only transfer at the same place.
	other.station("w1" if Game.roads.nodes.has("w1") else Game.roads.nodes.keys()[1])
	assert_eq(Game.transfer_block_reason(other.id, home.id, u, 1), "Armies must stand at the same place")
	other.station(t.id)
	assert_true(Game.merge_armies(other.id, home.id), "merge")


func test_old_save_loose_units_migrate_into_armies() -> void:
	var t: Town = Game.player_town()
	Game.step(0.1)
	var snap: Dictionary = SaveGame.snapshot(Game)
	# Simulate a v2 save: no ops, loose player units.
	(snap["root"] as Dictionary).erase("ops")
	Game.new_game(3)
	assert_eq(SaveGame.restore(Game, snap), "")
	t = Game.player_town()
	t.units = {"footman": 4}
	Game._after_load()
	assert_eq(Game.unassigned_units(), 0, "migration assigns loose units")
	assert_false(Game.ops.stats.is_empty(), "fresh joint-op state")
	assert_eq(SaveGame.VERSION, 10)


# --- UI ---

func test_army_cards_drag_move_split_and_rally() -> void:
	var t: Town = Game.player_town()
	t.set_level("military", 3)
	t.research[Game.MILITARY_INTEL] = 1
	Game.step(0.1)
	var home: Army = Game.home_army(t.id)
	var other: Army = Game.split_half(home.id)
	assert_not_null(other)
	var cards := ArmyCards.new()
	add_child_autofree(cards)
	cards.rebuild()
	var card: Control = cards.get_node("Card%d" % home.id)
	assert_not_null(card)
	var u: String = String(home.units.keys()[0])
	var drop: Dictionary = {"kind": "army_stack", "army": home.id, "unit": u, "count": 1}
	var target: ArmyCards.DropCard = cards.get_node("Card%d" % other.id)
	assert_true(target._can_drop_data(Vector2.ZERO, drop), "a stack can be dropped on a co-located army")
	var before: int = other.size()
	target._drop_data(Vector2.ZERO, drop)
	assert_eq(other.size(), before + 1, "drag and drop moved one unit")
	assert_true(cards.move(other.id, home.id, u, 1), "Move to army")
	cards.rebuild()
	var rally: CheckButton = cards.get_node("Card%d" % other.id).find_child("Rally", true, false)
	rally.button_pressed = true
	assert_eq(t.rally_army, other.id, "rally toggle")
	assert_eq(Game.unassigned_units(), 0)


func test_diplomacy_panel_offers_joint_attack_and_aid_for_allies() -> void:
	_ally("player", "merchant")
	var panel: Control = preload("res://scripts/ui/diplomacy_panel.gd").new()
	add_child_autofree(panel)
	panel.call("refresh")
	var row: Control = panel.find_child("AllyOps_merchant", true, false)
	assert_not_null(row)
	assert_true(row.visible, "allied lords get a joint attack / aid row")
	assert_false(panel.find_child("AllyOps_baron", true, false).visible)

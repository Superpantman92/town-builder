extends GutTest
## Issue #221 edge cases: a lord eliminated mid-joint-op, mid-siege, with
## caravans in transit, as a tribute-paying vassal or holding a title; a wonder
## builder captured; a replay of a campaign mission; 0-gold / 0-grain; max
## armies. Each runs the AI on afterwards and checks for crashes (GUT fails a
## test on any engine / script error), stuck state and a clean save -> load.

const SOAK_MIN := 10.0


func before_each() -> void:
	Game.new_game(2210, "normal", 3, MapGen.CLASSIC)
	Game.paused = true
	Game.ai_enabled = true
	Game.arc_enabled = true
	Game.trade_roads.ambush_off_for_tests = false


func after_each() -> void:
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.stop_replay()
	Game.ai.erase("player")
	Game.paused = false
	Game.match_over = false


func _ticks(minutes: float) -> int:
	return int(minutes * 600.0)


func _soak(minutes: float = SOAK_MIN) -> void:
	for i: int in _ticks(minutes):
		if Game.match_over:
			break
		Game.advance_tick()


## Captures every site `owner` holds for `by` through the same steps as a real
## capture (War.apply_capture, orphans, arc, signals, match end).
func _eliminate(owner: String, by: String) -> void:
	var ids: Array = Game.town_order.duplicate()
	ids.append_array(Game.forts.keys())
	var color: Color = Game.town(by).color if Game.town(by) != null else Color.WHITE
	for id: String in ids:
		var t: Town = Game.site(id)
		if t == null or t.owner != owner:
			continue
		t.units = {}
		War.apply_capture(t, by, color, {"footman": 10}, Game.production_mult_for(by))
		Game.update_production_bonuses()
		Game._rehome_orphans(id, owner)
		Game._arc_captured(id, owner, by)
		Game.site_captured.emit(id, by)
		Game.player_town_id()
		Game.check_match_end()
	assert_eq(Game.towns_held(owner), 0, "%s holds no town" % owner)


## No live army of an eliminated lord may sit somewhere forever: each one is
## marching, fighting, or gone.
func _assert_no_stuck_armies(owner: String) -> void:
	for a: Army in Game.armies:
		if a.owner != owner:
			continue
		assert_true(a.size() > 0, "army %d of %s has units" % [a.id, owner])
		var home: Town = Game.town(a.origin)
		assert_true(home == null or home.owner == owner or a.state != Army.State.IDLE,
			"army %d of eliminated %s is not idle at a lost home" % [a.id, owner])


func _assert_save_round_trip() -> void:
	var before: String = Game.state_hash()
	assert_eq(SaveGame.save_to(Game, "edge"), "")
	Game.new_game(1, "easy", 1)
	assert_eq(SaveGame.load_from(Game, "edge"), "")
	Game.paused = true
	assert_eq(Game.state_hash(), before, "save -> load keeps the state")
	SaveGame.delete_slot("edge")
	_soak(1.0)


func _army(owner_town: String, units: Dictionary) -> Army:
	var t: Town = Game.town(owner_town)
	Town.add_units(t.units, units)
	var a: Army = Game.create_army(owner_town, units)
	assert_not_null(a, "army for %s" % owner_town)
	return a


func test_lord_eliminated_mid_joint_op() -> void:
	Game._begin_treaty("alliance", "baron", "warlord", {})
	var aa: Army = _army("baron", {"footman": 12, "bowman": 6})
	var ab: Army = _army("warlord", {"footman": 12, "bowman": 6})
	var o: Dictionary = Game._start_joint_op("baron", "warlord", "merchant", Game.clock + 5.0, aa, ab)
	assert_false(o.is_empty(), "joint op started")
	_soak(0.5)
	_eliminate("baron", "merchant")
	_soak()
	for op: Dictionary in Game.ops.open_ops():
		assert_false(String(op["a"]) == "baron" or String(op["b"]) == "baron", "no open op keeps a dead lord")
	_assert_no_stuck_armies("baron")
	_assert_save_round_trip()


func test_lord_eliminated_mid_siege() -> void:
	var a: Army = _army("warlord", {"footman": 20, "bowman": 8})
	var dest: Town = Game.town("merchant")
	Game._siege_open_camp(a, dest)
	assert_false(Game.siege_camp("merchant").is_empty(), "camp pitched")
	_soak(0.5)
	_eliminate("warlord", "baron")
	_soak()
	var c: Dictionary = Game.siege_camp("merchant")
	assert_true(c.is_empty() or String(c["owner"]) != "warlord" or not Game.camp_armies(c, true).is_empty(),
		"a dead lord's camp without armies is closed")
	_assert_no_stuck_armies("warlord")
	_assert_save_round_trip()


func test_lord_eliminated_with_caravans_in_transit() -> void:
	var sent: Array[Dictionary] = Game.trade_roads.ship("merchant", "baron", "grain", 30, 20)
	sent.append_array(Game.trade_roads.ship("baron", "merchant", "wood", 30, 20))
	assert_gt(Game.trade_roads.caravans.size(), 0, "caravans on the road")
	_soak(0.2)
	_eliminate("merchant", "warlord")
	_soak()
	_assert_no_stuck_armies("merchant")
	for c: Dictionary in Game.trade_roads.caravans:
		assert_lt(Game.clock - float(c.get("started", c.get("t", Game.clock))), 15.0 * 60.0, "no caravan travels forever")
	_assert_save_round_trip()


func test_tribute_vassal_eliminated() -> void:
	var t: Dictionary = Game._begin_treaty("tribute", "merchant", "warlord",
		{"payer": "merchant", "payee": "warlord", "gold_per_min": 5})
	assert_false(t.is_empty())
	_soak(0.5)
	_eliminate("merchant", "baron")
	_soak()
	for tr: Dictionary in Game.treaties.active:
		assert_false(Treaties.involves(tr, "merchant") and String(tr["kind"]) == "tribute",
			"a dead vassal's tribute ends")
	_assert_save_round_trip()


func test_title_holder_eliminated() -> void:
	Game.late_game.claim("marshal", "baron", Game.clock)
	assert_eq(Game.late_game.holder("marshal"), "baron")
	_eliminate("baron", "warlord")
	_soak()
	assert_ne(Game.late_game.holder("marshal"), "baron", "a dead lord holds no title")
	_assert_save_round_trip()


func test_wonder_builder_captured() -> void:
	var p: Dictionary = Game.late_game.start("warlord", "citadel", "warlord", Game.clock)
	assert_false(p.is_empty(), "wonder project started")
	_soak(0.5)
	_eliminate("warlord", "merchant")
	_soak()
	var left: Dictionary = Game.late_game.project_of("warlord")
	assert_true(left.is_empty() or String(left.get("state", "")) != "building",
		"the lost town's wonder is not still being built by the dead lord")
	_assert_save_round_trip()


func test_replay_of_a_campaign_mission() -> void:
	var first: String = String((Campaign.missions()[0] as Dictionary)["id"])
	assert_true(Game.start_campaign(first, true))
	Game.paused = true
	Game.advance_ticks(_ticks(0.5))
	Game.request_upgrade(Game.PLAYER_TOWN, "town_hall")
	Game.advance_ticks(_ticks(2.0))
	var path: String = Game.save_replay()
	assert_ne(path, "")
	var end_hash: String = Game.recorder.end_hash
	var r: Replay = Replay.load_file(path)
	assert_not_null(r)
	assert_eq(r.mission_id, first, "the replay remembers the mission")
	assert_eq(Game.run_replay(r), end_hash, "the campaign replay reproduces the end state")
	assert_true(Game.campaign.active(), "the replay plays the mission, not a skirmish")


func test_zero_gold_and_zero_grain() -> void:
	Game.ai["player"] = AiController.new("player", "player")
	for id: String in Game.town_order:
		var t: Town = Game.town(id)
		t.stock["gold"] = 0.0
		t.stock["grain"] = 0.0
	_soak()
	for id: String in Game.town_order:
		var t: Town = Game.town(id)
		for r: String in t.stock:
			assert_gte(float(t.stock[r]), 0.0, "%s %s never negative" % [id, r])
	_assert_save_round_trip()


func test_max_armies() -> void:
	Game.ai["player"] = AiController.new("player", "player")
	for id: String in Game.town_order:
		var t: Town = Game.town(id)
		Town.add_units(t.units, {"footman": 60, "bowman": 20})
		var made: int = 0
		while Game.army_cap_reason(id) == "" and made < 10:
			if Game.create_army(id, {"footman": 6, "bowman": 2}) == null:
				break
			made += 1
		assert_eq(Game.create_army(id, {"footman": 2}), null, "%s: no army past the cap" % id)
	_soak()
	for id: String in Game.town_order:
		assert_lte(Game.armies_of_town(id).size(), maxi(Game.army_cap(id), 1) + 1, "%s stays near its army cap" % id)
	_assert_save_round_trip()


## Offers a lord made to the player before falling must not start treaties,
## joint ops or aid marches with a lord who holds nothing.
func test_dead_lords_offers_to_the_player() -> void:
	Game._begin_treaty("alliance", "baron", Game.PLAYER_TOWN, {})
	Town.add_units(Game.town(Game.PLAYER_TOWN).units, {"footman": 12})
	assert_not_null(Game.create_army(Game.PLAYER_TOWN, {"footman": 12}))
	var pact: Dictionary = Game.treaties.add_proposal("pact", "baron", Game.PLAYER_TOWN, {}, Game.clock, "pact")
	_army("baron", {"footman": 10})
	var joint: Dictionary = Game.propose_joint_attack("baron", Game.PLAYER_TOWN, "warlord")
	var aid: Dictionary = Game.request_aid("baron", Game.PLAYER_TOWN, "baron")
	_eliminate("baron", "warlord")
	var ops_before: int = Game.ops.open_ops().size()
	var r: Dictionary = Game.answer_proposal(int(pact["id"]), "accept")
	assert_false(bool(r["ok"]), "no pact with a fallen lord: %s" % r)
	if joint.has("pending"):
		r = Game.answer_proposal(int((joint["pending"] as Dictionary)["id"]), "accept")
		assert_false(bool(r["ok"]), "no joint attack with a fallen lord: %s" % r)
	for p: Dictionary in Game.treaties.pending.duplicate():
		if String(p["kind"]) == "aid":
			r = Game.answer_proposal(int(p["id"]), "accept")
			assert_false(bool(r.get("ok", false)), "no aid march to a fallen lord's lost town: %s" % r)
	assert_eq(Game.ops.open_ops().size(), ops_before, "no joint op opened")
	for t: Dictionary in Game.treaties.active:
		assert_false(Treaties.involves(t, "baron") and String(t["kind"]) != "alliance", "no new treaty with baron")
	_soak(2.0)
	_assert_save_round_trip()

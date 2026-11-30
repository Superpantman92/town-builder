extends GutTest
## Phase 4 milestone 2: AI rivals.


func before_each() -> void:
	Game.new_game(33)
	Game.paused = true


func after_each() -> void:
	Game.ai_enabled = false
	Game.paused = false


func test_one_controller_per_ai_town_with_difficulty() -> void:
	assert_eq(Game.ai.size(), 3)
	Game.new_game(1, "hard")
	assert_almost_eq(Game.town("baron").production_mult, 1.1, 0.001)
	assert_almost_eq(Game.player_town().production_mult, 1.0, 0.001)
	Game.new_game(1, "normal")


func test_fix_deficit_upgrades_grain_when_negative() -> void:
	var t: Town = Game.town("warlord")
	_open(t)
	t.units = {"footman": 150}
	assert_lte(float(Economy.net_rates(t)["grain"]), 0.1)
	var ai: AiController = Game.ai["warlord"]
	var target: String = ai.fix_deficit(t)
	assert_true(Town.is_plot_target(target))
	assert_eq(t.building_of(target), "farm", "builds a Farm on a free plot")
	assert_false(bool(t.plots[Town.plot_index(target)]["inside"]), "production goes outside (+25%)")


func test_fix_deficit_picks_lowest_stock() -> void:
	var t: Town = Game.town("baron")
	_open(t)
	t.stock["stone"] = 5.0
	var ai: AiController = Game.ai["baron"]
	var target: String = ai.fix_deficit(t)
	assert_eq(t.building_of(target), "quarry")


## Opening done, Town Hall 2, a little stock.
func _open(t: Town) -> void:
	for b: String in (Defs.ai["opening"] as Array):
		if t.count_of(b) == 0:
			t.set_level(b, 1)
	for b: String in ["woodcutter", "quarry"]:
		while t.count_of(b) < AiController.opening_wanted(b):
			var plot: int = t.free_plot_for(b)
			assert_gte(plot, 0)
			assert_true(t.start_build(plot, b))
	t.advance_queue(1000.0)
	t.set_level("town_hall", 2)
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = maxf(float(t.stock[r]), 100.0)


func test_ai_opening_fills_the_plots_then_takes_the_town_hall() -> void:
	var t: Town = Game.town("baron")
	for b: String in (Defs.ai["opening"] as Array):
		if t.count_of(b) == 0:
			t.set_level(b, 1)
	for b: String in ["woodcutter", "quarry"]:
		while t.count_of(b) < AiController.opening_wanted(b):
			t.start_build(t.free_plot_for(b), b)
	t.advance_queue(1000.0)
	assert_true(AiController.opening_done(t))
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = 200.0
	Treasury.add(t, 300)
	var ai: AiController = Game.ai["baron"]
	assert_eq(ai.spend_build(t), "town_hall", "an affordable Town Hall is taken before discretionary builds")


func test_training_keeps_grain_positive() -> void:
	var t: Town = Game.town("merchant")
	t.units = {"footman": 60}
	var ai: AiController = Game.ai["merchant"]
	assert_eq(ai.spend_train(t), "")


func test_diplomatic_ai_builds_an_embassy_while_saving_for_town_hall() -> void:
	var t: Town = Game.town("baron")
	_open(t)
	assert_true(t.start_build(t.free_plot_for("farm"), "farm"))
	t.advance_queue(1000.0)
	t.set_level("military", 2)
	t.set_level("mill", 1)
	t.stock["gold"] = 0
	var ai: AiController = Game.ai["baron"]
	assert_true(ai._saving_for_town_hall(t))
	var previous_arc: bool = Game.arc_enabled
	Game.arc_enabled = true
	assert_eq(ai.spend_build(t), "embassy")
	Game.arc_enabled = previous_arc


func test_strike_force_keeps_a_reserve_and_brings_its_only_catapult() -> void:
	var t: Town = Game.town("baron")
	t.units = {"footman": 20, "catapult": 1}
	var ai: AiController = Game.ai["baron"]
	assert_eq(ai.strike_force(t), {"footman": 17, "catapult": 1})


func test_mode_by_ratio() -> void:
	var ai: AiController = Game.ai["warlord"]
	assert_eq(ai.choose_mode(1.0, false, false, false), -1, "Warlord needs > 1.05 (round 9)")
	assert_eq(ai.choose_mode(1.1, false, false, false), Army.Mode.RAID)
	assert_eq(ai.choose_mode(1.3, false, false, false), Army.Mode.RAID)
	assert_eq(ai.choose_mode(0.5, false, true, false), Army.Mode.RAID)
	assert_eq(ai.choose_mode(2.0, false, false, false), Army.Mode.RAID)
	assert_eq(ai.choose_mode(2.0, true, false, false), Army.Mode.CAPTURE)
	var baron: AiController = Game.ai["baron"]
	assert_eq(baron.choose_mode(1.15, false, false, false), -1, "Baron needs > 1.15")
	assert_eq(baron.choose_mode(1.2, false, false, false), Army.Mode.RAID)
	assert_eq(ai.choose_mode(1.3, true, false, false), Army.Mode.CAPTURE, "siege unlocks captures")


func test_grace_period_protects_player() -> void:
	var t: Town = Game.town("warlord")
	t.units = {"trained_footman": 40}
	Game.player_town().units = {}
	var ai: AiController = Game.ai["warlord"]
	for c: Dictionary in ai.rank_targets(t, ai.strike_force(t)):
		assert_ne(c["id"], "player")
	Game.clock = float(Defs.ai["player_grace_period"]) + 1.0
	var ids: Array = ai.rank_targets(t, ai.strike_force(t)).map(func(c: Dictionary) -> String: return c["id"])
	assert_has(ids, "player")
	assert_eq(ids[0], "player", "Warlord goes for the weakest town")


func test_ai_meets_weaker_attacker_on_road() -> void:
	Game.town("baron").units = {"spearman": 30}
	Game.town("warlord").units = {"footman": 5}
	Game.town("baron").set_level("watchtower", 4)
	var a: Army = Game.send_army("warlord", "baron", {"footman": 5}, Army.Mode.RAID)
	var ai: AiController = Game.ai["baron"]
	assert_eq(ai.defend(Game.town("baron")), "meet")
	var found: bool = false
	for x: Army in Game.armies:
		if x.order == Army.Order.HALT and x.intercept_army == a.id and x.owner == "baron":
			found = true
	assert_true(found)


func test_fast_forward_match_runs_and_ais_send_armies() -> void:
	Game.new_game(5)
	Game.paused = true
	Game.ai_enabled = true
	var sent: Array = []
	var cb := func(a: Army) -> void:
		if a.owner != "player":
			sent.append(a.id)
	var ocb := func(a: Army, _t: String) -> void:
		if a.owner != "player" and a.name != "" and (a.order == Army.Order.RAID or a.order == Army.Order.ATTACK):
			_ordered.append(a.id)
	Game.attack_warned.connect(ocb)
	Game.army_sent.connect(cb)
	var before: int = _total_levels()
	for i: int in 1200:
		Game.step(1.0)
	Game.army_sent.disconnect(cb)
	Game.attack_warned.disconnect(ocb)
	assert_gt(sent.size(), 0, "AIs sent at least one army")
	assert_gt(_ordered.size(), 0, "AI armies march on the shared order API")
	# E1 economy is slow by design: in 20 minutes each AI fills its 7 TH1 plots
	# (the opening plus farms / an iron mine) and then saves for Town Hall 2.
	assert_gte(_total_levels(), before + 15, "AIs built")
	for id: String in Game.ai:
		assert_true(AiController.opening_done(Game.town(id)), "%s finished its opening" % id)
	for id: String in Game.ai:
		var t: Town = Game.town(id)
		assert_lte(t.plots_used(), t.plot_cap(), "%s stays within its plots" % id)
		for p: Dictionary in t.plots:
			if p["building"] != "":
				assert_lte(int(p["level"]), maxi(t.level("town_hall"), 1), "%s: no building above the Town Hall" % id)
	gut.p("AI armies sent in 20 min: %d, events: %d" % [sent.size(), Game.events.size()])


func test_ai_alliance_needs_an_embassy_slot_like_the_player() -> void:
	var baron: Town = Game.town("baron")
	Game.diplomacy.change("baron", "merchant", 80)
	var ai: AiController = Game.ai["baron"]
	ai.diplomacy(baron)
	assert_false(Game.diplomacy.allied("baron", "merchant"), "no Embassy: no alliance")
	baron.set_level("embassy", 1)
	ai.diplomacy(baron)
	assert_true(Game.diplomacy.allied("baron", "merchant"), "one Embassy slot allows it")


var _ordered: Array = []


func _total_levels() -> int:
	var n: int = 0
	for id: String in Game.ai:
		var t: Town = Game.town(id)
		for b: String in t.levels:
			n += int(t.levels[b])
		for p: Dictionary in t.plots:
			n += int(p["level"])
	return n


func test_every_personality_will_build_a_market() -> void:
	for owner: String in Defs.ai["personalities"]:
		var weights: Dictionary = Defs.ai["personalities"][owner].get("build", {})
		assert_gt(float(weights.get("market", 0.0)), 0.0, "%s includes a Market in its build weights" % owner)


func test_build_target_obeys_zoning() -> void:
	var t: Town = Game.town("baron")
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = 100000.0
	t.set_level("town_hall", 3)
	for b: String in ["woodcutter", "quarry", "iron_mine", "farm"]:
		var target: String = AiController.build_target(t, b)
		assert_true(target.begins_with("new:"), b)
		assert_false(bool(t.plots[int(target.substr(4))]["inside"]), "%s goes outside" % b)
	for b: String in ["sawmill", "stonemason", "foundry", "mill", "market", "military"]:
		var target: String = AiController.build_target(t, b)
		assert_true(target.begins_with("new:"), b)
		assert_true(bool(t.plots[int(target.substr(4))]["inside"]), "%s goes inside" % b)

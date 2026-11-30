extends GutTest
## Raids & Market v2 (docs/REDESIGN_ECONOMY_SLOTS.md section 12 A-I):
## every raided tile burns, gold theft, raid reward, send costs, multi-target
## raids, outskirts archers and the placement rules.

var rng := RandomNumberGenerator.new()


func before_each() -> void:
	Game.new_game(91)
	Game.paused = true
	Game.ai_enabled = false
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		t.units = {}
		t.stock = {"wood": 50.0, "stone": 50.0, "iron": 50.0, "grain": 50.0, "gold": 30, "silver": 0}
	Game.player_town().units = {"footman": 50}


func after_each() -> void:
	Game.paused = false


func _army(town_id: String, units: Dictionary) -> Army:
	var t: Town = Game.town(town_id)
	Town.add_units(t.units, units)
	return Game.create_army(town_id, units)


func _step_until(cond: Callable, max_seconds: float, dt: float = 0.1) -> float:
	var t: float = 0.0
	while not bool(cond.call()) and t < max_seconds:
		Game.step(dt)
		t += dt
	return t


## Starts the raid at the target's gate, so tests do not walk the whole map.
func _send_at_door(from_town: String, targets: Array, units: Dictionary) -> Army:
	var a: Army = Game.send_raid(from_town, targets, units)
	assert_not_null(a)
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	return a


func test_raid_bug_repro_player_raids_ai_town_and_the_outer_woodcutter_burns() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("woodcutter", 1)
	var plot: int = baron.plots_of("woodcutter")[0]
	var before: Dictionary = Economy.plot_output(baron, plot)
	assert_false(before.is_empty(), "the Woodcutter produces before the raid")
	var a: Army = _send_at_door("player", [{"town_id": "baron", "plot": plot}], {"footman": 8})
	_step_until(func() -> bool: return bool(baron.plots[plot]["burned"]), 200.0)
	assert_true(bool(baron.plots[plot]["burned"]), "the raided outer tile MUST be burned")
	assert_eq(Economy.plot_output(baron, plot), {}, "and produces nothing until repaired")
	assert_eq(Outskirts.field_resource(baron, plot), "wood")
	# Burned is not permanent: the normal repair restores it.
	baron.stock["wood"] = 500.0
	baron.stock["stone"] = 500.0
	Game.clock += 180.0
	assert_true(baron.repair_plot(plot))
	baron.advance_queue(baron.repair_time(plot) + 0.1)
	assert_false(bool(baron.plots[plot]["burned"]))


func test_burn_every_raid_even_with_empty_stock_and_full_carry() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("woodcutter", 1)
	baron.set_level("farm", 1)
	baron.stock = {"wood": 0.0, "stone": 0.0, "iron": 0.0, "grain": 0.0, "gold": 0, "silver": 0}
	var a: Army = _army("player", {"footman": 6})
	# Fill the carry before the first tile: resources cannot be looted, but
	# every tile must still burn.
	a.loot = {"stone": Army.total_carry(a.units)}
	var plot: int = baron.plots_of("farm")[0]
	assert_true(Game.issue_raid(a.id, [{"town_id": "baron", "plot": plot}]))
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	_step_until(func() -> bool: return bool(baron.plots[plot]["burned"]), 200.0)
	assert_true(bool(baron.plots[plot]["burned"]), "an empty, unlootable tile still burns")
	assert_false(a.loot.has("wood"))
	assert_eq(int(a.raid.get("i", 0)), 1, "the raid reached its first tile instead of ending on carry")


func test_gold_payout_is_base_plus_eight_percent_scaled_by_reward() -> void:
	var baron: Town = Game.town("baron")
	for b: String in ["woodcutter", "quarry", "farm"]:
		baron.set_level(b, 1)
	baron.stock = {"wood": 0.0, "stone": 0.0, "iron": 0.0, "grain": 0.0, "gold": 100, "silver": 0}
	var targets: Array = []
	var raidable: Array[int] = Outskirts.raidable_plots(baron)
	for i: int in 3:
		targets.append({"town_id": "baron", "plot": raidable[i]})
	var preview: Dictionary = Game.raid_preview("player", "baron", {"footman": 10}, [int(targets[0]["plot"]), int(targets[1]["plot"]), int(targets[2]["plot"])])
	assert_eq(int(preview["reward_pct"]), 100, "preview uses the current reward")
	assert_eq(int((preview["expected_loot"] as Dictionary).get("gold", 0)), 340, "preview matches the actual payout")
	assert_eq(int(preview["send_cost_silver"]), 40, "preview shows the launch cost")
	var a: Army = _send_at_door("player", targets, {"footman": 10})
	_step_until(func() -> bool: return a.order == Army.Order.RETURN or not Game.armies.has(a), 300.0)
	# The first raid earns the current 100% reward; its arrival then records
	# the raid suffered (reward becomes 80 for later visits).
	# Per tile: 40s base + 8% of the current treasury, at the 100% reward.
	# (40+80) + (40+73) + (40+67) = 340.
	assert_eq(int(a.loot.get("gold", 0)), 340, "base plus 8% per tile at 100% reward")
	assert_eq(Treasury.total_silver(baron), 780, "never negative, taken from the current treasury")
	assert_eq(Game.raid_reward_pct("baron"), 80, "the arrival drops the reward for later raids")


func test_gold_payout_still_creates_the_base_when_the_defender_is_broke() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("woodcutter", 1)
	baron.stock = {"wood": 0.0, "stone": 0.0, "iron": 0.0, "grain": 0.0, "gold": 0, "silver": 0}
	var plot: int = baron.plots_of("woodcutter")[0]
	var a: Army = _send_at_door("player", [{"town_id": "baron", "plot": plot}], {"footman": 6})
	_step_until(func() -> bool: return bool(baron.plots[plot]["burned"]), 200.0)
	assert_eq(int(a.loot.get("gold", 0)), 40, "the created base is paid even when the defender is broke")
	assert_eq(Treasury.total_silver(baron), 0)
	assert_true(bool(baron.plots[plot]["burned"]), "still burns a broke town")


func test_raid_reward_drops_per_raid_floors_at_20_and_recovers_after_300s() -> void:
	assert_eq(Game.raid_reward_pct("baron"), 100)
	for i: int in 3:
		Game._note_raid_suffered("baron")
	assert_eq(Game.raid_reward_pct("baron"), 40, "three raids in the window")
	for i: int in 5:
		Game._note_raid_suffered("baron")
	assert_eq(Game.raid_reward_pct("baron"), 20, "floor 20%")
	assert_eq(Game.raid_reward_pct("player"), 100, "per owner")
	Game.clock += 301.0
	assert_eq(Game.raid_reward_pct("baron"), 100, "old raids age out")


func test_send_cost_charged_blocked_and_not_refunded_on_recall() -> void:
	var p: Town = Game.player_town()
	var cost: int = Game.send_cost_silver({"footman": 5}, Army.Mode.RAID)
	assert_eq(cost, 30, "20s base + 2s per unit")
	var add: int = Game.send_cost_silver({"trained_footman": 10}, Army.Mode.CAPTURE)
	assert_eq(add, 200, "150s base + 5s per unit")
	var gold: int = Treasury.total_silver(p)
	var a: Army = Game.send_army("player", "baron", {"footman": 5}, Army.Mode.RAID)
	assert_not_null(a)
	assert_eq(Treasury.total_silver(p), gold - cost, "paid at launch")
	assert_true(Game.recall_army(a.id))
	assert_eq(Treasury.total_silver(p), gold - cost, "recall does not refund it")
	p.stock["gold"] = 0
	p.stock["silver"] = 0
	assert_null(Game.send_army("player", "baron", {"footman": 5}, Army.Mode.RAID))
	assert_eq(Game.send_block_reason("player", "baron", {"footman": 5}, Army.Mode.RAID),
		"Needs %s" % Currency.format(cost))
	# Formed armies obey the same rule.
	p.stock["gold"] = 0
	p.stock["silver"] = 0
	Town.add_units(p.units, {"footman": 5})
	var formed: Army = Game.create_army("player", {"footman": 5})
	assert_eq(Game.order_block_reason(formed.id, Army.Order.RAID, "baron"),
		"Needs %s" % Currency.format(cost))
	assert_false(Game.issue_order(formed.id, Army.Order.RAID, "baron"))


func test_multi_target_raid_visits_two_towns_and_burns_both() -> void:
	var baron: Town = Game.town("baron")
	var warlord: Town = Game.town("warlord")
	baron.set_level("woodcutter", 1)
	warlord.set_level("farm", 1)
	var b_plot: int = baron.plots_of("woodcutter")[0]
	var w_plot: int = warlord.plots_of("farm")[0]
	var targets: Array = [
		{"town_id": "baron", "plot": b_plot},
		{"town_id": "warlord", "plot": w_plot},
	]
	var gold: int = Treasury.total_silver(Game.player_town())
	var a: Army = Game.send_raid("player", targets, {"footman": 10})
	assert_not_null(a)
	assert_eq(gold - Treasury.total_silver(Game.player_town()), Game.send_cost_silver(a.units, Army.Mode.RAID),
		"the send cost is paid once for the whole list")
	a.travelled = a.path_length - 0.01
	Game.step(0.1)
	_step_until(func() -> bool: return bool(baron.plots[b_plot]["burned"]) and bool(warlord.plots[w_plot]["burned"]), 600.0)
	assert_true(bool(baron.plots[b_plot]["burned"]), "first town's tile")
	assert_true(bool(warlord.plots[w_plot]["burned"]), "second town's tile after walking the roads")
	assert_eq(Game.raid_reward_pct("baron"), 80, "one raid suffered at baron")
	assert_eq(Game.raid_reward_pct("warlord"), 80, "one raid suffered at warlord")
	_step_until(func() -> bool: return a.order == Army.Order.RETURN or not Game.armies.has(a), 300.0)
	assert_eq(a.order, Army.Order.RETURN, "then goes home")


func test_archers_shoot_raiders_without_a_wall_and_a_raid_without_archers_loses_nothing() -> void:
	var baron: Town = Game.town("baron")
	baron.set_level("woodcutter", 1)
	baron.set_level("farm", 1)
	baron.stock = {"wood": 200.0, "stone": 200.0, "iron": 200.0, "grain": 200.0, "gold": 200, "silver": 0}
	# No Wall, but a garrison of bowmen.
	baron.units = {"bowman": 80}
	var plot: int = baron.plots_of("woodcutter")[0]
	var a: Army = _send_at_door("player", [{"town_id": "baron", "plot": plot}], {"footman": 10})
	_step_until(func() -> bool: return not Game.armies.has(a) or a.size() < 10, 200.0)
	assert_true(not Game.armies.has(a) or a.size() < 10, "garrison archers kill raiders with no Wall")

	# Same raid with an empty garrison: nothing is lost in the outskirts.
	var warlord: Town = Game.town("warlord")
	warlord.units = {}
	warlord.set_level("farm", 1)
	var plot2: int = warlord.plots_of("farm")[0]
	var b: Army = _send_at_door("player", [{"town_id": "warlord", "plot": plot2}], {"footman": 6})
	var before: Dictionary = b.units.duplicate()
	_step_until(func() -> bool: return bool(warlord.plots[plot2]["burned"]), 200.0)
	assert_eq(b.units, before, "a raid without defending archers loses no units")
	assert_almost_eq(b.wounds, 0.0, 0.001)


func test_placement_rules_for_player_and_ai() -> void:
	var t: Town = Game.player_town()
	var outside: int = t.outside_plots()[0]
	var inside: int = 0
	t.stock = {"wood": 500.0, "stone": 500.0, "iron": 500.0, "grain": 500.0, "gold": 500, "silver": 0}
	assert_eq(t.build_block_reason(outside, "barracks"), "Raw production only outside the walls")
	assert_eq(t.build_block_reason(inside, "woodcutter"), "Production goes outside the walls")
	assert_eq(t.build_block_reason(outside, "woodcutter"), "")
	assert_eq(t.build_block_reason(inside, "barracks"), "")
	assert_false(Game.request_build("player", outside, "barracks"))
	assert_true(Game.request_build("player", outside, "quarry"))
	assert_true(Game.request_build("player", inside, "market"))
	t.advance_queue(1000.0)
	# AI planner uses the same rule.
	t.set_level("town_hall", 2)
	var ai := AiController.new("player_ai", "baron")
	var target: String = AiController.build_target(t, "sawmill")
	assert_true(target.begins_with("new:"), "the AI plans a new Sawmill")
	var idx: int = int(target.substr(4))
	assert_true(bool(t.plots[idx]["inside"]), "the AI puts the Sawmill inside")
	var raw_target: String = AiController.build_target(t, "woodcutter")
	assert_true(raw_target.begins_with("new:"), "the AI plans a new Woodcutter")
	assert_false(bool(t.plots[int(raw_target.substr(4))]["inside"]), "and raw production outside")


func test_repair_time_is_the_remaining_share_of_the_town_hall_downtime() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.set_level("iron_mine", 3)
	var plot: int = t.plots_of("iron_mine")[0]
	assert_eq(Town.level_time("iron_mine", 3), 153.0)
	assert_almost_eq(t.repair_time(plot), 72.0, 0.001, "TH1: 40% of the 180s TH2 build time")
	t.set_level("town_hall", 2)
	assert_almost_eq(t.repair_time(plot), 144.0, 0.001, "TH2: 40% of the 360s TH3 build time")
	var downtime: Dictionary = Defs.econ("raid_downtime")
	assert_eq(String(downtime.get("match", "")), "town_hall_next_level")
	assert_eq(float(downtime.get("mult", 0.0)), 1.0)
	assert_eq(float(downtime.get("smoulder_share", 0.0)), 0.6)
	assert_false(downtime.has("smoulder_s"), "no separate smoulder constant")
	assert_false(downtime.has("repair_min_s"), "no separate repair constant")


func test_ai_pays_send_costs_and_skips_unprofitable_raids() -> void:
	var baron: Town = Game.town("baron")
	var ai: AiController = Game.ai["baron"]
	Game.clock = float(Defs.ai["player_grace_period"]) + 1.0
	baron.units = {"footman": 30}
	baron.stock["gold"] = 50
	baron.stock["silver"] = 0
	var gold: int = Treasury.total_silver(baron)
	var cost: int = Game.send_cost_silver({"footman": 10}, Army.Mode.RAID)
	var a: Army = ai.order_army(baron, {"footman": 10}, Army.Order.RAID, "player")
	assert_not_null(a)
	assert_eq(Treasury.total_silver(baron), gold - cost, "the AI pays the same launch cost")
	# A target with no outer buildings has no loot, so a raid is not worth it.
	var player: Town = Game.player_town()
	player.units = {}
	var force: Dictionary = {"trained_footman": 30}
	var plans: Array[Dictionary] = ai.attack_plans(baron, force)
	for plan: Dictionary in plans:
		assert_false(int(plan["mode"]) == Army.Mode.RAID and String(plan["target"]) == "player",
			"unprofitable empty raid is skipped")


func test_wall_level_bonus_and_defend_outskirts_archers_add_damage() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.units = {"bowman": 10}
	var open: float = Outskirts.wall_archer_dps(t, "footman")
	assert_gt(open, 0.0, "garrison archers fire with no Wall")
	t.levels["wall"] = 2
	var walled: float = Outskirts.wall_archer_dps(t, "footman")
	assert_almost_eq(walled, open * 1.30, 0.001, "+15% damage per Wall level")
	var extra: float = Outskirts.wall_archer_dps(t, "footman", {"bowman": 5})
	assert_gt(extra, walled, "DEFEND_OUTSKIRTS / DEFEND_WALLS bowmen add their damage")


func test_ai_trains_and_keeps_bowmen_after_two_raids() -> void:
	var t: Town = Game.town("baron")
	t.units = {}
	t.set_level("archery_range", 1)
	t.set_level("farm", 3)
	t.stock["grain"] = 300.0
	t.stock["wood"] = 500.0
	t.stock["iron"] = 500.0
	t.stock["gold"] = 100
	t.stock["silver"] = 0
	Game._note_raid_suffered("baron")
	Game._note_raid_suffered("baron")
	var ai: AiController = Game.ai["baron"]
	assert_eq(ai.spend_train(t), "bowman", "two recent raids prioritise bowmen")
	var queued: Array = t.training.get("archery_range", [])
	assert_false(queued.is_empty(), "the bowman batch is queued")
	assert_eq(String(queued[0]["unit"]), "bowman")
	t.units = {"footman": 20, "bowman": 8}
	var force: Dictionary = ai.strike_force(t)
	assert_false(force.has("bowman"), "and the bowmen stay in the garrison")


func test_reinforcements_walking_to_a_raiding_army_pay_nothing() -> void:
	var p: Town = Game.player_town()
	p.stock["gold"] = 30
	p.stock["silver"] = 0
	var a: Army = Game.send_army("player", "baron", {"footman": 5}, Army.Mode.RAID)
	assert_not_null(a)
	var after_launch: int = Treasury.total_silver(p)
	Game._spawn_walker(p, a, {"bowman": 1})
	assert_eq(Treasury.total_silver(p), after_launch, "a walking reinforcement is free")


func test_gold_does_not_consume_carry_capacity() -> void:
	var a: Army = _army("player", {"footman": 4})
	var full: float = Army.total_carry(a.units)
	assert_almost_eq(a.carry_left(), full, 0.001)
	a.loot = {"gold": 500.0, "wood": full}
	assert_almost_eq(a.carry_left(), 0.0, 0.001, "resources fill the carry")
	a.loot = {"gold": 500.0}
	assert_almost_eq(a.carry_left(), full, 0.001, "silver ignores carry")

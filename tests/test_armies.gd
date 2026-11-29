extends GutTest

const Runner := preload("res://tests/sim_runner.gd")
## Armies, marching, recall, the battle resolver, raids and captures (GDD 5).


func before_each() -> void:
	Game.new_game(7)
	# These tests were written for a 6-footman garrison (E1 starts with 4).
	for id: String in Game.town_order:
		(Game.towns[id] as Town).units = {"footman": 6}
	Game.paused = true


func after_all() -> void:
	Game.paused = false


func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 11
	return r


func test_path_and_eta() -> void:
	var a := Army.create(1, "player", "player", "fort_west", Army.Mode.RAID, {"footman": 6}, Game.roads)
	assert_eq(a.path, ["player", "wp_sw", "fort_west"] as Array[String])
	assert_almost_eq(a.speed, 5.0 * float(Defs.mil("march_speed_scale")), 0.0001)
	assert_almost_eq(a.eta(), a.path_length / a.speed, 0.001)
	a.advance(10.0)
	assert_almost_eq(a.eta(), (a.path_length - a.speed * 10.0) / a.speed, 0.001)


func test_neighbour_march_takes_60_to_120_seconds() -> void:
	var a := Army.create(1, "player", "player", "baron", Army.Mode.RAID, {"footman": 1}, Game.roads)
	assert_between(a.eta(), 60.0, 120.0)


func test_speed_is_slowest_unit() -> void:
	var scale: float = float(Defs.mil("march_speed_scale"))
	assert_almost_eq(Army.march_speed({"footman": 3, "bowman": 2}), 5.0 * scale, 0.0001)
	assert_almost_eq(Army.march_speed({"bowman": 2, "catapult": 1}), 3.0 * scale, 0.0001)


func test_send_army_removes_units_and_ticks() -> void:
	var a: Army = Game.send_army("player", "baron", {"footman": 4}, Army.Mode.RAID)
	assert_not_null(a)
	assert_eq(int(Game.player_town().units["footman"]), 2)
	assert_eq(int(Game.player_town().away["footman"]), 4)
	# Away units still cost pop and upkeep.
	assert_almost_eq(Economy.upkeep(Game.player_town()), 0.6, 0.001)
	Game.step(10.0)
	assert_gt(a.progress(), 0.0)
	assert_null(Game.send_army("player", "baron", {"footman": 3}, Army.Mode.RAID))
	assert_eq(Game.send_block_reason("player", "player", {"footman": 1}, Army.Mode.RAID), "Already there")


func test_recall_allowed_before_75_percent_and_walks_back() -> void:
	var a: Army = Game.send_army("player", "baron", {"footman": 6}, Army.Mode.RAID)
	var walked: float = a.path_length * 0.5
	Game.step(walked / a.speed)
	assert_true(a.can_recall())
	assert_true(Game.recall_army(a.id))
	assert_eq(a.mode, Army.Mode.RETURN)
	assert_eq(a.target, "player")
	assert_almost_eq(a.eta(), walked / a.speed, 0.01)
	assert_true(Game.roads.position_along(a.path, a.travelled).distance_to(
		Game.roads.position_along(Game.roads.shortest_path("player", "baron"), walked)) < 0.01)
	Game.step(a.eta() + 0.1)
	assert_eq(Game.armies.size(), 0)
	assert_eq(int(Game.player_town().units["footman"]), 6)
	assert_true(Game.player_town().away.is_empty())


func test_recall_refused_at_75_percent() -> void:
	var a: Army = Game.send_army("player", "baron", {"footman": 6}, Army.Mode.RAID)
	a.travelled = a.path_length * 0.75
	assert_false(a.can_recall())
	assert_eq(a.recall_block_reason(), "Too close to recall (75%)")
	assert_false(Game.recall_army(a.id))


func test_return_merges_units_and_loot() -> void:
	var t: Town = Game.player_town()
	t.units.erase("footman")
	t.away = {"footman": 3}
	var a := Army.create(99, "player", "baron", "player", Army.Mode.RETURN, {"footman": 3}, Game.roads)
	a.origin = "player"
	a.loot = {"wood": 5.0, "gold": 2.0}
	Game.armies.append(a)
	var wood: float = float(t.stock["wood"])
	Game.step(a.eta() + 0.1)
	assert_eq(int(t.units["footman"]), 3)
	assert_true(t.away.is_empty())
	assert_gt(float(t.stock["wood"]), wood + 4.0)
	assert_eq(Game.armies.size(), 0)


func test_raid_loot_respects_carry_and_gold_share() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.stock = {"wood": 100.0, "stone": 100.0, "iron": 100.0, "grain": 100.0, "gold": 40.0}
	var loot: Dictionary = War.take_loot(t, 24.0)
	assert_eq(float(loot["gold"]), 10.0)
	var total: float = 0.0
	for r: String in loot:
		total += float(loot[r])
	assert_true(total <= 24.0)
	assert_eq(float(loot["wood"]), 3.0)
	assert_eq(float(t.stock["wood"]), 97.0)
	assert_eq(float(t.stock["gold"]), 30.0)


func test_raid_gold_capped_at_25_percent_with_huge_carry() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.stock = {"wood": 100.0, "stone": 0.0, "iron": 0.0, "grain": 0.0, "gold": 100.0}
	var loot: Dictionary = War.take_loot(t, 100000.0)
	assert_eq(float(loot["gold"]), 25.0)
	assert_eq(float(loot["wood"]), 100.0)


func test_storehouse_level_1_is_not_a_hideout() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.stock = {"wood": 100.0, "stone": 0.0, "iron": 0.0, "grain": 0.0, "gold": 0.0}
	t.set_level("storehouse", 1)
	assert_eq(float(War.take_loot(t, 100000.0)["wood"]), 100.0)


func test_hideout_protects_15_percent() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.stock = {"wood": 100.0, "stone": 0.0, "iron": 0.0, "grain": 0.0, "gold": 0.0}
	t.set_level("storehouse", 2)
	var loot: Dictionary = War.take_loot(t, 100000.0)
	assert_eq(float(loot["wood"]), 85.0)
	assert_eq(float(t.stock["wood"]), 15.0)


func test_burn_hits_outside_buildings_only_and_repair_costs_half() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.set_level("town_hall", 3)
	t.set_level("barracks", 2)
	t.set_level("farm", 1)
	t.set_level("iron_mine", 3)
	var mine: int = t.plots_of("iron_mine")[0]
	assert_true(bool(t.plots[t.plots_of("barracks")[0]]["inside"]))
	var burned: Array[int] = War.burn_fields(t, 5)
	assert_eq(burned.size(), 2, "only the two outside buildings")
	assert_eq(burned[0], mine, "highest level first")
	assert_false(bool(t.plots[t.plots_of("barracks")[0]]["burned"]), "inside buildings are safe")
	assert_eq(float(Economy.production(t)["iron"]), 0.0, "burned: produces nothing")
	assert_eq(float(Economy.production(t)["grain"]), 0.0)
	assert_eq(t.level("iron_mine"), 0, "a burned building does not count")
	# Last upgrade of an Iron Mine L3: 150/120/40/30 -> half, gold included.
	assert_eq(t.repair_cost(mine), {"wood": 75.0, "stone": 60.0, "iron": 20.0, "gold": 15.0})
	assert_almost_eq(t.repair_time(mine), 45.0, 0.001, "half of 90 s")
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = 500.0
	assert_true(t.repair_plot(mine))
	assert_eq(float(t.stock["gold"]), 485.0)
	assert_false(t.repair_plot(mine), "already repairing")
	assert_eq(t.upgrade_block_reason(Town.plot_target(mine)), "Repairing")
	t.advance_queue(44.0)
	assert_true(bool(t.plots[mine]["burned"]))
	t.advance_queue(1.5)
	assert_false(bool(t.plots[mine]["burned"]))
	assert_almost_eq(float(Economy.production(t)["iron"]), 14.0 * 1.25, 0.001, "produces again")
	assert_eq(int(t.plots[mine]["level"]), 3, "repair keeps the level")


func test_capture_lowers_every_building_one_level_to_l1() -> void:
	var t: Town = Town.create_start("x", "X", "baron", Color.RED)
	t.set_level("town_hall", 3)
	t.set_level("wall", 1)
	t.set_level("barracks", 3)
	t.set_level("farm", 1)
	t.start_build(t.free_plot(), "market")
	War.apply_capture(t, "player", Color.BLUE, {"footman": 10})
	assert_eq(t.level("town_hall"), 2)
	assert_eq(t.level("wall"), 1)
	assert_eq(t.level("barracks"), 2)
	assert_eq(t.level("farm"), 1, "never below L1")
	assert_eq(t.count_of("market"), 0, "an unfinished building is lost")
	assert_eq(t.queue.size(), 0)


func test_raid_end_to_end_with_burn() -> void:
	# Legacy send_army RAID = RAID order: loots and burns the outskirts fields
	# (Phase B1), the garrison behind the walls is not fought.
	var t: Town = Game.player_town()
	t.units = {"trained_footman": 30}
	var baron: Town = Game.town("baron")
	for b: String in ["woodcutter", "farm", "quarry"]:
		baron.set_level(b, 1)
	baron.set_level("barracks", 1)
	var a: Army = Game.send_army("player", "baron", {"trained_footman": 30}, Army.Mode.RAID, true)
	assert_true(a.burn_fields)
	assert_eq(a.order, Army.Order.RAID)
	var garrison: int = baron.unit_count()
	var guard: int = 0
	while a.mode != Army.Mode.RETURN and guard < 4000:
		Game.step(0.1)
		guard += 1
	assert_eq(a.mode, Army.Mode.RETURN)
	assert_eq(baron.unit_count(), garrison, "outskirts raid leaves the garrison alone")
	assert_false(a.loot.is_empty())
	var burned: int = 0
	for plot: Dictionary in baron.plots:
		if plot["burned"]:
			burned += 1
			assert_false(bool(plot["inside"]), "only outside buildings burn")
	assert_between(burned, 1, int(Defs.mil("raid_max_fields")))
	var loot_wood: float = float(a.loot.get("wood", 0.0))
	var wood_before: float = float(t.stock["wood"])
	Game.step(a.eta() + 0.1)
	assert_true(t.units.has("trained_footman"))
	assert_gt(float(t.stock["wood"]), wood_before + loot_wood - 1.0)
	assert_true(Game.events.size() > 0)


func test_capture_transfers_ownership_with_penalty() -> void:
	var t: Town = Game.player_town()
	t.units = {"trained_footman": 40}
	var baron: Town = Game.town("baron")
	baron.set_level("barracks", 3)
	baron.stock["wood"] = 50.0
	var a: Army = Game.send_army("player", "baron", {"trained_footman": 40}, Army.Mode.CAPTURE)
	Game.step(a.eta() - 0.01)
	# The wall assault is a live siege, then the 60 s capture ring.
	var wood: float = 0.0
	var t0: float = Game.clock
	while baron.owner != "player" and Game.clock - t0 < 900.0:
		wood = float(baron.stock["wood"])
		Game.step(0.1)
	assert_gt(Game.clock - t0, float(Defs.mil("capture_time")), "siege + capture ring take game time")
	assert_eq(baron.owner, "player")
	assert_eq(baron.level("barracks"), 2)
	assert_eq(baron.level("town_hall"), 1, "Town Hall stays at its minimum")
	assert_almost_eq(float(baron.stock["wood"]), floorf(wood / 2.0), 2.0)
	assert_gte(baron.unit_count(), 10)
	assert_true(t.away.is_empty())
	assert_eq(Game.armies.size(), 0)


func test_capture_clears_old_owner_away_and_resets_production() -> void:
	var t: Town = Game.player_town()
	t.units = {"trained_footman": 40}
	var baron: Town = Game.town("baron")
	# A Hard-AI town with stale away units and a stale fort bonus.
	baron.away = {"footman": 7}
	baron.production_mult = 1.25
	baron.production_bonus = 0.77
	var a: Army = Game.send_army("player", "baron", {"trained_footman": 40}, Army.Mode.CAPTURE)
	Game.step(a.eta() + 0.1)
	var t0: float = Game.clock
	while baron.owner != "player" and Game.clock - t0 < 900.0:
		Game.step(0.1)
	assert_eq(baron.owner, "player")
	assert_true(baron.away.is_empty(), "old-owner away units cleared")
	assert_almost_eq(baron.production_mult, 1.0, 0.0001, "player capture resets the Hard-AI multiplier")
	var forts: int = 0
	for f: String in Game.forts:
		if (Game.forts[f] as Town).owner == "player":
			forts += 1
	assert_almost_eq(baron.production_bonus, float(Defs.mil("fort_production_bonus")) * forts, 0.0001,
		"fort production bonus recomputed on every capture")
	var expected_upkeep: float = 0.0
	for u: String in baron.units:
		expected_upkeep += float(Defs.unit(u).get("upkeep", 0)) * int(baron.units[u])
	assert_almost_eq(Economy.upkeep(baron), expected_upkeep, 0.001, "no old away units in upkeep")
	var expected_pop: int = 0
	for b: String in baron.levels:
		expected_pop += int(baron.levels[b])
	expected_pop *= int(Defs.econ("pop_per_building_level"))
	expected_pop += Town.count_units(baron.units) * int(Defs.econ("pop_per_unit"))
	assert_eq(Economy.population(baron), expected_pop, "no old away units in population")


func test_capture_with_too_few_survivors_walks_home() -> void:
	var t: Town = Game.player_town()
	t.units = {"trained_footman": 8}
	var a: Army = Game.send_army("player", "baron", {"trained_footman": 8}, Army.Mode.CAPTURE)
	Game.step(a.eta() + 0.1)
	var t0: float = Game.clock
	while Game.armies.has(a) and a.mode != Army.Mode.RETURN and Game.clock - t0 < 900.0:
		Game.step(0.5)
	assert_eq(Game.town("baron").owner, "baron")
	assert_eq(a.mode, Army.Mode.RETURN)


func test_forts_have_garrison_and_give_production_bonus() -> void:
	var fort: Town = Game.site("fort_west")
	assert_true(fort.is_fort)
	assert_eq(fort.unit_count(), 20)
	assert_eq(fort.level("wall"), 2)
	assert_eq(fort.owner, "neutral")
	var t: Town = Game.player_town()
	t.set_level("woodcutter", 1)
	var base: float = float(Economy.production(t)["wood"])
	t.units = {"trained_footman": 50}
	var a: Army = Game.send_army("player", "fort_west", {"trained_footman": 50}, Army.Mode.CAPTURE)
	Game.step(a.eta() + 0.1)
	var t0: float = Game.clock
	while fort.owner != "player" and Game.clock - t0 < 900.0:
		Game.step(0.5)
	assert_eq(fort.owner, "player")
	assert_almost_eq(t.production_bonus, 0.1, 0.0001)
	assert_almost_eq(float(Economy.production(t)["wood"]), base * 1.1, 0.001)


func test_resolver_interface_and_wall_bonus() -> void:
	var def_town: Town = Town.create_start("d", "D", "baron", Color.RED)
	var r: BattleResult = Runner.resolve({"footman": 10}, null, {"footman": 8}, def_town, {"rng": _rng()})
	assert_true(r.attacker_won)
	assert_eq(int(r.defender_losses["footman"]), 8)
	assert_gt(int(r.attacker_losses.get("footman", 0)), 0)
	assert_lt(int(r.attacker_losses.get("footman", 0)), 10)
	def_town.set_level("wall", 5)
	# Phase 3: footmen can't hack a Wall L5 gate, so the assault stalls.
	var r2: BattleResult = Runner.resolve({"footman": 6}, null, {"footman": 5}, def_town, {"rng": _rng(), "mode": Army.Mode.CAPTURE})
	assert_false(r2.attacker_won, "Wall L5 gives +50%")


func test_capture_against_wall_3_needs_siege_engine() -> void:
	var def_town: Town = Town.create_start("d", "D", "baron", Color.RED)
	def_town.set_level("wall", 3)
	var ctx: Dictionary = {"rng": _rng(), "mode": Army.Mode.CAPTURE}
	var r: BattleResult = Runner.resolve({"trained_footman": 50}, null, {"footman": 2}, def_town, ctx)
	assert_false(r.attacker_won)
	assert_eq(r.note, "Wall L3 needs a Siege Engine")
	var r2: BattleResult = Runner.resolve({"trained_footman": 50, "siege_engine": 1}, null, {"footman": 2}, def_town, ctx)
	assert_true(r2.attacker_won)

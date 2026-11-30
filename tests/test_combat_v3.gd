extends GutTest
## Combat v3 (issue #161): commanders, veterancy, terrain and morale cascades
## (data/commanders.json, data/terrain.json).


func before_each() -> void:
	Game.new_game(31)
	Game.paused = true
	Game.ai_enabled = false
	Game.player_town().research[Game.MILITARY_INTEL] = 1
	for id: String in Game.town_order:
		(Game.towns[id] as Town).units = {}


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


func _cmd(traits: Array[String], level: int = 1) -> Commander:
	var c := Commander.new()
	c.name = "Sir Test"
	c.traits = traits
	c.level = level
	return c


## Runs a bare sim to the end and returns it.
func _run(sim: BattleSim, max_t: float = 200.0) -> BattleSim:
	while not sim.finished and sim.time < max_t:
		sim.step()
	return sim


## Mirror fight on the road; `setup` tweaks the sim before it starts.
func _mirror(seed_value: int, units: Dictionary, setup: Callable) -> BattleSim:
	var sim: BattleSim = BattleSim.create(units, null, units, null, BattleSim.Context.ROAD, seed_value)
	setup.call(sim)
	return _run(sim)


# --- Data ------------------------------------------------------------------

func test_data_files_load_and_reference_real_ids() -> void:
	assert_false(Defs.commanders.is_empty(), "data/commanders.json loads")
	assert_false(Defs.terrain.is_empty(), "data/terrain.json loads")
	for t: String in ["shieldbearer", "hawkeye", "raider", "siegewright", "iron_will", "reckless"]:
		assert_true(Commander.valid_trait(t), "trait %s" % t)
	for t: String in ["open", "forest", "hill", "ford", "bridge"]:
		assert_true(Terrain.valid(t), "terrain %s" % t)
	for n: String in (Defs.terrain["nodes"] as Dictionary):
		assert_true(Game.roads.nodes.has(n), "terrain node %s is on the map" % n)
		assert_true(Terrain.valid(Terrain.of_node(n)))
	for k: String in (Defs.terrain["edges"] as Dictionary):
		var ab: PackedStringArray = k.split("|")
		assert_true(Game.roads.adjacency.get(ab[0], []).has(ab[1]), "terrain edge %s is a road" % k)
	assert_eq(Terrain.of_edge("wp_s_in", "wp_s"), "ford", "edges match either way round")
	assert_eq(Terrain.of_node("wp_w"), "hill")


# --- Commanders ------------------------------------------------------------

func test_generated_commanders_are_named_with_one_or_two_traits() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var seen: Dictionary = {}
	for i: int in 40:
		var c: Commander = Commander.generate(i, "player", "player", rng, seen)
		assert_between(c.traits.size(), 1, 2)
		assert_false(c.traits.has("reckless") and c.traits.has("shieldbearer"), "no clashing pair")
		assert_false(seen.has(c.name), "names are unique")
		seen[c.name] = true
		assert_eq(c.name.split(" ").size() >= 2, true)
	rng.seed = 4
	var again: Commander = Commander.generate(0, "player", "player", rng, {})
	rng.seed = 4
	assert_eq(Commander.generate(0, "player", "player", rng, {}).name, again.name, "deterministic for a seed")


func test_xp_levels_trait_pick_and_max_level() -> void:
	var c: Commander = _cmd(["hawkeye"])
	assert_eq(c.level, 1)
	assert_eq(c.add_xp(Commander.xp_for_level(2)), 1)
	assert_eq(c.level, 2)
	assert_false(c.trait_pick_pending)
	c.add_xp(Commander.xp_for_level(3) - c.xp)
	assert_eq(c.level, 3)
	assert_true(c.trait_pick_pending, "a new trait at level 3")
	assert_false(c.pick_trait("hawkeye"), "cannot re-learn a trait")
	assert_true(c.pick_trait("iron_will"))
	assert_eq(c.traits, ["hawkeye", "iron_will"] as Array[String])
	assert_false(c.trait_pick_pending)
	c.add_xp(100000.0)
	assert_eq(c.level, Commander.max_level(), "max level 5")
	assert_gt(c.battle_xp(true, 10), c.battle_xp(false, 10), "wins teach more")
	assert_gt(_cmd(["drillmaster"]).battle_xp(true, 0), _cmd(["hawkeye"]).battle_xp(true, 0))


func test_wounds_heal_and_death_is_final() -> void:
	var c: Commander = _cmd(["raider"])
	c.wound(10.0)
	assert_false(c.is_ready())
	assert_false(c.heal(5.0))
	assert_true(c.heal(5.0), "fit again")
	assert_true(c.is_ready())
	c.kill("Greywatch")
	assert_false(c.is_alive())
	assert_eq(c.fate, "Sir Test fell at Greywatch")
	assert_eq(c.add_xp(500.0), 0, "the dead don't level")


func test_player_gets_one_free_commander_more_cost_gold() -> void:
	var t: Town = Game.player_town()
	var a: Army = _army("player", {"footman": 6})
	assert_not_null(a.commander, "free commander when the first army forms")
	assert_eq(a.commander.army_id, a.id)
	var b: Army = _army("player", {"footman": 4})
	assert_null(b.commander, "the second one must be hired")
	t.set_level("military", 1)
	var cost: int = Game.commander_hire_cost("player")
	assert_gt(cost, 0)
	Treasury.add(t, cost + 5)
	var gold_before: int = Treasury.gold(t)
	var c: Commander = Game.hire_commander("player")
	assert_not_null(c)
	assert_eq(Treasury.gold(t), gold_before - cost)
	assert_eq(b.commander, c, "a hired commander takes the army without one")
	assert_gt(Game.commander_hire_cost("player"), cost, "each hire costs more")


func test_ai_armies_get_commanders() -> void:
	for id: String in ["baron", "warlord", "merchant"]:
		var a: Army = _army(id, {"footman": 6})
		assert_not_null(a.commander, "%s army has a commander" % id)
		assert_eq(a.commander.owner, Game.town(id).owner)


func test_assign_and_disband_return_commander_to_reserve() -> void:
	var a: Army = _army("player", {"footman": 6})
	var c: Commander = a.commander
	var b: Army = _army("player", {"spearman": 4})
	assert_true(Game.assign_commander(c.id, b.id))
	assert_null(a.commander)
	assert_eq(b.commander, c)
	assert_true(Game.disband_army(b.id))
	assert_eq(c.army_id, -1, "back in the reserve")
	var d: Army = _army("player", {"footman": 3})
	assert_eq(d.commander, c, "a new army takes the reserve commander")


func test_raider_marches_faster() -> void:
	var a: Army = _army("player", {"footman": 6})
	a.commander = _cmd(["hawkeye"])
	var base: float = a.stance_march_mult()
	a.commander = _cmd(["raider"])
	assert_almost_eq(a.stance_march_mult(), base * 1.1, 0.001)
	a.commander.wound(30.0)
	assert_almost_eq(a.stance_march_mult(), base, 0.001, "a wounded commander does not lead")


func test_trait_mods_reach_the_soldiers() -> void:
	var sim := BattleSim.new(BattleSim.Context.ROAD, 0, 3)
	sim.deploy({"bowman": 4, "footman": 4}, null, BattleSim.ATTACKER)
	sim.deploy({"bowman": 4, "footman": 4}, null, BattleSim.DEFENDER)
	sim.apply_army_mods(BattleSim.ATTACKER, -99, _cmd(["hawkeye", "shieldbearer"]).battle_mods())
	sim.set_team_stance(BattleSim.ATTACKER, "defensive")
	sim.set_team_stance(BattleSim.DEFENDER, "defensive")
	var a_bow: BattleSim.Soldier = null
	var d_bow: BattleSim.Soldier = null
	var a_foot: BattleSim.Soldier = null
	var d_foot: BattleSim.Soldier = null
	var guards: int = 0
	for s: BattleSim.Soldier in sim.soldiers:
		if s.bodyguard:
			guards += 1
		if s.unit == "bowman":
			if s.team == 0:
				a_bow = s
			else:
				d_bow = s
		elif s.team == 0:
			a_foot = s
		else:
			d_foot = s
	assert_eq(guards, 1, "one bodyguard carries the commander")
	assert_gt(a_bow.reach, d_bow.reach, "Hawkeye: +range")
	assert_gt(a_bow.accuracy, d_bow.accuracy, "Hawkeye: +accuracy")
	assert_lt(a_foot.taken_melee, d_foot.taken_melee, "Shieldbearer: stronger Shield Wall")
	var sw := BattleSim.new(BattleSim.Context.ROAD, 0, 3)
	sw.deploy({"footman": 2}, null, BattleSim.ATTACKER)
	sw.apply_army_mods(BattleSim.ATTACKER, -99, _cmd(["siegewright"]).battle_mods())
	assert_gt(sw.soldiers[0].structure_mult, 1.2, "Siegewright: more damage to walls")
	var rk := BattleSim.new(BattleSim.Context.ROAD, 0, 3)
	rk.deploy({"footman": 2}, null, BattleSim.ATTACKER)
	rk.deploy({"footman": 2}, null, BattleSim.DEFENDER)
	rk.apply_army_mods(BattleSim.ATTACKER, -99, _cmd(["reckless"]).battle_mods())
	rk.set_team_stance(BattleSim.ATTACKER, "aggressive")
	rk.set_team_stance(BattleSim.DEFENDER, "aggressive")
	assert_gt(rk.soldiers[0].dealt, rk.soldiers[2].dealt, "Reckless: harder charge")
	assert_gt(rk.soldiers[0].taken_melee, rk.soldiers[2].taken_melee, "... and more losses")


func test_commander_traits_change_outcomes_over_seeds() -> void:
	var units: Dictionary = {"footman": 18, "bowman": 8}
	var strong: Dictionary = _cmd(["stalwart", "reckless"], 5).battle_mods()
	var plain_wins: int = 0
	var led_wins: int = 0
	var differs: bool = false
	for seed_value: int in range(1, 13):
		var plain: BattleSim = _mirror(seed_value, units, func(s: BattleSim) -> void:
			s.set_team_stance(BattleSim.ATTACKER, "aggressive"))
		var led: BattleSim = _mirror(seed_value, units, func(s: BattleSim) -> void:
			s.apply_army_mods(BattleSim.ATTACKER, -99, strong)
			s.set_team_stance(BattleSim.ATTACKER, "aggressive"))
		if plain.winner == BattleSim.ATTACKER:
			plain_wins += 1
		if led.winner == BattleSim.ATTACKER:
			led_wins += 1
		if plain.survivors(BattleSim.ATTACKER) != led.survivors(BattleSim.ATTACKER):
			differs = true
	assert_true(differs, "the same seed plays out differently with a commander")
	assert_gt(led_wins, plain_wins, "a level-5 Stalwart / Reckless commander wins more (%d vs %d)" % [led_wins, plain_wins])


# --- Veterancy ---------------------------------------------------------------

func test_veterancy_ranks_and_bonuses() -> void:
	assert_eq(Commander.vet_rank_name(0.0), "Green")
	var v: float = 0.0
	v = Commander.vet_after_battle(v, true, 5)
	assert_eq(Commander.vet_rank_name(v), "Seasoned")
	v = Commander.vet_after_battle(v, true, 5)
	v = Commander.vet_after_battle(v, false, 5)
	assert_eq(Commander.vet_rank_name(v), "Veteran")
	v = Commander.vet_after_battle(v, true, 5)
	v = Commander.vet_after_battle(v, true, 5)
	assert_eq(Commander.vet_rank_name(v), "Elite")
	assert_eq(Commander.vet_after_battle(0.0, true, 0), 0.0, "no kills, no veterancy")
	assert_almost_eq(Commander.vet_bonus(0.0), 0.0, 0.001)
	assert_almost_eq(Commander.vet_bonus(1.0), 0.05, 0.001)
	assert_almost_eq(Commander.vet_bonus(2.5), 0.10, 0.001)
	assert_almost_eq(Commander.vet_bonus(5.0), 0.15, 0.001)
	assert_eq(Commander.chevrons(5.0), "^^^")
	var sim := BattleSim.new(BattleSim.Context.ROAD, 0, 3)
	sim.deploy({"footman": 1}, null, BattleSim.ATTACKER)
	sim.deploy({"footman": 1}, null, BattleSim.DEFENDER)
	sim.apply_army_mods(BattleSim.ATTACKER, -99, {}, 0.15)
	assert_almost_eq(sim.soldiers[0].max_hp, sim.soldiers[1].max_hp * 1.15, 0.01, "Elite +15% hp")
	assert_almost_eq(sim.soldiers[0].dmax, sim.soldiers[1].dmax * 1.15, 0.01, "Elite +15% damage")


func test_merge_split_and_recruits_keep_weighted_veterancy() -> void:
	var a: Army = _army("player", {"footman": 30})
	a.veterancy = 3.0
	var b: Army = Game.split_army(a.id, {"footman": 10})
	assert_not_null(b)
	assert_almost_eq(b.veterancy, 3.0, 0.001, "a split keeps the veterancy")
	b.veterancy = 0.0
	assert_true(Game.merge_armies(b.id, a.id))
	assert_almost_eq(a.veterancy, 2.0, 0.001, "20 at 3.0 + 10 at 0 = 2.0")
	a.dilute_veterancy(a.size(), 30)
	assert_almost_eq(a.veterancy, 1.0, 0.001, "green recruits dilute it")


func test_surviving_a_road_battle_gains_veterancy_and_xp() -> void:
	var a: Army = _army("player", {"footman": 30, "bowman": 10})
	var b: Army = _army("baron", {"footman": 8})
	var c: Commander = a.commander
	Game.issue_order(a.id, Army.Order.RAID, "baron")
	Game.issue_order(b.id, Army.Order.RAID, "player")
	_step_until(func() -> bool: return not Game.engagements.is_empty(), 300.0)
	assert_false(Game.engagements.is_empty(), "they meet")
	_step_until(func() -> bool: return Game.engagements.is_empty(), 300.0)
	assert_true(Game.armies.has(a))
	assert_gt(a.veterancy, 0.0, "survivors gain veterancy")
	assert_gt(c.xp, 0.0, "commander XP")
	assert_eq(c.battles, 1)
	var r: Dictionary = Game.battle_reports[Game.battle_reports.size() - 1]
	assert_true(r.has("terrain"), "report has the terrain")
	var mine: Dictionary = r["sides"][int(r["player_side"])]
	assert_eq((mine["commanders"] as Array).size(), 1, "report lists the commander")
	assert_eq(String(mine["commanders"][0]["name"]), c.name)
	assert_true(mine.has("veterancy_name"))
	var text: String = BattleReport.bbcode(r)
	assert_string_contains(text, "Commander: " + c.name)
	assert_string_contains(text, "Veterancy:")
	assert_string_contains(text, "Fought on:")


func test_wiped_out_army_loses_its_commander_and_the_report_says_so() -> void:
	var fell: int = 0
	for seed_value: int in [3, 5, 8, 13]:
		Game.new_game(seed_value)
		Game.paused = true
		for id: String in Game.town_order:
			(Game.towns[id] as Town).units = {}
		var a: Army = _army("player", {"footman": 4})
		Game.set_fight_to_last(a.id, true)
		var b: Army = _army("baron", {"trained_footman": 30})
		var c: Commander = a.commander
		Game.issue_order(a.id, Army.Order.RAID, "baron")
		Game.issue_order(b.id, Army.Order.RAID, "player")
		_step_until(func() -> bool: return not Game.armies.has(a), 400.0)
		assert_false(Game.armies.has(a), "wiped out")
		assert_ne(c.status, Commander.Status.READY, "killed or wounded")
		if c.status == Commander.Status.DEAD:
			fell += 1
			var r: Dictionary = Game.battle_reports[Game.battle_reports.size() - 1]
			assert_string_contains(BattleReport.bbcode(r), "%s fell at" % c.name)
			assert_eq(c.army_id, -1)
	assert_gt(fell, 0, "commanders die with their armies")


# --- Terrain -----------------------------------------------------------------

func test_hill_defender_wins_an_even_fight_more_often() -> void:
	var units: Dictionary = {"footman": 14, "bowman": 6}
	var open_wins: int = 0
	var hill_wins: int = 0
	for seed_value: int in range(1, 21):
		if _mirror(seed_value, units, func(_s: BattleSim) -> void: pass).winner == BattleSim.DEFENDER:
			open_wins += 1
		if _mirror(seed_value, units, func(s: BattleSim) -> void: s.set_terrain("hill")).winner == BattleSim.DEFENDER:
			hill_wins += 1
	assert_gt(hill_wins, open_wins, "high ground (%d vs %d of 20)" % [hill_wins, open_wins])
	assert_gte(hill_wins, 14, "the hill decides most even fights")


func _ranged_damage(sim: BattleSim, team: int) -> float:
	var d: float = 0.0
	for k: String in sim.tally[team]:
		var row: Dictionary = sim.tally[team][k]
		if String(row["attacker"]) == "bowman":
			d += float(row["damage"])
	return d


func test_forest_reduces_ranged_damage_and_stops_kiting() -> void:
	var open_dmg: float = 0.0
	var forest_dmg: float = 0.0
	for seed_value: int in range(1, 7):
		var o: BattleSim = BattleSim.create({"bowman": 12}, null, {"footman": 10}, null, BattleSim.Context.ROAD, seed_value)
		_run(o, 30.0)
		open_dmg += _ranged_damage(o, BattleSim.ATTACKER)
		var f: BattleSim = BattleSim.create({"bowman": 12}, null, {"footman": 10}, null, BattleSim.Context.ROAD, seed_value)
		f.set_terrain("forest")
		_run(f, 30.0)
		forest_dmg += _ranged_damage(f, BattleSim.ATTACKER)
	assert_lt(forest_dmg, open_dmg * 0.9, "forest: arrows find fewer marks")
	var k: BattleSim = BattleSim.create({"bowman": 4}, null, {"footman": 4}, null, BattleSim.Context.ROAD, 2)
	k.set_terrain("forest")
	k.set_team_stance(BattleSim.ATTACKER, "skirmish")
	for s: BattleSim.Soldier in k.soldiers:
		assert_false(s.kite, "no Skirmish kiting among the trees")


func test_ford_narrows_the_attacking_front() -> void:
	var units: Dictionary = {"footman": 30}
	var peak_open: int = 0
	var peak_ford: int = 0
	var o: BattleSim = BattleSim.create(units, null, units, null, BattleSim.Context.ROAD, 6)
	var f: BattleSim = BattleSim.create(units, null, units, null, BattleSim.Context.ROAD, 6)
	f.set_terrain("bridge")
	for i: int in 300:
		o.step()
		f.step()
		peak_open = maxi(peak_open, o.melee_in_contact(BattleSim.ATTACKER))
		peak_ford = maxi(peak_ford, f.melee_in_contact(BattleSim.ATTACKER))
	assert_lt(peak_ford, peak_open, "fewer attackers in contact on the bridge (%d vs %d)" % [peak_ford, peak_open])
	assert_lte(peak_ford, f.front_cap(BattleSim.ATTACKER), "never more than the crossing holds")
	assert_gt(f.front_cap(BattleSim.DEFENDER), f.front_cap(BattleSim.ATTACKER), "the far bank is wider")


func test_preview_shows_terrain_and_road_battles_use_it() -> void:
	var a: Army = _army("player", {"footman": 6})
	var pv: Dictionary = Game.preview_order(a.id, Army.Order.HALT, "wp_w")
	assert_eq(String(pv.get("terrain", "")), "hill")
	assert_string_contains(String(pv.get("terrain_text", "")), "Hill")
	var pv2: Dictionary = Game.preview_order(a.id, Army.Order.ATTACK, "merchant")
	assert_true(pv2.has("route_terrain"))
	# An interceptor halted on the hill fights the battle on the hill.
	var b: Army = _army("baron", {"footman": 6})
	var e: Engagement = Engagement.create(99, b, Vector3(0, 0, -3), null, a, Vector3(0, 0, 3), null, 1)
	a.station("wp_w", Army.State.HALTED)
	e.set_terrain(Terrain.of_army(a, Game.roads))
	assert_eq(e.terrain, "hill")
	assert_eq(e.sim.terrain, "hill")


# --- Morale cascades -----------------------------------------------------------

func _cascade_sim(cmd: Dictionary, stance: String = "balanced") -> BattleSim:
	var sim := BattleSim.new(BattleSim.Context.ROAD, 0, 7)
	sim.morale_on = true
	sim.deploy({"footman": 8, "spearman": 8, "bowman": 8}, null, BattleSim.ATTACKER)
	sim.deploy({"footman": 8}, null, BattleSim.DEFENDER)
	sim.apply_army_mods(BattleSim.ATTACKER, -99, cmd)
	sim.set_team_stance(BattleSim.ATTACKER, stance)
	return sim


func test_rout_shakes_nearby_groups_and_iron_will_halves_it() -> void:
	var plain: BattleSim = _cascade_sim({})
	var routed: Array = []
	plain.group_routed.connect(func(team: int, _a: int, unit: String, _p: Vector2) -> void: routed.append([team, unit]))
	plain.rout_group(BattleSim.group_key(BattleSim.ATTACKER, -1, "footman"))
	assert_eq(routed.size(), 1, "ROUT signal")
	var shock_plain: float = plain.shock_of(BattleSim.ATTACKER, -1)
	assert_gt(shock_plain, 0.0, "the rout shakes the rest of the army")
	for s: BattleSim.Soldier in plain.soldiers:
		if s.team == 0 and s.unit == "footman":
			assert_true(s.retreating, "routed men run")
	var iron: BattleSim = _cascade_sim(_cmd(["iron_will"]).battle_mods())
	iron.rout_group(BattleSim.group_key(BattleSim.ATTACKER, -1, "footman"))
	assert_lt(iron.shock_of(BattleSim.ATTACKER, -1), shock_plain * 0.6, "Iron Will halves the shock")
	var wall: BattleSim = _cascade_sim({}, "defensive")
	wall.rout_group(BattleSim.group_key(BattleSim.ATTACKER, -1, "footman"))
	assert_lt(wall.shock_of(BattleSim.ATTACKER, -1), shock_plain, "a Shield Wall steadies the line")
	# Routed soldiers leave the field alive after the rout time.
	for i: int in int((Commander.morale("rout_time") + float(Defs.mil("retreat_turn_time"))) / plain.tick) + 3:
		plain.step()
	var left: int = 0
	for s: BattleSim.Soldier in plain.soldiers:
		if s.left_field:
			left += 1
	assert_gt(left, 0, "routed men escape")


func test_cascade_triggers_in_a_lopsided_fight() -> void:
	var sim: BattleSim = BattleSim.create({"footman": 10, "bowman": 10, "slinger": 6}, null,
		{"trained_footman": 30, "trained_spearman": 10}, null, BattleSim.Context.ROAD, 4)
	sim.morale_on = true
	_run(sim)
	var mine: int = 0
	for rt: Dictionary in sim.routs:
		if int(rt["team"]) == BattleSim.ATTACKER:
			mine += 1
	assert_gt(mine, 0, "the beaten side's groups rout")
	assert_gt(sim.shock_of(BattleSim.ATTACKER, -1), 0.0)


func test_killing_the_commander_shocks_the_army() -> void:
	var sim: BattleSim = _cascade_sim(_cmd(["iron_will"]).battle_mods())
	var fell: Array = []
	sim.commander_fell.connect(func(team: int, _a: int, killed: bool, _p: Vector2) -> void: fell.append([team, killed]))
	var guard: BattleSim.Soldier = null
	for s: BattleSim.Soldier in sim.soldiers:
		if s.bodyguard:
			guard = s
	assert_not_null(guard)
	assert_false(guard.ranged, "the commander rides with the melee")
	sim._hurt(guard, 1e6, "footman", BattleSim.DEFENDER, -1)
	assert_eq(fell.size(), 1, "commander down")
	assert_true(sim.commander_fates.has(BattleSim.army_key(BattleSim.ATTACKER, -1)))
	assert_almost_eq(sim.shock_of(BattleSim.ATTACKER, -1), Commander.morale("commander_shock"), 0.001)
	assert_almost_eq(sim.cascade_resist(BattleSim.ATTACKER, -1), 0.0, 0.001, "Iron Will is gone with the commander")


func test_rout_shock_brings_the_army_retreat_forward() -> void:
	var a: Army = _army("player", {"footman": 10, "bowman": 6})
	var b: Army = _army("baron", {"footman": 10})
	b.commander = null
	var e := Engagement.create(1, a, Vector3(0, 0, -3), null, b, Vector3(0, 0, 3), null, 9)
	var base: float = float(Defs.mil("morale_retreat_strength"))
	var before: float = e.retreat_threshold(b, base)
	e.sim.add_shock(BattleSim.DEFENDER, b.id, 0.2)
	assert_gt(e.retreat_threshold(b, base), before, "a shaken army breaks sooner")
	a.commander = _cmd(["iron_will"])
	var e2 := Engagement.create(2, a, Vector3(0, 0, -3), null, b, Vector3(0, 0, 3), null, 9)
	assert_lt(e2.retreat_threshold(a, base), e2.retreat_threshold(b, base), "Iron Will holds longer")


# --- UI glue -------------------------------------------------------------------

func test_military_tab_lists_commanders_with_hire_and_trait_pick() -> void:
	var a: Army = _army("player", {"footman": 6})
	var c: Commander = a.commander
	var tab := MilitaryTab.new()
	add_child_autofree(tab)
	tab.refresh()
	var list: CommandersList = tab.find_child("Commanders", true, false)
	assert_not_null(list, "Commanders list in the Military tab")
	var row: Node = list.find_child("Commander_%d" % c.id, true, false)
	assert_not_null(row, "a row per commander")
	var hire: Button = list.find_child("Hire", true, false)
	assert_true(hire.disabled, "needs a Military")
	assert_string_contains(CommandersList.row_text(c), c.name)
	assert_string_contains(CommandersList.row_text(c), "Leads " + a.name)
	c.add_xp(Commander.xp_for_level(3))
	Game.commanders_changed.emit()
	assert_not_null(list.find_child("TraitPick", true, false), "level 3 offers a trait")
	assert_eq(CommandersList.trait_choices(c).size(), 3)
	c.kill("Greywatch")
	Game.commanders_changed.emit()
	assert_null(list.find_child("Commander_%d" % c.id, true, false), "fallen commanders leave the roster")
	assert_string_contains(MilitaryTab.army_line("player"), "Green")


func test_army_panel_and_banner_show_commander_and_chevrons() -> void:
	var a: Army = _army("player", {"footman": 6})
	a.veterancy = 2.6
	var lines: Array[String] = InfoText.commander_lines(a)
	assert_string_contains(lines[0], a.commander.name)
	assert_string_contains(lines[0], "L1")
	assert_eq(lines[1], "Veterancy: Veteran ^^")
	var label: String = load("res://scripts/world/army_visual.gd").label_text(a)
	assert_string_contains(label, "^^", "chevrons on the banner label")


func test_rout_callout() -> void:
	var Callouts: GDScript = load("res://scripts/world/combat_callouts.gd")
	var c: Dictionary = Callouts.v3_callout("rout")
	assert_eq(String(c["text"]), "ROUT!")
	assert_ne(c["color"], Callouts.v3_callout("commander_killed")["color"])


func test_intercept_prefers_high_ground() -> void:
	# A Baron raid on Ashford walks wp_nw -> fort_west -> wp_sw; an Ashford
	# army can reach several of those spots, and none of them is better
	# ground, so the first is chosen; terrain data that marks one as a hill wins.
	var att: Army = _army("baron", {"footman": 10})
	Game.issue_order(att.id, Army.Order.RAID, "player")
	var me: Army = _army("player", {"footman": 10})
	var plain: String = Game.best_intercept_node(att, me)
	assert_ne(plain, "")
	var ahead: Array[String] = att.nodes_ahead()
	var hill_node: String = ""
	for n: String in ahead:
		if n != plain and Game.preview_order(me.id, Army.Order.HALT, n).get("eta", INF) < 30.0:
			hill_node = n
	if hill_node == "":
		pass_test("no second reachable spot on this map")
		return
	var saved: Dictionary = (Defs.terrain["nodes"] as Dictionary).duplicate()
	Defs.terrain["nodes"][hill_node] = "hill"
	assert_eq(Game.best_intercept_node(att, me), hill_node, "picks the hill")
	Defs.terrain["nodes"] = saved

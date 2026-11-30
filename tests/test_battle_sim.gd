extends GutTest

const Runner := preload("res://tests/sim_runner.gd")
## BattleSim rules (GDD section 4): damage, accuracy, projectiles, walls,
## determinism and the broad matchups.


func _sim(ctx: BattleSim.Context = BattleSim.Context.ROAD, wall: int = 0, seed_value: int = 5) -> BattleSim:
	return BattleSim.new(ctx, wall, seed_value)


func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 3
	return r


func _units(d: Dictionary) -> int:
	return Town.count_units(d)


func test_damage_formula_and_minimum_one() -> void:
	assert_almost_eq(BattleSim.damage_roll(_rng(), 10.0, 10.0, 3.0), 7.0, 0.001)
	assert_almost_eq(BattleSim.damage_roll(_rng(), 5.0, 5.0, 20.0), 1.0, 0.001, "min 1")
	var r := _rng()
	for i: int in 50:
		var d: float = BattleSim.damage_roll(r, 10.0, 14.0, 2.0)
		assert_between(d, 8.0, 12.0)


func test_weapon_tier_bonus_raises_damage() -> void:
	var t: Town = Town.create_start("a", "A", "player", Color.BLUE)
	t.research["weapons"] = 2
	var s: BattleSim.Soldier = _sim().add_soldier("footman", 0, Vector2.ZERO, t)
	assert_almost_eq(s.dmin, 13.2, 0.001)
	assert_almost_eq(s.dmax, 18.0, 0.001)


func test_arbalest_ignores_half_armour() -> void:
	assert_almost_eq(BattleSim.damage_roll(_rng(), 30.0, 30.0, 10.0, 0.5), 25.0, 0.001)
	var s: BattleSim.Soldier = _sim().add_soldier("skilled_arbalest", 0, Vector2.ZERO)
	assert_almost_eq(s.armour_pierce, 0.5, 0.001)
	assert_eq(s.projectile, "bolt")


func test_accuracy_near_target_over_many_shots() -> void:
	var sim: BattleSim = _sim()
	var bow: BattleSim.Soldier = sim.add_soldier("bowman", 0, Vector2(0, -10))
	var foe: BattleSim.Soldier = sim.add_soldier("footman", 1, Vector2(0, 10))
	var hits: int = 0
	var n: int = 2000
	for i: int in n:
		if sim.launch(bow, foe).hit:
			hits += 1
	sim.projectiles.clear()
	assert_almost_eq(float(hits) / n, 0.55, 0.04)


func test_misses_deviate_and_can_hit_friends() -> void:
	var sim: BattleSim = _sim()
	var bow: BattleSim.Soldier = sim.add_soldier("bowman", 0, Vector2(0, -12))
	var foe: BattleSim.Soldier = sim.add_soldier("footman", 1, Vector2(0, 10))
	foe.hp = 1e9
	var friends: Array[BattleSim.Soldier] = []
	for i: int in 8:
		var f: BattleSim.Soldier = sim.add_soldier("footman", 0, Vector2(0, 10) + Vector2.from_angle(TAU * i / 8.0) * 2.0)
		f.hp = 1e9
		friends.append(f)
	var missed_far: bool = false
	for i: int in 300:
		var p: BattleSim.Projectile = sim.launch(bow, foe)
		if not p.hit and p.to.distance_to(foe.pos) >= 1.0:
			missed_far = true
	for i: int in 30:
		sim.advance_projectiles(0.1)
	assert_true(missed_far, "misses land 1-4 m off")
	assert_gt(sim.friendly_hits, 0, "a stray arrow hit a friend")


func test_spears_double_damage_vs_siege() -> void:
	var sim: BattleSim = _sim()
	var spear: BattleSim.Soldier = sim.add_soldier("spearman", 0, Vector2.ZERO)
	var foot: BattleSim.Soldier = sim.add_soldier("footman", 0, Vector2.ZERO)
	var cat: BattleSim.Soldier = sim.add_soldier("catapult", 1, Vector2(0, 1))
	var by_spear: float = 0.0
	var by_foot: float = 0.0
	for i: int in 200:
		cat.hp = 1e9
		sim.strike(spear, cat)
		by_spear += 1e9 - cat.hp
		cat.hp = 1e9
		sim.strike(foot, cat)
		by_foot += 1e9 - cat.hp
	# Spear (10-14) x2 - 2 = 22 avg vs footman 13 x1.3 (combat.json counter,
	# footmen run down siege crews) - 2 = 14.9 avg.
	assert_almost_eq(by_spear / 200.0, 22.0, 1.0)
	assert_almost_eq(by_foot / 200.0, 13.0 * Combat.counter("infantry", "siege") - 2.0, 1.0)


func test_catapult_splash_hits_a_clump() -> void:
	var sim: BattleSim = _sim()
	var cat: BattleSim.Soldier = sim.add_soldier("catapult", 0, Vector2(0, -20))
	cat.accuracy = 1.0
	var clump: Array[BattleSim.Soldier] = []
	for i: int in 5:
		clump.append(sim.add_soldier("footman", 1, Vector2(float(i) * 0.6 - 1.2, 5)))
	sim.launch(cat, clump[2])
	for i: int in 30:
		sim.advance_projectiles(0.1)
	# Phase C-b: full 60 (x0.6 combat v2: stones are poor vs troops) - 2
	# armour at the impact, less towards the rim, nearest 4 only.
	assert_almost_eq(clump[2].hp, 100.0 - (60.0 * Combat.counter("siege", "infantry") - 2.0), 0.001, "full damage at the impact")
	var hurt: int = 0
	for s: BattleSim.Soldier in clump:
		if s.hp < 100.0:
			hurt += 1
			assert_true(s.hp >= clump[2].hp, "falloff: no one takes more than the centre")
	assert_eq(hurt, 4, "max 4 soldiers per stone")


func test_wall_bonus_helps_defenders() -> void:
	var att: Dictionary = {"footman": 14, "bowman": 8}
	var def: Dictionary = {"footman": 6, "bowman": 10}
	var town: Town = Town.create_start("d", "D", "baron", Color.RED)
	town.set_level("wall", 2)
	var lost_open: int = 0
	var lost_wall: int = 0
	for seed_value: int in [1, 2, 3]:
		var open: BattleResult = Runner.resolve(att, null, def, town, {"seed": seed_value, "battle_context": BattleSim.Context.ROAD})
		var walled: BattleResult = Runner.resolve(att, null, def, town, {"seed": seed_value, "mode": Army.Mode.CAPTURE})
		assert_eq(walled.context, BattleSim.Context.TOWN_HOLD)
		lost_open += _units(open.defender_losses)
		lost_wall += _units(walled.defender_losses)
	assert_lt(lost_wall, lost_open)


func test_wall_archers_get_range_and_accuracy() -> void:
	var sim: BattleSim = _sim(BattleSim.Context.TOWN_HOLD, 3)
	var s: BattleSim.Soldier = sim.add_soldier("bowman", 1, Vector2(0, 0.6), null, true)
	assert_almost_eq(s.reach, 25.0, 0.001)
	assert_almost_eq(s.accuracy, 0.58 * 1.5, 0.001, "Wall L3 gives +50%")
	assert_almost_eq(sim.gate_max_hp, 5000.0 * 0.4, 0.001)


func test_wall_3_needs_siege_engine_to_breach() -> void:
	var town: Town = Town.create_start("d", "D", "baron", Color.RED)
	town.set_level("wall", 3)
	var ctx: Dictionary = {"seed": 4, "mode": Army.Mode.CAPTURE}
	var r: BattleResult = Runner.resolve({"trained_footman": 40, "catapult": 3}, null, {"footman": 2}, town, ctx)
	assert_false(r.attacker_won)
	assert_false(r.gate_breached)
	assert_eq(r.note, "Wall L3 needs a Siege Engine")
	var r2: BattleResult = Runner.resolve({"trained_footman": 40, "siege_engine": 1}, null, {"footman": 2}, town, ctx)
	assert_true(r2.gate_breached)
	assert_true(r2.attacker_won)


func test_melee_can_hack_a_low_wall_gate() -> void:
	var town: Town = Town.create_start("d", "D", "baron", Color.RED)
	town.set_level("wall", 1)
	var r: BattleResult = Runner.resolve({"footman": 20}, null, {"footman": 3}, town, {"seed": 2, "mode": Army.Mode.CAPTURE})
	assert_true(r.gate_breached)
	assert_true(r.attacker_won)


func test_same_seed_same_result() -> void:
	var att: Dictionary = {"footman": 12, "spearman": 6, "bowman": 8, "catapult": 1}
	var def: Dictionary = {"footman": 10, "crossbowman": 6}
	var a: BattleResult = Runner.resolve(att, null, def, null, {"seed": 77})
	var b: BattleResult = Runner.resolve(att, null, def, null, {"seed": 77})
	assert_eq(a.attacker_survivors, b.attacker_survivors)
	assert_eq(a.defender_survivors, b.defender_survivors)
	assert_almost_eq(a.duration, b.duration, 0.0001)
	assert_eq(a.kills.size(), b.kills.size())


func test_bigger_army_usually_wins() -> void:
	var wins: int = 0
	for seed_value: int in range(1, 7):
		var r: BattleResult = Runner.resolve({"footman": 16, "spearman": 8, "bowman": 8}, null, {"footman": 8, "spearman": 4, "bowman": 4}, null, {"seed": seed_value})
		if r.attacker_won:
			wins += 1
	assert_gte(wins, 5)


func test_archers_win_at_range_but_lose_in_melee() -> void:
	var far: BattleSim = BattleSim.create({"bowman": 12}, null, {"footman": 4}, null, BattleSim.Context.ROAD, 9, 40.0)
	assert_true(Runner.play(far).attacker_won, "bowmen shoot slow footmen down")
	var near: BattleSim = BattleSim.create({"bowman": 12}, null, {"footman": 9}, null, BattleSim.Context.ROAD, 9, 2.0)
	assert_false(Runner.play(near).attacker_won, "footmen win once they close")


func test_raid_plunder_window_and_wall_archers() -> void:
	var town: Town = Town.create_start("d", "D", "baron", Color.RED)
	town.set_level("wall", 2)
	var r: BattleResult = Runner.resolve({"footman": 16}, null, {"footman": 6, "bowman": 8}, town, {"seed": 3, "mode": Army.Mode.RAID})
	assert_eq(r.context, BattleSim.Context.RAID)
	assert_true(r.attacker_won, "raiders leave with loot")
	assert_almost_eq(r.duration, float(Defs.mil("raid_plunder_time")), 0.2)
	assert_gt(_units(r.attacker_losses), 0, "wall archers shot some raiders")
	assert_eq(_units(r.defender_losses), 0, "holding defenders don't sally")


func test_large_armies_are_scaled_to_the_soldier_cap() -> void:
	var sim: BattleSim = BattleSim.create({"footman": 200}, null, {"footman": 40}, null, BattleSim.Context.ROAD, 1)
	assert_lte(sim.alive_count(BattleSim.ATTACKER), int(Defs.mil("max_soldiers_per_side")))
	var r: BattleResult = Runner.play(sim)
	assert_true(r.attacker_won)
	assert_lte(int(r.attacker_survivors["footman"]), 200)
	assert_eq(int(r.defender_losses["footman"]), 40)


## Phase C-b balance: a stone into a packed defence hits at most
## `splash_max_victims` soldiers, with damage falling off to the rim.
func test_catapult_splash_is_capped_with_falloff() -> void:
	var sim: BattleSim = _sim()
	var cat: BattleSim.Soldier = sim.add_soldier("catapult", 0, Vector2(0, -25))
	var packed: Array[BattleSim.Soldier] = []
	for i: int in 12:
		var f: BattleSim.Soldier = sim.add_soldier("footman", 1, Vector2.from_angle(TAU * i / 12.0) * (0.3 + 0.13 * i))
		f.hp = 1e6
		packed.append(f)
	var p := BattleSim.Projectile.new()
	p.team = 0
	p.shooter_unit = "catapult"
	p.to = Vector2.ZERO
	p.hit = true
	p.dmin = 60.0
	p.dmax = 60.0
	p.splash = float(Defs.unit("catapult")["flags"]["splash_radius"])
	sim.call("_land", p)
	var hurt: int = 0
	for f: BattleSim.Soldier in packed:
		if f.hp < 1e6:
			hurt += 1
	assert_eq(hurt, int(Defs.mil("splash_max_victims")), "only the nearest few are hit")
	assert_gt(1e6 - packed[0].hp, 1e6 - packed[3].hp, "damage falls off from the centre")
	assert_eq(p.splash, 2.0)
	assert_almost_eq(BattleSim.splash_falloff(0.0, 2.0), 1.0, 0.001)
	assert_almost_eq(BattleSim.splash_falloff(2.0, 2.0), 0.4, 0.001)
	assert_not_null(cat)

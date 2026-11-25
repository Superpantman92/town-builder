extends GutTest

const TICK: float = CombatSim.STEP


func test_health_clamps_and_emits_death_only_for_the_lethal_hit() -> void:
	var health: Health = Health.new(25)
	watch_signals(health)
	assert_false(health.take_damage(-1))
	assert_false(health.take_damage(0))
	assert_eq(health.hp, 25)
	assert_false(health.take_damage(8))
	assert_eq(health.hp, 17)
	assert_true(health.take_damage(50))
	assert_true(health.is_dead())
	assert_eq(health.hp, 0)
	assert_false(health.take_damage(1))
	assert_signal_emit_count(health, "died", 1)
	health.restore_full()
	assert_eq(health.hp, health.max_hp)
	assert_false(health.is_dead())


func test_foot_soldier_kills_bandit_with_five_hits_over_four_seconds() -> void:
	var sim: CombatSim = CombatSim.new()
	var soldier: Combatant = Combatant.new(Vector3.ZERO, Combatant.Faction.TOWN, 30, CombatAttack.new(), 4.0)
	var bandit: Combatant = Combatant.new(Vector3.FORWARD, Combatant.Faction.HOSTILE, 25,
		CombatAttack.new(5, 1.2, 1.6, 10.0), 3.0)
	sim.add_combatant(soldier)
	sim.add_combatant(bandit)
	watch_signals(soldier)

	sim.advance(TICK)
	assert_eq(bandit.health.hp, 19, "The first hit lands as soon as the target is in reach")
	sim.advance(4.0 - TICK)
	assert_eq(bandit.health.hp, 1)
	assert_signal_emit_count(soldier, "attacked", 4)
	sim.advance(TICK)
	assert_true(bandit.health.is_dead())
	assert_signal_emit_count(soldier, "attacked", 5)
	assert_eq(soldier.health.hp, 10, "The bandit hit back every 1.2 seconds")


func test_ranged_soldier_attacks_nearest_enemy_from_range_without_advancing() -> void:
	var sim: CombatSim = CombatSim.new()
	var archer: Combatant = Combatant.new(Vector3.ZERO, Combatant.Faction.TOWN, 20,
		CombatAttack.new(4, 1.5, 12.0, 12.0), 4.0)
	var ally: Combatant = Combatant.new(Vector3.FORWARD, Combatant.Faction.TOWN, 50)
	var far_bandit: Combatant = Combatant.new(Vector3.FORWARD * 13.0, Combatant.Faction.HOSTILE, 25)
	var near_bandit: Combatant = Combatant.new(Vector3.FORWARD * 12.0, Combatant.Faction.HOSTILE, 25)
	sim.add_combatant(archer)
	sim.add_combatant(ally)
	sim.add_combatant(far_bandit)
	sim.advance(1.0)
	assert_false(archer.engaged)
	sim.add_combatant(near_bandit)

	sim.advance(1.5)
	assert_eq(near_bandit.health.hp, 21)
	assert_eq(ally.health.hp, 50)
	assert_eq(far_bandit.health.hp, 25)
	assert_eq(archer.position, Vector3.ZERO)
	sim.advance(TICK)
	assert_eq(near_bandit.health.hp, 17)


func test_melee_fighter_pursues_and_stops_within_reach() -> void:
	var sim: CombatSim = CombatSim.new()
	var soldier: Combatant = Combatant.new(Vector3.ZERO, Combatant.Faction.TOWN, 30, CombatAttack.new(), 4.0)
	var bandit: Combatant = Combatant.new(Vector3.FORWARD * 5.0, Combatant.Faction.HOSTILE, 25)
	sim.add_combatant(soldier)
	sim.add_combatant(bandit)

	sim.advance(0.5)
	assert_almost_eq(soldier.position.z, -2.0, 0.001)
	assert_eq(bandit.health.hp, 25)
	sim.advance(0.5)
	assert_eq(bandit.health.hp, 19)
	assert_between(soldier.position.distance_to(bandit.position), 1.5, 1.6)

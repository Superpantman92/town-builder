extends GutTest

var economy: HubEconomy
var roster: ArmyRoster


func before_each() -> void:
	economy = HubEconomy.new()
	roster = ArmyRoster.new(economy)


func test_foot_and_ranged_spend_treasury_and_their_own_weapon_kind() -> void:
	economy.add_gold(125)
	economy.deposit_weapons_at_hub(WeaponType.Kind.SWORD, 2)
	economy.deposit_weapons_at_hub(WeaponType.Kind.BOW)
	watch_signals(economy)
	watch_signals(roster)
	assert_eq(roster.recruit(ArmyRoster.Kind.FOOT), "")
	assert_eq(economy.hub_gold, 75)
	assert_eq(economy.weapon_count(WeaponType.Kind.SWORD), 1)
	assert_eq(economy.weapon_count(WeaponType.Kind.BOW), 1)
	assert_eq(roster.recruit(ArmyRoster.Kind.RANGED), "")
	assert_eq(economy.hub_gold, 15)
	assert_eq(economy.weapon_count(WeaponType.Kind.SWORD), 1)
	assert_eq(economy.weapon_count(WeaponType.Kind.BOW), 0)
	assert_eq(roster.count(ArmyRoster.Kind.FOOT), 1)
	assert_eq(roster.count(ArmyRoster.Kind.RANGED), 1)
	assert_signal_emit_count(economy, "board_changed", 2)
	assert_signal_emit_count(roster, "changed", 2)
	assert_true(economy.workers.is_empty())
	assert_true(economy.masons.is_empty())


func test_short_treasury_does_not_spend_weapons_or_uncollected_taxes() -> void:
	economy.tax_rate = 5.0
	economy.add_worker(Vector3.ZERO)
	economy.advance(20.0)
	economy.deposit_weapons_at_hub(WeaponType.Kind.SWORD)
	watch_signals(economy)
	assert_string_contains(roster.recruit(ArmyRoster.Kind.FOOT), "treasury gold")
	assert_eq(economy.hub_gold, 0)
	assert_eq(economy.tax_pot, 100)
	assert_eq(economy.weapon_count(WeaponType.Kind.SWORD), 1)
	assert_eq(roster.size(), 0)
	assert_signal_not_emitted(economy, "board_changed")
	economy.collect_taxes()
	assert_eq(roster.recruit(ArmyRoster.Kind.FOOT), "")
	assert_eq(economy.hub_gold, 50)
	assert_eq(economy.workers.size(), 1)


func test_missing_sword_or_bow_does_not_spend_gold_or_the_other_weapon() -> void:
	economy.add_gold(150)
	economy.deposit_weapons_at_hub(WeaponType.Kind.BOW)
	assert_string_contains(roster.recruit(ArmyRoster.Kind.FOOT), "sword")
	assert_eq(economy.hub_gold, 150)
	assert_eq(economy.weapon_count(WeaponType.Kind.BOW), 1)
	assert_eq(roster.recruit(ArmyRoster.Kind.RANGED), "")
	economy.deposit_weapons_at_hub(WeaponType.Kind.SWORD)
	assert_string_contains(roster.recruit(ArmyRoster.Kind.RANGED), "bow")
	assert_eq(economy.hub_gold, 90)
	assert_eq(economy.weapon_count(WeaponType.Kind.SWORD), 1)
	assert_eq(roster.size(), 1)


func test_siege_spends_hub_materials_only_and_notifies_after_all_debits() -> void:
	economy.add_gold(80)
	economy.add_pile_wood(20)
	assert_string_contains(roster.recruit(ArmyRoster.Kind.SIEGE), "planks")
	economy.deposit_planks_at_hub(6)
	assert_string_contains(roster.recruit(ArmyRoster.Kind.SIEGE), "iron")
	assert_eq(economy.hub_gold, 80)
	assert_eq(economy.hub_planks, 6)
	assert_eq(economy.pile_wood, 20)
	economy.deposit_iron_at_hub(3)
	watch_signals(economy)
	assert_eq(roster.recruit(ArmyRoster.Kind.SIEGE), "")
	assert_eq(roster.count(ArmyRoster.Kind.SIEGE), 1)
	var snapshot: HubStockSnapshot = get_signal_parameters(economy, "board_changed")[0] as HubStockSnapshot
	assert_eq(snapshot.gold.value, 5)
	assert_eq(snapshot.planks.value, 1)
	assert_eq(snapshot.iron.value, 1)
	assert_signal_emit_count(economy, "board_changed", 1)
	assert_signal_emit_count(economy, "hub_planks_changed", 1)


func test_cap_counts_siege_and_a_lost_unit_frees_a_slot() -> void:
	economy.add_gold(1000)
	economy.deposit_weapons_at_hub(WeaponType.Kind.SWORD, 12)
	economy.deposit_planks_at_hub(5)
	economy.deposit_iron_at_hub(2)
	assert_eq(roster.capacity, 12)
	assert_eq(roster.recruit(ArmyRoster.Kind.SIEGE), "")
	for index: int in 11:
		assert_eq(roster.recruit(ArmyRoster.Kind.FOOT), "")
	assert_eq(roster.size(), 12)
	var gold: int = economy.hub_gold
	assert_string_contains(roster.recruit(ArmyRoster.Kind.FOOT), "12/12")
	assert_eq(economy.hub_gold, gold)
	assert_eq(economy.weapon_count(WeaponType.Kind.SWORD), 1)
	watch_signals(roster)
	roster.remove(0)
	assert_signal_emitted(roster, "changed")
	assert_eq(roster.count(ArmyRoster.Kind.SIEGE), 0)
	assert_eq(roster.recruit(ArmyRoster.Kind.FOOT), "")
	assert_eq(roster.size(), 12)


func test_army_detour_around_a_new_site_keeps_both_gate_waypoints() -> void:
	var inside: Vector3 = Vector3(0.0, 0.0, 4.0)
	var outside: Vector3 = Vector3(0.0, 0.0, 6.0)
	economy.set_yard(func(point: Vector3) -> bool: return point.z < 5.0, inside, outside)
	var routes: ArmyYardRoutes = ArmyYardRoutes.new(economy, Plane(Vector3.BACK, 5.0))
	var from: Vector3 = Vector3(0.0, 0.0, -1.0)
	var flag: Vector3 = Vector3(1.0, 0.0, 8.0)
	assert_eq(routes.plan(from, flag), [inside, outside, flag])
	routes.set_obstacles([Rect2(-1.0, 1.0, 2.0, 1.0)])
	var route: Array[Vector3] = routes.plan(from, flag)
	assert_gt(route.size(), 3)
	assert_eq(route.slice(-3), [inside, outside, flag])
	assert_gt(absf(route[0].x), 1.0, "The army goes around the site")
	routes.set_obstacles([])
	assert_eq(routes.plan(from, flag), [inside, outside, flag])

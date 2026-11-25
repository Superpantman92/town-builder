extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const PLOT: Vector3 = Vector3(-7.5, 2.2, 9.5)

var main: Node3D
var town: Town
var player: Player
var clock: DayClock
var raids: RaidController
var route: CaravanRoute


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	town.progress.unlock_all()
	player = main.get_node("Player") as Player
	clock = main.get_node("DayClock") as DayClock
	raids = main.get_node("Raids") as RaidController
	route = main.get_node("CaravanRoute") as CaravanRoute
	main.set_physics_process(false)
	town.set_physics_process(false)
	player.set_physics_process(false)
	raids.director.set_seed(1980)


func test_main_spawns_the_scheduled_raid_from_one_of_three_island_edge_points() -> void:
	assert_eq(raids.spawn_points.size(), 3)
	_tick_clock(clock.day_length * 2.0)
	assert_eq(raids.remaining, 0)
	_tick_clock(raids.director.raid_second - RaidDirector.WARNING_SECONDS + 0.001)
	assert_true(raids.warning_active)
	assert_eq(raids.remaining, 0)
	_tick_clock(RaidDirector.WARNING_SECONDS)
	assert_false(raids.warning_active)
	assert_eq(raids.remaining, 2)
	for bandit: Bandit in _bandits():
		var closest: float = INF
		for point: Vector3 in raids.spawn_points:
			closest = minf(closest, point.distance_to(bandit.global_position))
		assert_lt(closest, 1.0)
		var from_centre: Vector3 = bandit.global_position - LumbriaMap.BANK_POSITION
		assert_between(from_centre.length(), 155.0, 160.0)


func test_warning_plays_the_horn_raises_the_gate_beacon_and_updates_the_plaque() -> void:
	var horn: AudioStreamPlayer = raids.get_node("WarningHorn") as AudioStreamPlayer
	var beacon: RaidBeacon = raids.get_node("RaidBeacon") as RaidBeacon
	var lantern: Node3D = beacon.get_node("Lantern") as Node3D
	var day: Label3D = town.hall.get_node("Console/DayPlaque/Label") as Label3D
	var plaque: Label3D = town.hall.get_node("Console/DayPlaque/RaidStatus") as Label3D
	assert_not_null(horn.stream)
	assert_almost_eq(beacon.global_position.distance_to(town.perimeter.gate_point(0.0)),
		Vector2(PerimeterWalls.GATE_POST_OFFSET, 2.66).length(), 0.001)
	_tick_clock(clock.day_length * 2.0)
	var warning_second: float = raids.director.raid_second - RaidDirector.WARNING_SECONDS
	_tick_clock(warning_second - 0.01)
	assert_false(horn.playing)
	assert_false(beacon.visible)
	assert_eq(plaque.text, "")
	_tick_clock(0.011)
	assert_eq(raids.remaining, 0)
	assert_true(horn.playing)
	assert_true(beacon.visible)
	assert_eq(day.text, "Day 3")
	assert_eq(plaque.text, "Raid incoming!")
	await wait_seconds(0.50)
	assert_almost_eq(lantern.position.y, RaidBeacon.LIFT, 0.01)
	horn.stop()
	_tick_clock(RaidDirector.WARNING_SECONDS - 0.01)
	assert_false(horn.playing, "One horn call per warning")
	assert_eq(raids.remaining, 0)
	assert_eq(plaque.text, "Raid incoming!")
	_tick_clock(0.011)
	assert_false(horn.playing, "The horn sounds before the raid")
	assert_eq(plaque.text, "Raid underway · Bandits left 2")
	assert_true(beacon.visible)
	var wave: Array[Bandit] = _bandits()
	wave[0].receive_sword_hit(wave[0].max_hp)
	assert_eq(plaque.text, "Raid repelled")
	assert_false(beacon.visible)


func test_raiders_choose_an_outside_worker_then_a_road_caravan_then_an_outside_combatant() -> void:
	var worker: WorkerAgent = _hire_outside_worker()
	var field: Vector3 = town.perimeter.gate_point(6.0)
	var raider: Combatant = Combatant.new(field, Combatant.Faction.HOSTILE, 25)
	var outside_soldier: SoldierAgent = SoldierAgent.new(field + Vector3.RIGHT, 30, CombatAttack.new())
	town.combat.add_combatant(outside_soldier)
	var inside_soldier: SoldierAgent = SoldierAgent.new(town.perimeter.gate_point(-1.0), 30, CombatAttack.new())
	town.combat.add_combatant(inside_soldier)
	assert_eq(raids.select_target(raider), outside_soldier)
	_dispatch()
	assert_eq(raids.select_target(raider), outside_soldier, "Cart is still inside the gate")
	route.advance(8.0)
	assert_eq(raids.select_target(raider), route.raid_target)
	worker.position = field + Vector3.BACK * 5.0
	assert_eq(raids.select_target(raider), worker.raid_target)
	worker.position = town.perimeter.gate_point(-1.0)
	assert_eq(raids.select_target(raider), route.raid_target)
	route.run.lose_cargo_to_raid()
	assert_eq(raids.select_target(raider), outside_soldier)
	town.combat.remove_combatant(outside_soldier)
	assert_null(raids.select_target(raider), "All remaining combatants are in the yard")
	player.global_position = field
	town.advance_combat(CombatSim.STEP)
	assert_eq(raids.select_target(raider), player.combatant)


func test_all_edge_approaches_stop_outside_the_gate_and_retreat() -> void:
	for size: int in [3, RaidDirector.DEFAULT_SIZE_CAP]:
		_assert_gate_retreat(size)


func _assert_gate_retreat(size: int) -> void:
	var day: int = RaidDirector.FIRST_RAID_DAY + size - 2
	for spawn_index: int in raids.spawn_points.size():
		raids.director.raid_started.emit(day, size, spawn_index)
		var wave: Array[Bandit] = _bandits()
		assert_eq(wave.size(), size)
		var origins: Array[Vector3] = []
		for bandit: Bandit in wave:
			assert_lt(bandit.global_position.distance_to(raids.spawn_points[spawn_index]), 4.0)
			assert_false(origins.has(bandit.global_position), "Each bandit has its own spawn position")
			origins.append(bandit.global_position)
		for tick: int in 600:
			town.advance_combat(0.1)
			raids.advance(0.1, clock)
			for bandit: Bandit in wave:
				if town.perimeter.is_inside_perimeter(bandit.combatant.position):
					fail_test("A raider entered the palisade from edge point %d" % spawn_index)
					return
			if raids.repelled:
				break
		assert_true(raids.repelled)
		for index: int in wave.size():
			var bandit: Bandit = wave[index]
			assert_eq(bandit.combatant.position, bandit.combatant.idle_destination)
			assert_false(town.perimeter.is_inside_perimeter(bandit.combatant.position))
			assert_true(bandit.is_retreating)
			bandit._physics_process(60.0)
			assert_eq(bandit.global_position, origins[index])
			assert_true(bandit.is_queued_for_deletion())
			bandit.free()


func test_combat_hits_a_worker_who_recovers_after_twenty_seconds_and_resumes_work() -> void:
	var worker: WorkerAgent = _hire_outside_worker()
	var field: Vector3 = town.perimeter.gate_point(6.0)
	worker.position = field
	var gold: int = town.sim.hub_gold
	var planks: int = town.sim.hub_planks
	raids.spawn_points[0] = field + Vector3.BACK
	raids.director.raid_started.emit(3, 2, 0)
	await wait_physics_frames(2)

	# Keep the real worker's most recent position at the forest work site.
	worker.position = field
	town.advance_combat(1.3)
	assert_eq(worker.task, WorkerAgent.Task.KNOCKED_DOWN)
	assert_eq(worker.health.hp, 0)
	assert_eq(town.sim.hub_gold, gold)
	assert_eq(town.sim.hub_planks, planks)
	town.sim.advance(19.99)
	assert_eq(worker.task, WorkerAgent.Task.KNOCKED_DOWN)
	town.sim.advance(0.01)
	assert_eq(worker.task, WorkerAgent.Task.RETURN_TO_HALL)
	assert_eq(worker.current_waypoint(), town.perimeter.gate_point(town.gate_outside_depth))
	for waypoint: Vector3 in worker.remaining_route():
		worker.position = waypoint
		town.sim.advance(0.1)
	assert_eq(worker.task, WorkerAgent.Task.IDLE)
	assert_eq(worker.health.hp, worker.health.max_hp)
	town.sim.advance(0.1)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_TREE)
	assert_eq(town.sim.workers.size(), 3)


func test_a_bandit_hit_turns_the_cart_home_empty_without_crediting_the_hub() -> void:
	_dispatch()
	route.advance(6.0)
	var cart_point: Vector3 = route.raid_target.position
	raids.spawn_points[0] = cart_point + Vector3.BACK
	raids.director.raid_started.emit(3, 2, 0)
	watch_signals(route.run)
	var gold: int = town.sim.hub_gold
	var planks: int = town.sim.hub_planks
	await wait_physics_frames(2)

	town.advance_combat(CombatSim.STEP)
	assert_true(route.run.was_raided)
	assert_eq(route.run.leg, CaravanRun.Leg.RETURNING)
	assert_eq(route.raid_target.position, cart_point)
	assert_eq(town.sim.hub_gold, gold)
	assert_eq(town.sim.hub_planks, planks)
	route.advance(6.01)
	assert_eq(route.run.leg, CaravanRun.Leg.IDLE)
	assert_signal_emitted_with_parameters(route.run, "returned", [0, 0])
	assert_eq(town.sim.hub_gold, gold)
	assert_eq(town.sim.hub_planks, planks)


func test_retreat_begins_at_sixty_seconds() -> void:
	raids.director.raid_started.emit(3, 2, 0)
	raids.advance(59.99, clock)
	assert_eq(raids.remaining, 2)
	raids.advance(0.01, clock)
	assert_true(raids.repelled)
	for bandit: Bandit in _bandits():
		assert_true(bandit.is_retreating)
		assert_null(bandit.combatant.attack)


func test_odd_size_raid_retreats_after_at_least_half_are_killed() -> void:
	raids.director.raid_started.emit(4, 3, 0)
	var plaque: Label3D = town.hall.get_node("Console/DayPlaque/RaidStatus") as Label3D
	assert_eq(plaque.text, "Raid underway · Bandits left 3")
	var wave: Array[Bandit] = _bandits()
	wave[0].receive_sword_hit(wave[0].max_hp)
	assert_eq(raids.remaining, 2)
	assert_eq(plaque.text, "Raid underway · Bandits left 2")
	assert_false(wave[2].is_retreating)
	wave[1].receive_sword_hit(wave[1].max_hp)
	assert_true(wave[2].is_retreating)
	assert_true(raids.repelled)


func test_bandit_gold_can_be_carried_and_is_credited_only_at_the_chute() -> void:
	raids.director.raid_started.emit(3, 2, 0)
	var wave: Array[Bandit] = _bandits()
	wave[1].set_physics_process(false)
	var gold: int = town.sim.hub_gold
	var taxes: int = town.sim.tax_pot
	var point: Vector3 = wave[0].combatant.position
	wave[0].receive_sword_hit(wave[0].max_hp)
	var pouch: GoldPouch = _find_gold_pouch(raids)
	assert_not_null(pouch)
	assert_eq(pouch.global_position, point)
	assert_eq(town.sim.hub_gold, gold)
	assert_eq(town.sim.tax_pot, taxes)

	player.global_position = point + Vector3.UP * 0.02
	player.pick_up_log()
	assert_false(pouch.can_interact(player))
	player.drop_log()
	player.interactor.update_target(player, null)
	assert_same(player.interactor.current_target, pouch)
	assert_eq(player.current_prompt_text(), "[Click / E] Pick up gold pouch (10 gold)")
	player.try_interact()
	assert_eq(player.carried, Player.Carried.GOLD_POUCH)
	assert_true(pouch.is_queued_for_deletion())
	assert_eq(town.sim.hub_gold, gold)
	player.visual.update_motion(0.0, 0.1)
	assert_true(player.visual.carried_gold_pouch.visible)
	assert_false(player.visual.carried_log.visible)

	await wait_physics_frames(2)
	player.interactor.update_target(player, null)
	assert_eq(player.current_prompt_text(), "[Click / E] Drop gold pouch")
	player.try_interact()
	assert_false(player.is_carrying())
	assert_eq(town.sim.hub_gold, gold)
	var dropped: GoldPouch = _find_gold_pouch(main)
	assert_not_null(dropped)
	player.interactor.update_target(player, null)
	assert_same(player.interactor.current_target, dropped)
	player.try_interact()

	var chute: DepositChute = town.hall.get_node("Console/Chute") as DepositChute
	player.global_position = chute.global_position
	player.interactor.current_target = chute
	assert_eq(player.current_prompt_text(), "[Click / E] Deposit gold pouch")
	player.try_interact()
	assert_false(player.is_carrying())
	assert_eq(town.sim.hub_gold, gold + 10)
	assert_eq(town.sim.tax_pot, taxes)
	player.try_interact()
	assert_eq(town.sim.hub_gold, gold + 10, "The chute credits each pouch once")

	assert_true(wave[1].is_retreating)
	point = wave[1].combatant.position
	wave[1].receive_sword_hit(wave[1].max_hp)
	var second_pouch: GoldPouch = _find_gold_pouch(raids)
	assert_not_null(second_pouch)
	assert_eq(second_pouch.global_position, point, "A fleeing bandit still drops one pouch")
	assert_eq(town.sim.hub_gold, gold + 10)


func test_perimeter_warning_recalls_workers_and_guards_engage_through_combat_sim() -> void:
	var barracks: Barracks = town.spawn_finished_building(BuildingRecipe.BARRACKS, PLOT, PI) as Barracks
	barracks.set_physics_process(false)
	town.sim.add_gold(100)
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.SWORD)
	assert_eq(barracks.roster.recruit(ArmyRoster.Kind.FOOT), "")
	var guard: SoldierView = barracks.get_node("Units/FootSoldier1") as SoldierView
	var worker: WorkerAgent = _hire_outside_worker()
	barracks.orders.issue(ArmyOrders.Order.DEFEND_PERIMETER)
	_tick_clock(clock.day_length * 2.0)
	_tick_clock(raids.director.raid_second - RaidDirector.WARNING_SECONDS + 0.001)
	worker.position = town.perimeter.gate_point(8.0)
	town.sim.advance(0.1)
	assert_eq(worker.task, WorkerAgent.Task.RETURN_TO_HALL)
	assert_eq(worker.current_waypoint(), town.perimeter.gate_point(town.gate_outside_depth))
	for waypoint: Vector3 in worker.remaining_route():
		worker.position = waypoint
		town.sim.advance(0.1)
	assert_eq(worker.task, WorkerAgent.Task.SHELTER)
	for tick: int in 900:
		barracks.advance(CombatSim.STEP)
	assert_false(town.sim.is_inside_yard(guard.agent.destination))
	assert_true(guard.agent.has_arrived())

	for index: int in raids.spawn_points.size():
		raids.spawn_points[index] = guard.agent.position + Vector3.BACK
	_tick_clock(RaidDirector.WARNING_SECONDS)
	await wait_physics_frames(2)
	var raider: Bandit = _bandits()[0]
	town.advance_combat(CombatSim.STEP)
	assert_true(guard.agent.engaged)
	assert_lt(raider.combatant.health.hp, raider.max_hp)
	assert_eq(worker.health.hp, worker.health.max_hp)
	assert_eq(worker.task, WorkerAgent.Task.SHELTER)
	raids.advance(RaidController.RETREAT_SECONDS, clock)
	town.sim.advance(0.1)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_TREE)


func _tick_clock(delta: float) -> void:
	clock.advance(delta)
	raids.advance(delta, clock)


func _hire_outside_worker() -> WorkerAgent:
	town.sim.add_planks(20)
	assert_eq(town.sim.try_spawn_worker(town.hall.worker_spawn.global_position).status, HubEconomy.SpawnStatus.SUCCESS)
	var result: HubEconomy.SpawnResult = town.sim.try_spawn_worker(town.hall.worker_spawn.global_position)
	assert_eq(result.status, HubEconomy.SpawnStatus.SUCCESS)
	return result.worker


func _dispatch() -> void:
	town.sim.add_planks(5)
	assert_eq(route.run.stage(BankMarket.PLANKS), "")
	assert_eq(route.run.dispatch(true), "")


func _bandits() -> Array[Bandit]:
	var result: Array[Bandit] = []
	for child: Node in town.get_children():
		if child is Bandit:
			result.append(child as Bandit)
	return result


func _find_gold_pouch(parent: Node) -> GoldPouch:
	for child: Node in parent.get_children():
		if child is GoldPouch and not child.is_queued_for_deletion():
			return child as GoldPouch
	return null

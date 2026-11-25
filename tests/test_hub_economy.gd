extends GutTest
## Hub rules with explicit positions and time, without scene nodes.

const PILE: Vector3 = Vector3(-3.0, 0.0, 0.0)
const CHUTE: Vector3 = Vector3(4.0, 0.0, 1.0)
const GATE_INSIDE: Vector3 = Vector3(0.0, 0.0, 4.0)
const GATE_OUTSIDE: Vector3 = Vector3(0.0, 0.0, 6.0)
const INSIDE_SITE: Vector3 = Vector3(2.0, 0.0, 3.0)
const OUTSIDE_SITE: Vector3 = Vector3(2.0, 0.0, 8.0)
const OUTPUT: Vector3 = Vector3(-3.0, 0.0, -2.0)

var hub: HubEconomy


func before_each() -> void:
	hub = HubEconomy.new()
	hub.set_yard(func(point: Vector3) -> bool: return point.z < 5.0, GATE_INSIDE, GATE_OUTSIDE)
	hub.pile_position = PILE
	hub.hub_position = CHUTE
	hub.output_position = OUTPUT


func _spawn_worker(position: Vector3 = PILE) -> WorkerAgent:
	var result: HubEconomy.SpawnResult = hub.try_spawn_worker(position)
	assert_eq(result.status, HubEconomy.SpawnStatus.SUCCESS)
	return result.worker


func _register_starting_worker() -> WorkerAgent:
	var worker: WorkerAgent = WorkerAgent.new(0, PILE)
	assert_true(hub.register_starting_worker(worker))
	return worker


func _walk_to_end(worker: WorkerAgent) -> void:
	for step: int in 10:
		if not worker.is_walking():
			return
		worker.position = worker.current_waypoint()
		hub.advance(0.0)
	fail_test("The worker did not finish walking")


func _finish_bucking(worker: WorkerAgent) -> void:
	hub.advance(worker.chop_seconds)
	hub.advance(worker.target_tree.fall_seconds)
	hub.advance(worker.buck_seconds)


func _prepare_ground_logs(position: Vector3) -> TreeRecord:
	var tree: TreeRecord = hub.add_tree(position)
	tree.begin_fall(PILE)
	tree.advance(tree.fall_seconds)
	tree.buck()
	return tree


func test_hub_deposit_and_pile_withdrawals_use_separate_totals() -> void:
	watch_signals(hub)
	assert_eq(hub.deposit_planks_at_hub(-1), 0)
	assert_eq(hub.deposit_planks_at_hub(7), 7)
	assert_eq(hub.hub_planks, 7)

	assert_false(hub.autopilot)
	assert_eq(hub.apply_carrier_deposit(4), 4)
	assert_eq(hub.pile_wood, 4)
	assert_eq(hub.hub_planks, 7)
	assert_signal_emitted_with_parameters(hub, "pile_wood_changed", [4], 0)

	hub.add_pile_wood(-1)
	assert_eq(hub.try_take_pile_wood(-1), 0)
	assert_eq(hub.try_take_pile_wood(2), 2)
	assert_eq(hub.try_take_pile_wood(100), 2)
	assert_eq(hub.try_take_pile_wood(1), 0)
	assert_eq(hub.pile_wood, 0)
	assert_eq(hub.hub_planks, 7)
	assert_signal_emitted_with_parameters(hub, "pile_wood_changed", [2], 1)
	assert_signal_emitted_with_parameters(hub, "pile_wood_changed", [0], 2)
	assert_signal_emit_count(hub, "pile_wood_changed", 3)
	assert_signal_emit_count(hub, "board_changed", 4)

	hub.set_autopilot(true)
	assert_eq(hub.apply_carrier_deposit(3), 3, "#63: raw logs go to the input pile even on autopilot")
	assert_eq(hub.hub_planks, 7)
	assert_eq(hub.pile_wood, 3)
	assert_signal_emit_count(hub, "board_changed", 6)


func test_weapons_are_unlocked_by_deposits_and_spent_by_kind() -> void:
	watch_signals(hub)
	assert_false(hub.board_snapshot().weapons.unlocked)
	assert_eq(hub.deposit_weapons_at_hub(WeaponType.Kind.NONE), 0)
	assert_eq(hub.deposit_weapons_at_hub(WeaponType.Kind.BOW, -1), 0)
	assert_false(hub.try_spend_weapons(WeaponType.Kind.SWORD))
	assert_signal_emit_count(hub, "board_changed", 0)

	assert_eq(hub.deposit_weapons_at_hub(WeaponType.Kind.SWORD, 2), 2)
	assert_eq(hub.deposit_weapons_at_hub(WeaponType.Kind.BOW), 1)
	var delivered: HubStockSnapshot.WeaponsSlot = hub.board_snapshot().weapons
	assert_true(delivered.unlocked)
	assert_eq(delivered.value, 3)
	assert_eq(delivered.swords, 2)
	assert_eq(delivered.bows, 1)
	assert_false(hub.try_spend_weapons(WeaponType.Kind.BOW, 2))
	assert_false(hub.try_spend_weapons(WeaponType.Kind.BOW, 0))
	assert_true(hub.try_spend_weapons(WeaponType.Kind.BOW))
	assert_false(hub.try_spend_weapons(WeaponType.Kind.BOW))
	assert_eq(hub.weapon_count(WeaponType.Kind.SWORD), 2)
	assert_true(hub.try_spend_weapons(WeaponType.Kind.SWORD, 2))
	assert_true(hub.board_snapshot().weapons.unlocked)
	assert_eq(hub.board_snapshot().weapons.value, 0)
	assert_eq(delivered.value, 3, "Earlier snapshots preserve the original counts")
	assert_signal_emit_count(hub, "board_changed", 4)


func test_lumberhouse_clamps_puts_and_reports_capacity_and_full_state_on_the_board() -> void:
	assert_eq(hub.pile_capacity, 40)
	watch_signals(hub)
	assert_eq(hub.try_take_pile_wood(1), 0)
	assert_eq(hub.add_pile_wood(0), 0)
	assert_eq(hub.add_pile_wood(100), 40)
	assert_eq(hub.apply_carrier_deposit(2), 0)
	assert_eq(hub.hub_planks, 0)
	var full: HubStockSnapshot = get_signal_parameters(hub, "board_changed", 0)[0]
	assert_eq(full.pile_wood, 40)
	assert_eq(full.pile_capacity, 40)
	assert_true(full.pile_full)

	hub.pile_capacity = 41
	var expanded: HubStockSnapshot = get_signal_parameters(hub, "board_changed", 1)[0]
	assert_eq(expanded.pile_wood, 40)
	assert_eq(expanded.pile_capacity, 41)
	assert_false(expanded.pile_full)
	assert_eq(hub.try_take_pile_wood(1), 1)
	assert_eq(hub.board_snapshot().pile_wood, 39)
	assert_signal_emit_count(hub, "board_changed", 3)


## #49 removed `deposit_stone_at_hub`: raw stone is staged at the masonhouse
## input and never becomes spendable hub stock.
func test_raw_stone_is_staged_never_spendable_and_updates_the_board() -> void:
	assert_false(hub.has_method("deposit_stone_at_hub"), "No raw-stone path to the hub")
	watch_signals(hub)
	assert_eq(hub.add_mason_input(-1), 0)
	assert_eq(hub.add_mason_input(4), 4)
	assert_eq(hub.mason_input, 4)
	assert_eq(hub.hub_stone, 0)
	assert_eq(hub.hub_slabs, 0)
	assert_eq(hub.hub_planks, 0)
	assert_signal_not_emitted(hub, "hub_stone_changed")
	assert_signal_emit_count(hub, "board_changed", 1)

	hub.deposit_planks_at_hub(5)
	assert_eq(hub.hub_planks, 5)
	assert_eq(hub.mason_input, 4, "Plank deposits do not touch stone")
	var snapshot: HubStockSnapshot = hub.board_snapshot()
	assert_eq(snapshot.planks.value, 5)
	assert_eq(snapshot.stone, 0)
	assert_eq(snapshot.mason_input, 4)


func test_loaded_carrier_waits_at_full_lumberhouse_and_keeps_any_overflow() -> void:
	_register_starting_worker()
	hub.deposit_planks_at_hub(10)
	var carrier: WorkerAgent = _spawn_worker(INSIDE_SITE)
	carrier.carry_bundle_size = 2
	var tree: TreeRecord = _prepare_ground_logs(INSIDE_SITE)
	hub.pile_capacity = 2
	hub.add_pile_wood(1)
	hub.advance(0.0)
	_walk_to_end(carrier)
	hub.advance(carrier.pickup_seconds)
	assert_eq(carrier.carried_wood, 2)
	_walk_to_end(carrier)
	watch_signals(carrier)
	hub.advance(carrier.deposit_seconds)
	assert_eq(hub.pile_wood, 2)
	assert_eq(carrier.carried_wood, 1)
	assert_eq(carrier.position, PILE)
	assert_false(carrier.is_walking())
	assert_eq(tree.claimed_by, TreeRecord.UNCLAIMED)
	assert_signal_emitted_with_parameters(carrier, "deposited", [1])
	hub.advance(carrier.deposit_seconds)
	assert_eq(carrier.carried_wood, 1)
	assert_eq(hub.hub_planks, 0)
	assert_signal_emit_count(carrier, "deposited", 1)

	assert_eq(hub.try_take_pile_wood(1), 1)
	hub.advance(carrier.deposit_seconds)
	assert_eq(hub.pile_wood, 2)
	assert_eq(carrier.carried_wood, 0)
	assert_eq(carrier.task, WorkerAgent.Task.IDLE)
	assert_eq(tree.ground_logs, 1)


func test_autopilot_carrier_fetches_output_planks_at_the_rack_never_input_logs() -> void:
	_register_starting_worker()
	hub.deposit_planks_at_hub(10)
	var carrier: WorkerAgent = _spawn_worker(CHUTE)
	hub.add_pile_wood(2)
	hub.add_yard_planks(3)
	hub.advance(0.0)
	assert_eq(carrier.task, WorkerAgent.Task.IDLE, "Autopilot off: output planks stay on the rack")
	assert_eq(hub.hub_planks, 0)
	hub.set_autopilot(true)
	for trip: Array in [[3, 2, 2], [1, 1, 3]]:
		hub.advance(0.0)
		assert_eq(carrier.task, WorkerAgent.Task.FETCH_PLANKS)
		assert_eq(carrier.remaining_route(), [OUTPUT] as Array[Vector3])
		assert_eq(hub.yard_planks, trip[0], "Stock stays on the rack until the carrier arrives")
		_walk_to_end(carrier)
		assert_eq(carrier.carried_planks, trip[1])
		assert_eq(carrier.carried_wood, 0)
		assert_eq(carrier.current_waypoint(), CHUTE)
		_walk_to_end(carrier)
		hub.advance(carrier.deposit_seconds)
		assert_eq(hub.hub_planks, trip[2])
	hub.advance(0.0)
	assert_eq(carrier.task, WorkerAgent.Task.IDLE)
	assert_eq(hub.pile_wood, 2, "Raw input logs never go to the hall")


func test_full_lumberhouse_lets_solo_chopper_finish_tree_and_resumes_after_a_take() -> void:
	var chopper: WorkerAgent = _register_starting_worker()
	var first: TreeRecord = hub.add_tree(INSIDE_SITE)
	var second: TreeRecord = hub.add_tree(INSIDE_SITE + Vector3.RIGHT * 3.0)
	hub.add_tree(INSIDE_SITE + Vector3.RIGHT * 6.0)
	hub.advance(0.0)
	assert_same(chopper.target_tree, first)
	_walk_to_end(chopper)
	assert_eq(chopper.task, WorkerAgent.Task.CHOP)
	hub.add_pile_wood(hub.pile_capacity)
	_finish_bucking(chopper)
	assert_eq(first.ground_logs, first.wood_yield)
	assert_eq(first.claimed_by, TreeRecord.UNCLAIMED)
	hub.advance(0.0)
	assert_eq(chopper.task, WorkerAgent.Task.IDLE)
	assert_eq(second.claimed_by, TreeRecord.UNCLAIMED)
	assert_eq(chopper.carried_wood, 0)

	hub.try_take_pile_wood(1)
	hub.advance(0.0)
	assert_same(chopper.target_tree, first, "The solo chopper resumes hauling its bucked logs")
	_walk_to_end(chopper)
	hub.advance(chopper.pickup_seconds)
	_walk_to_end(chopper)
	hub.advance(chopper.deposit_seconds)
	assert_true(hub.pile_full)
	assert_eq(chopper.task, WorkerAgent.Task.IDLE)

	first.take_logs(first.ground_logs)
	hub.try_take_pile_wood(1)
	hub.advance(0.0)
	assert_same(chopper.target_tree, second, "An open slot lets the chopper claim another tree")


func test_solo_chopper_fetches_output_planks_not_input_logs_when_autopilot_turns_on() -> void:
	var chopper: WorkerAgent = _register_starting_worker()
	var tree: TreeRecord = hub.add_tree(INSIDE_SITE)
	hub.pile_capacity = 1
	hub.add_pile_wood(1)
	hub.add_yard_planks(2)
	hub.set_autopilot(true)
	hub.advance(0.0)
	assert_eq(chopper.task, WorkerAgent.Task.FETCH_PLANKS)
	assert_eq(tree.claimed_by, TreeRecord.UNCLAIMED)
	_walk_to_end(chopper)
	assert_eq(chopper.carried_planks, 2)
	assert_eq(chopper.carried_wood, 0, "Raw input logs stay on the yard")
	assert_eq(hub.pile_wood, 1)
	assert_eq(hub.yard_planks, 0)
	_walk_to_end(chopper)
	hub.advance(chopper.deposit_seconds)
	assert_eq(hub.hub_planks, 2)
	assert_eq(hub.pile_wood, 1, "Autopilot never takes raw logs to the hall")
	hub.advance(0.0)
	assert_null(chopper.target_tree, "The input pile is still full, so no new tree")


func test_free_registration_assigns_existing_first_worker_in_place() -> void:
	var worker: WorkerAgent = hub.add_worker(PILE)
	assert_null(hub.worker_job(worker))
	assert_true(hub.register_starting_worker(worker))
	assert_true(hub.register_starting_worker(worker))
	assert_eq(hub.workers.size(), 1)
	assert_same(hub.workers[0], worker)
	assert_eq(worker.id, 0)
	assert_eq(hub.worker_job(worker).role, HubWorkerJob.Role.CHOPPER)
	assert_eq(hub.worker_job(worker).zone, HubWorkerJob.Zone.INSIDE)
	assert_eq(hub.hub_planks, 0)
	assert_true(hub.can_haul(worker))
	assert_false(hub.register_starting_worker(WorkerAgent.new(0, PILE)))


func test_paid_spawns_assign_all_four_slots_and_enforce_the_cap() -> void:
	hub.deposit_planks_at_hub(50)
	watch_signals(hub)
	var zones: Array[HubWorkerJob.Zone] = [
		HubWorkerJob.Zone.INSIDE, HubWorkerJob.Zone.INSIDE,
		HubWorkerJob.Zone.OUTSIDE, HubWorkerJob.Zone.OUTSIDE,
	]
	var roles: Array[HubWorkerJob.Role] = [
		HubWorkerJob.Role.CHOPPER, HubWorkerJob.Role.CARRIER,
		HubWorkerJob.Role.CHOPPER, HubWorkerJob.Role.CARRIER,
	]
	for index: int in TownSim.MAX_WORKERS:
		var worker: WorkerAgent = _spawn_worker(CHUTE)
		assert_same(hub.workers[index], worker)
		assert_eq(worker.id, index)
		assert_eq(worker.position, CHUTE)
		assert_eq(hub.worker_job(worker).zone, zones[index])
		assert_eq(hub.worker_job(worker).role, roles[index])
		assert_eq(hub.hub_planks, 50 - 10 * (index + 1))
		var snapshot: HubStockSnapshot = get_signal_parameters(hub, "board_changed", index)[0]
		assert_eq(snapshot.worker_count, index + 1)
		assert_eq(snapshot.planks.value, hub.hub_planks)

	var capped: HubEconomy.SpawnResult = hub.try_spawn_worker(PILE)
	assert_eq(capped.status, HubEconomy.SpawnStatus.AT_CAP)
	assert_null(capped.worker)
	assert_eq(hub.hub_planks, 10)
	assert_eq(hub.workers.size(), TownSim.MAX_WORKERS)
	assert_signal_emit_count(hub, "board_changed", TownSim.MAX_WORKERS)


func test_spawn_fails_on_short_hub_stock_even_with_a_full_pile() -> void:
	hub.deposit_planks_at_hub(9)
	hub.add_pile_wood(hub.pile_capacity)
	hub.stock.add_wood(20)
	watch_signals(hub)
	var result: HubEconomy.SpawnResult = hub.try_spawn_worker(PILE)
	assert_eq(result.status, HubEconomy.SpawnStatus.NOT_ENOUGH_PLANKS)
	assert_null(result.worker)
	assert_eq(hub.workers.size(), 0)
	assert_eq(hub.hub_planks, 9)
	assert_eq(hub.pile_wood, hub.pile_capacity)
	assert_eq(hub.stock.wood, 20)
	assert_signal_emit_count(hub, "board_changed", 0)


func test_board_snapshots_update_when_the_roster_or_autopilot_changes() -> void:
	var initial: HubStockSnapshot = hub.board_snapshot()
	watch_signals(hub)
	_register_starting_worker()
	hub.set_autopilot(true)
	hub.set_autopilot(true)
	hub.autopilot = false
	assert_signal_emitted_with_parameters(hub, "autopilot_changed", [true], 0)
	assert_signal_emitted_with_parameters(hub, "autopilot_changed", [false], 1)
	assert_signal_emit_count(hub, "autopilot_changed", 2)
	assert_signal_emit_count(hub, "board_changed", 3)
	var registered: HubStockSnapshot = get_signal_parameters(hub, "board_changed", 0)[0]
	var enabled: HubStockSnapshot = get_signal_parameters(hub, "board_changed", 1)[0]
	assert_eq(initial.worker_display, "0/4")
	assert_eq(registered.worker_display, "1/4")
	assert_eq(enabled.worker_display, "1/4")
	assert_false(registered.autopilot)
	assert_true(enabled.autopilot)
	assert_false(hub.board_snapshot().autopilot)
	assert_eq(enabled.planks.value, 0)
	var locked: Array[HubStockSnapshot.ResourceSlot] = [enabled.planks, enabled.iron, enabled.gold]
	for slot: HubStockSnapshot.ResourceSlot in locked:
		assert_eq(slot.value, 0)
		assert_false(slot.unlocked)


func test_tax_keeps_fractional_progress_as_workers_join_and_leave() -> void:
	hub.advance(20.0)
	assert_eq(hub.tax_pot, 0, "An empty town generates no tax")
	_register_starting_worker()
	for tick: int in 1199:
		hub.advance(1.0 / 60.0)
	assert_eq(hub.tax_pot, 4)
	hub.advance(1.0 / 60.0)
	assert_eq(hub.tax_pot, 5, "One worker earns five coins in 20 seconds")

	hub.advance(5.0)
	hub.deposit_planks_at_hub(10)
	var carrier: WorkerAgent = _spawn_worker()
	hub.advance(7.5)
	assert_eq(hub.tax_pot, 10, "The second worker doubles the rate without resetting progress")
	hub.advance(10.0)
	assert_eq(hub.tax_pot, 15, "Two workers earn five coins in 10 seconds")
	hub.workers.erase(carrier)
	hub.advance(10.0)
	assert_eq(hub.tax_pot, 17)
	hub.advance(10.0)
	assert_eq(hub.tax_pot, 20)


func test_tax_uses_the_hub_roster_including_unassigned_workers() -> void:
	hub.add_worker(PILE)
	hub.advance(20.0)
	assert_eq(hub.tax_pot, 5)


func test_tax_respects_the_configured_rate_and_cap_without_banking_overflow() -> void:
	hub.tax_rate = 0.2
	hub.tax_pot_cap = 3
	_register_starting_worker()
	watch_signals(hub)
	hub.advance(12.5)
	assert_eq(hub.tax_pot, 2)
	hub.advance(50.0)
	assert_eq(hub.tax_pot, 3)
	hub.advance(50.0)
	assert_eq(hub.tax_pot, 3)
	assert_signal_emit_count(hub, "board_changed", 2)

	assert_eq(hub.collect_taxes(), 3)
	hub.advance(4.0)
	assert_eq(hub.tax_pot, 0, "Time and coins beyond the cap are discarded")
	hub.advance(1.0)
	assert_eq(hub.tax_pot, 1)


func test_treasury_spends_gold_all_or_nothing() -> void:
	var hub: HubEconomy = HubEconomy.new()
	hub.add_gold(5)
	watch_signals(hub)
	assert_false(hub.try_take_gold(6))
	assert_false(hub.try_take_gold(0))
	assert_false(hub.try_take_gold(-1))
	assert_eq(hub.hub_gold, 5)
	assert_signal_not_emitted(hub, "board_changed")
	assert_true(hub.try_take_gold(5))
	assert_eq(hub.hub_gold, 0)
	assert_true(hub.board_snapshot().gold.unlocked)
	assert_signal_emit_count(hub, "board_changed", 1)


func test_tax_collection_unlocks_gold_and_updates_the_board_with_the_treasury() -> void:
	_register_starting_worker()
	watch_signals(hub)
	assert_eq(hub.collect_taxes(), 0)
	assert_false(hub.board_snapshot().gold.unlocked)
	assert_signal_emit_count(hub, "board_changed", 0)

	hub.advance(45.0)
	var accrued: HubStockSnapshot = get_signal_parameters(hub, "board_changed", 0)[0]
	assert_eq(accrued.tax_pot, 11)
	assert_eq(accrued.gold.value, 0)
	assert_false(accrued.gold.unlocked)
	assert_eq(hub.collect_taxes(), 11)
	assert_eq(hub.tax_pot, 0)
	assert_eq(hub.hub_gold, 11)
	var collected: HubStockSnapshot = get_signal_parameters(hub, "board_changed", 1)[0]
	assert_eq(collected.tax_pot, 0)
	assert_eq(collected.gold.value, 11)
	assert_true(collected.gold.unlocked)
	assert_false(collected.iron.unlocked)
	assert_eq(collected.iron.value, 0)

	hub.advance(15.0)
	assert_eq(hub.collect_taxes(), 4, "Collecting below the cap preserves fractional progress")
	assert_eq(hub.board_snapshot().gold.value, 15)
	assert_eq(hub.collect_taxes(), 0)
	assert_signal_emit_count(hub, "board_changed", 4)


func test_solo_chopper_hauls_its_own_logs_to_the_input_pile_even_on_autopilot() -> void:
	var worker: WorkerAgent = _register_starting_worker()
	var tree: TreeRecord = hub.add_tree(INSIDE_SITE)
	hub.advance(0.0)
	assert_same(worker.target_tree, tree)
	_walk_to_end(worker)
	_finish_bucking(worker)
	assert_eq(worker.task, WorkerAgent.Task.PICK_UP_LOGS)
	assert_eq(hub.carrier_destination(worker), PILE)
	hub.advance(worker.pickup_seconds)
	_walk_to_end(worker)
	hub.advance(worker.deposit_seconds)
	assert_eq(worker.task, WorkerAgent.Task.RETURN_FOR_LOGS)
	assert_eq(tree.ground_logs, 2)
	assert_eq(hub.pile_wood, 1)
	assert_eq(hub.hub_planks, 0)

	hub.set_autopilot(true)
	_walk_to_end(worker)
	hub.advance(worker.pickup_seconds)
	assert_eq(hub.carrier_destination(worker), PILE, "#63: raw logs never go to the hall")
	assert_eq(worker.current_waypoint(), PILE)
	_walk_to_end(worker)
	hub.advance(worker.deposit_seconds)
	assert_eq(hub.hub_planks, 0)
	assert_eq(hub.pile_wood, 2)


func test_inside_carrier_takes_over_ground_logs_while_solo_chopper_finishes_its_trip() -> void:
	var chopper: WorkerAgent = _register_starting_worker()
	var tree: TreeRecord = hub.add_tree(INSIDE_SITE)
	hub.advance(0.0)
	_walk_to_end(chopper)
	_finish_bucking(chopper)
	hub.advance(chopper.pickup_seconds)
	assert_eq(chopper.carried_wood, 1)

	hub.deposit_planks_at_hub(10)
	var carrier: WorkerAgent = _spawn_worker(tree.position)
	assert_false(hub.can_haul(chopper))
	assert_true(hub.can_haul(carrier))
	hub.advance(0.0)
	assert_null(chopper.target_tree)
	assert_same(carrier.target_tree, tree)
	assert_eq(tree.claimed_by, carrier.id)
	_walk_to_end(chopper)
	hub.advance(chopper.deposit_seconds)
	assert_eq(chopper.task, WorkerAgent.Task.IDLE)
	assert_eq(hub.pile_wood, 1)
	assert_eq(hub.hub_planks, 0)
	assert_eq(carrier.carried_wood, 1)
	assert_eq(tree.ground_logs, 1)
	_walk_to_end(carrier)
	hub.advance(carrier.deposit_seconds)
	assert_eq(hub.pile_wood, 2)
	assert_eq(hub.hub_planks, 0)


func test_fully_staffed_choppers_leave_ground_logs_and_carriers_haul_in_their_zones() -> void:
	hub.deposit_planks_at_hub(40)
	var inside_chopper: WorkerAgent = _spawn_worker()
	var inside_carrier: WorkerAgent = _spawn_worker(OUTSIDE_SITE)
	var outside_chopper: WorkerAgent = _spawn_worker()
	var outside_carrier: WorkerAgent = _spawn_worker(INSIDE_SITE)
	var inside_tree: TreeRecord = hub.add_tree(INSIDE_SITE)
	var outside_tree: TreeRecord = hub.add_tree(OUTSIDE_SITE)

	hub.advance(0.0)
	assert_same(inside_chopper.target_tree, inside_tree)
	assert_same(outside_chopper.target_tree, outside_tree)
	assert_eq(inside_carrier.task, WorkerAgent.Task.IDLE)
	assert_eq(outside_carrier.task, WorkerAgent.Task.IDLE)
	assert_eq(outside_chopper.remaining_route(), [GATE_INSIDE, GATE_OUTSIDE, OUTSIDE_SITE] as Array[Vector3])
	_walk_to_end(inside_chopper)
	_walk_to_end(outside_chopper)
	_finish_bucking(outside_chopper)
	assert_eq(inside_chopper.task, WorkerAgent.Task.IDLE)
	assert_eq(outside_chopper.task, WorkerAgent.Task.IDLE)
	assert_eq(inside_chopper.carried_wood, 0)
	assert_eq(outside_chopper.carried_wood, 0)
	assert_gt(inside_tree.ground_logs, 0)
	assert_gt(outside_tree.ground_logs, 0)

	hub.advance(0.0)
	assert_same(inside_carrier.target_tree, inside_tree)
	assert_same(outside_carrier.target_tree, outside_tree)
	assert_true(hub.is_inside_yard(inside_carrier.target_tree.position))
	assert_false(hub.is_inside_yard(outside_carrier.target_tree.position))
	assert_eq(inside_carrier.remaining_route(), [GATE_OUTSIDE, GATE_INSIDE, INSIDE_SITE] as Array[Vector3])
	assert_eq(outside_carrier.remaining_route(), [GATE_INSIDE, GATE_OUTSIDE, OUTSIDE_SITE] as Array[Vector3])


func test_inside_chopper_reserves_last_inside_tree_while_outside_chopper_can_work() -> void:
	var inside_chopper: WorkerAgent = _register_starting_worker()
	hub.deposit_planks_at_hub(20)
	_spawn_worker()
	var outside_chopper: WorkerAgent = _spawn_worker()
	var recovering: TreeRecord = _prepare_ground_logs(INSIDE_SITE)
	recovering.take_logs(recovering.ground_logs)
	var reserve: TreeRecord = hub.add_tree(Vector3(12.0, 0.0, 0.0))
	var outside: TreeRecord = hub.add_tree(OUTSIDE_SITE)

	hub.advance(0.0)
	assert_eq(inside_chopper.task, WorkerAgent.Task.IDLE)
	assert_true(reserve.is_available())
	assert_same(outside_chopper.target_tree, outside)
	hub.advance(recovering.regrow_seconds)
	assert_same(inside_chopper.target_tree, recovering)


func test_autopilot_keeps_a_loaded_log_carrier_on_its_way_to_the_input_pile() -> void:
	hub.deposit_planks_at_hub(40)
	for slot: int in 3:
		_spawn_worker()
	var carrier: WorkerAgent = _spawn_worker(OUTSIDE_SITE)
	_prepare_ground_logs(OUTSIDE_SITE)
	assert_eq(hub.carrier_destination(carrier), PILE)
	hub.advance(0.0)
	_walk_to_end(carrier)
	hub.advance(carrier.pickup_seconds)
	assert_eq(carrier.remaining_route(), [GATE_OUTSIDE, GATE_INSIDE, PILE] as Array[Vector3])
	_walk_to_end(carrier)
	assert_eq(carrier.task, WorkerAgent.Task.DEPOSIT)

	hub.set_autopilot(true)
	assert_eq(hub.carrier_destination(carrier), PILE)
	hub.advance(carrier.deposit_seconds)
	assert_eq(carrier.carried_wood, 0)
	assert_eq(hub.hub_planks, 0)
	assert_eq(hub.pile_wood, 1, "The log lands in the yard's input, not the hall")


func test_unassigned_worker_in_hub_sim_keeps_old_stock_and_drop_off() -> void:
	hub.set_autopilot(true)
	var worker: WorkerAgent = hub.add_worker(PILE)
	var tree: TreeRecord = hub.add_tree(INSIDE_SITE, 1)
	hub.advance(0.0)
	assert_same(worker.target_tree, tree)
	_walk_to_end(worker)
	_finish_bucking(worker)
	hub.advance(worker.pickup_seconds)
	assert_eq(worker.current_waypoint(), PILE)
	_walk_to_end(worker)
	hub.advance(worker.deposit_seconds)
	assert_eq(hub.stock.wood, 1)
	assert_eq(hub.hub_planks, 0)
	assert_eq(hub.pile_wood, 0)


func test_ingot_deposit_changes_only_iron_and_unlocks_its_snapshot() -> void:
	var hub: HubEconomy = HubEconomy.new()
	hub.deposit_planks_at_hub(4)
	hub.deposit_slabs_at_hub(3)
	hub.add_pile_wood(2)
	watch_signals(hub)

	assert_false(hub.board_snapshot().iron.unlocked)
	assert_eq(hub.deposit_iron_at_hub(0), 0)
	assert_eq(hub.deposit_iron_at_hub(-1), 0)
	assert_signal_not_emitted(hub, "board_changed")

	assert_eq(hub.deposit_iron_at_hub(2), 2)
	assert_eq(hub.deposit_iron_at_hub(1), 1)
	var snapshot: HubStockSnapshot = hub.board_snapshot()
	assert_eq(snapshot.iron.value, 3)
	assert_true(snapshot.iron.unlocked)
	assert_eq(snapshot.planks.value, 4)
	assert_eq(snapshot.slabs.value, 3)
	assert_eq(snapshot.pile_wood, 2)
	assert_eq(snapshot.stone, 0)
	assert_eq(snapshot.gold.value, 0)
	assert_false(snapshot.gold.unlocked)
	assert_signal_emit_count(hub, "board_changed", 2)


func test_caravan_loading_spends_whole_amounts_from_only_the_requested_hub_stock() -> void:
	var hub: HubEconomy = HubEconomy.new()
	hub.deposit_planks_at_hub(4)
	hub.deposit_slabs_at_hub(3)
	hub.deposit_iron_at_hub(2)
	hub.add_pile_wood(5)
	watch_signals(hub)

	assert_false(hub.try_load_caravan(&"logs", 1))
	assert_false(hub.try_load_caravan(BankMarket.PLANKS, 0))
	assert_false(hub.try_load_caravan(BankMarket.SLABS, 4))
	assert_eq(hub.hub_slabs, 3)
	assert_signal_not_emitted(hub, "board_changed")

	assert_true(hub.try_load_caravan(BankMarket.PLANKS, 3))
	assert_eq(hub.hub_planks, 1)
	assert_eq(hub.hub_slabs, 3)
	assert_eq(hub.hub_iron, 2)
	assert_true(hub.try_load_caravan(BankMarket.SLABS, 3))
	assert_true(hub.try_load_caravan(BankMarket.INGOTS, 2))
	assert_eq(hub.hub_slabs, 0)
	assert_eq(hub.hub_iron, 0)
	assert_eq(hub.pile_wood, 5)
	assert_signal_emit_count(hub, "board_changed", 3)


func test_issuing_tools_advances_worker_chop_and_mine_at_125_percent() -> void:
	var sim: HubEconomy = HubEconomy.new()
	sim.set_yard(func(_point: Vector3) -> bool: return true, Vector3.ZERO, Vector3.ZERO)
	var lumberjack: WorkerAgent = WorkerAgent.new(0, Vector3.ZERO)
	sim.register_starting_worker(lumberjack)
	var tree: TreeRecord = sim.add_tree(Vector3(1.0, 0.0, 0.0))
	lumberjack.target_tree = tree
	tree.claimed_by = lumberjack.id
	lumberjack.chop_seconds = 4.0
	lumberjack._set_task(WorkerAgent.Task.CHOP)

	sim.deposit_planks_at_hub(sim.spawn_mason_plank_cost)
	var mason: WorkerAgent = sim.try_spawn_mason(Vector3.ZERO).worker
	var rock: RockRecord = sim.add_rock(Vector3(2.0, 0.0, 0.0))
	mason.target_rock = rock
	rock.claimed_by = mason.id
	mason.mine_seconds = 4.0
	mason._set_task(WorkerAgent.Task.MINE)

	sim.advance(1.0)
	assert_eq(lumberjack.task_time, 1.0)
	assert_eq(mason.task_time, 1.0)
	assert_eq(sim.try_issue_tools(), HubEconomy.ToolsIssueStatus.NOT_ENOUGH_TOOLS)
	sim.deposit_tools_at_hub(3)
	assert_eq(sim.try_issue_tools(3), HubEconomy.ToolsIssueStatus.ISSUED)
	assert_eq(sim.try_issue_tools(), HubEconomy.ToolsIssueStatus.ALREADY_ISSUED)
	assert_eq(sim.hub_tools, 0)

	sim.advance(2.0)
	assert_eq(lumberjack.task_time, 3.5)
	assert_eq(mason.task_time, 3.5)
	assert_eq(lumberjack.task, WorkerAgent.Task.CHOP)
	assert_eq(mason.task, WorkerAgent.Task.MINE)
	sim.advance(0.4)
	assert_eq(lumberjack.task, WorkerAgent.Task.FALL)
	assert_eq(mason.carried_stone, 1)


func test_invalid_recruitment_payment_preserves_all_stock() -> void:
	hub.add_gold(20)
	hub.deposit_weapons_at_hub(WeaponType.Kind.SWORD)
	hub.deposit_planks_at_hub(5)
	hub.deposit_iron_at_hub(2)
	watch_signals(hub)
	assert_false(hub.try_pay_for_recruitment(15, WeaponType.Kind.SWORD, 1, -1, 2))
	assert_false(hub.try_pay_for_recruitment(15, WeaponType.Kind.BOW, 1, 5, 2))
	assert_eq(hub.hub_gold, 20)
	assert_eq(hub.weapon_count(WeaponType.Kind.SWORD), 1)
	assert_eq(hub.hub_planks, 5)
	assert_eq(hub.hub_iron, 2)
	assert_signal_not_emitted(hub, "board_changed")

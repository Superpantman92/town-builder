extends GutTest
## Pure sim tests: no scene, no physics. Positions are set by hand to stand in for walking.

const DROP_OFF: Vector3 = Vector3(0.0, 0.0, 0.0)
const TREE_POSITION: Vector3 = Vector3(6.0, 0.0, 0.0)

var sim: TownSim


func before_each() -> void:
	sim = TownSim.new()
	sim.drop_off_position = DROP_OFF


## Teleports the worker along its route until it stops walking or the step limit runs out.
func walk_to_end(worker: WorkerAgent) -> void:
	for step: int in 10:
		if not worker.is_walking():
			return
		worker.position = worker.current_waypoint()
		sim.advance(0.0)


func finish_bucking(worker: WorkerAgent) -> void:
	sim.advance(worker.chop_seconds)
	sim.advance(worker.target_tree.fall_seconds)
	sim.advance(worker.buck_seconds)


func run_one_loop(worker: WorkerAgent) -> void:
	sim.advance(0.0)
	walk_to_end(worker)
	finish_bucking(worker)
	while worker.task == WorkerAgent.Task.PICK_UP_LOGS:
		sim.advance(worker.pickup_seconds)
		walk_to_end(worker)
		sim.advance(worker.deposit_seconds)
		walk_to_end(worker)


func test_worker_fells_bucks_and_deposits_three_logs_in_separate_trips() -> void:
	var tree: TreeRecord = sim.add_tree(TREE_POSITION)
	var worker: WorkerAgent = sim.add_worker(DROP_OFF)
	watch_signals(sim.stock)
	assert_eq(worker.task, WorkerAgent.Task.IDLE)
	assert_gt(worker.chop_seconds, 2.0)
	assert_eq(tree.wood_yield, 3)
	assert_eq(worker.carry_bundle_size, 1)

	sim.advance(0.0)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_TREE)
	assert_eq(worker.target_tree, tree)
	assert_eq(tree.claimed_by, worker.id)

	walk_to_end(worker)
	assert_eq(worker.task, WorkerAgent.Task.CHOP)
	sim.advance(worker.chop_seconds * 0.5)
	assert_eq(worker.task, WorkerAgent.Task.CHOP)
	assert_false(tree.is_spent)

	sim.advance(worker.chop_seconds * 0.5)
	assert_eq(worker.task, WorkerAgent.Task.FALL)
	assert_eq(tree.growth_stage, TreeRecord.GrowthStage.FALLING)
	assert_true(tree.has_fallen_trunk)
	assert_eq(tree.ground_logs, 0)
	assert_eq(worker.carried_wood, 0)
	sim.advance(tree.fall_seconds * 0.5)
	assert_eq(worker.task, WorkerAgent.Task.FALL, "The worker waits for the trunk to land")
	assert_almost_eq(tree.fall_progress, 0.5, 0.001)
	sim.advance(tree.fall_seconds * 0.5)
	assert_eq(tree.growth_stage, TreeRecord.GrowthStage.STUMP)
	assert_eq(worker.task, WorkerAgent.Task.BUCK)
	sim.advance(worker.buck_seconds * 0.5)
	assert_eq(worker.task, WorkerAgent.Task.BUCK)
	assert_true(tree.has_fallen_trunk)
	assert_eq(tree.ground_logs, 0)
	sim.advance(worker.buck_seconds * 0.5)
	assert_eq(worker.task, WorkerAgent.Task.PICK_UP_LOGS)
	assert_false(tree.has_fallen_trunk)
	assert_eq(tree.ground_logs, 3)

	for deposited_total: int in range(1, 4):
		assert_eq(worker.target_tree, tree)
		sim.advance(worker.pickup_seconds)
		assert_eq(worker.task, WorkerAgent.Task.WALK_TO_DROP_OFF)
		assert_eq(worker.carried_wood, 1)
		assert_eq(tree.ground_logs, 3 - deposited_total)
		assert_eq(sim.stock.wood, deposited_total - 1)
		walk_to_end(worker)
		assert_eq(worker.task, WorkerAgent.Task.DEPOSIT)
		assert_eq(sim.stock.wood, deposited_total - 1)
		sim.advance(worker.deposit_seconds)
		assert_eq(sim.stock.wood, deposited_total)
		assert_signal_emitted_with_parameters(sim.stock, "wood_changed", [deposited_total])
		assert_eq(worker.carried_wood, 0)
		if deposited_total < 3:
			assert_eq(worker.task, WorkerAgent.Task.RETURN_FOR_LOGS)
			assert_eq(tree.claimed_by, worker.id)
			walk_to_end(worker)
			assert_eq(worker.task, WorkerAgent.Task.PICK_UP_LOGS)

	assert_eq(worker.task, WorkerAgent.Task.IDLE)
	assert_null(worker.target_tree)
	assert_eq(tree.claimed_by, TreeRecord.UNCLAIMED)


func test_bundle_picks_up_only_remaining_logs_on_final_trip() -> void:
	var tree: TreeRecord = sim.add_tree(TREE_POSITION, 5)
	var worker: WorkerAgent = sim.add_worker(DROP_OFF)
	worker.carry_bundle_size = 3
	watch_signals(worker)
	run_one_loop(worker)
	assert_signal_emit_count(worker, "deposited", 2)
	assert_signal_emitted_with_parameters(worker, "deposited", [3], 0)
	assert_signal_emitted_with_parameters(worker, "deposited", [2], 1)
	assert_eq(tree.ground_logs, 0)
	assert_eq(sim.stock.wood, 5)


func test_tree_regrows_even_with_logs_on_the_ground() -> void:
	var tree: TreeRecord = sim.add_tree(TREE_POSITION, 2, 16.0)
	tree.begin_fall(DROP_OFF)
	assert_false(tree.is_available(), "A falling tree cannot be claimed")
	sim.advance(tree.fall_seconds)
	assert_eq(tree.growth_stage, TreeRecord.GrowthStage.STUMP)
	tree.buck()
	sim.advance(7.0)
	assert_eq(tree.growth_stage, TreeRecord.GrowthStage.STUMP)
	assert_false(tree.is_available(), "A stump cannot be claimed")
	sim.advance(1.0)
	assert_eq(tree.growth_stage, TreeRecord.GrowthStage.SAPLING)
	assert_eq(tree.ground_logs, 2)
	assert_false(tree.is_available(), "A sapling cannot be claimed")
	sim.advance(7.0)
	assert_true(tree.is_spent, "The tree is still growing before the delay ends")
	sim.advance(1.0)
	assert_eq(tree.growth_stage, TreeRecord.GrowthStage.STANDING)
	assert_false(tree.is_available(), "An unfinished harvest still occupies the site")
	assert_eq(tree.take_logs(2), 2)
	assert_true(tree.is_available())
	tree.begin_fall(DROP_OFF)
	sim.advance(tree.fall_seconds)
	tree.buck()
	assert_eq(tree.ground_logs, 2, "A regrown tree keeps its yield")
	assert_eq(tree.growth_stage, TreeRecord.GrowthStage.STUMP, "Each fall restarts the timer")


func test_worker_starts_another_loop_while_trees_stand() -> void:
	sim.add_tree(TREE_POSITION, 1)
	sim.add_tree(Vector3(-5.0, 0.0, 0.0), 1)
	var worker: WorkerAgent = sim.add_worker(DROP_OFF)
	run_one_loop(worker)
	run_one_loop(worker)
	assert_eq(sim.stock.wood, 2)
	assert_eq(sim.standing_tree_count(), 0, "Both trees are still regrowing")
	sim.advance(1.0)
	assert_eq(worker.task, WorkerAgent.Task.IDLE)


func test_claim_prefers_the_nearest_inside_tree_over_a_closer_outside_tree() -> void:
	sim.set_yard(func(point: Vector3) -> bool: return point.x < 0.0, Vector3.ZERO, Vector3.ZERO)
	var outside: TreeRecord = sim.add_tree(Vector3.RIGHT)
	sim.add_tree(Vector3.LEFT * 8.0)
	var nearest_inside: TreeRecord = sim.add_tree(Vector3.LEFT * 4.0)
	var worker: WorkerAgent = sim.add_worker(DROP_OFF)
	assert_eq(sim.claim_nearest_tree(worker), nearest_inside)
	assert_true(outside.is_available())


func test_worker_reserves_last_inside_tree_until_another_regrows() -> void:
	sim.set_yard(func(point: Vector3) -> bool: return point.x < 0.0, Vector3.ZERO, Vector3.ZERO)
	var outside: TreeRecord = sim.add_tree(Vector3.RIGHT)
	var recovering: TreeRecord = sim.add_tree(Vector3.LEFT, 1, 16.0)
	var reserve: TreeRecord = sim.add_tree(Vector3.LEFT * 4.0)
	var worker: WorkerAgent = sim.add_worker(Vector3.LEFT)
	recovering.begin_fall(worker.position)
	sim.advance(recovering.fall_seconds)
	recovering.buck()
	recovering.take_logs(1)

	sim.advance(8.0)
	assert_eq(worker.task, WorkerAgent.Task.IDLE, "The worker waits in the yard while the sapling grows")
	assert_null(worker.target_tree)
	assert_true(reserve.is_available(), "The last standing inside tree stays available")
	assert_true(outside.is_available(), "The worker leaves outside trees alone during regrowth")

	sim.advance(8.0)
	assert_eq(worker.target_tree, recovering, "The worker can claim an inside tree once the supply recovers")
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_TREE)


func test_pending_inside_claim_keeps_a_second_worker_from_taking_the_reserve() -> void:
	sim.set_yard(func(point: Vector3) -> bool: return point.x < 0.0, Vector3.ZERO, Vector3.ZERO)
	var first_tree: TreeRecord = sim.add_tree(Vector3.LEFT)
	var reserve: TreeRecord = sim.add_tree(Vector3.LEFT * 4.0)
	var first: WorkerAgent = sim.add_worker(Vector3.LEFT)
	var second: WorkerAgent = sim.add_worker(Vector3.LEFT)

	sim.advance(0.0)
	assert_eq(first.target_tree, first_tree)
	assert_eq(second.task, WorkerAgent.Task.IDLE)
	assert_true(reserve.is_available())


func test_second_worker_does_not_break_the_first() -> void:
	var near_tree: TreeRecord = sim.add_tree(Vector3(2.0, 0.0, 0.0), 1)
	var far_tree: TreeRecord = sim.add_tree(Vector3(-8.0, 0.0, 0.0), 1)
	var first: WorkerAgent = sim.add_worker(DROP_OFF)
	var second: WorkerAgent = sim.add_worker(DROP_OFF)
	assert_ne(first, second)
	assert_ne(first.id, second.id)

	sim.advance(0.0)
	assert_eq(first.target_tree, near_tree)
	assert_eq(second.target_tree, far_tree, "Workers never share a tree")

	walk_to_end(first)
	walk_to_end(second)
	finish_bucking(first)
	sim.advance(first.pickup_seconds)
	walk_to_end(first)
	walk_to_end(second)
	sim.advance(first.deposit_seconds)
	assert_eq(sim.stock.wood, 2, "Both workers deposit into the same town stock")
	assert_eq(first.task, WorkerAgent.Task.IDLE)
	assert_eq(second.task, WorkerAgent.Task.IDLE)


func test_worker_cap_leaves_room_for_four() -> void:
	for index: int in TownSim.MAX_WORKERS:
		assert_not_null(sim.add_worker(DROP_OFF))
	assert_null(sim.add_worker(DROP_OFF), "The town refuses workers beyond the cap")
	assert_eq(sim.workers.size(), 4)


func test_routes_cross_the_wall_through_the_gate() -> void:
	var gate_inside: Vector3 = Vector3(0.0, 0.0, 4.0)
	var gate_outside: Vector3 = Vector3(0.0, 0.0, 6.0)
	sim.set_yard(func(point: Vector3) -> bool: return point.z < 5.0, gate_inside, gate_outside)
	var inside: Vector3 = Vector3(-1.0, 0.0, 1.0)
	var outside: Vector3 = Vector3(4.0, 0.0, 8.0)
	assert_eq(sim.plan_route(inside, outside), [gate_inside, gate_outside, outside] as Array[Vector3])
	assert_eq(sim.plan_route(outside, inside), [gate_outside, gate_inside, inside] as Array[Vector3])
	assert_eq(sim.plan_route(inside, Vector3(1.0, 0.0, 2.0)), [Vector3(1.0, 0.0, 2.0)] as Array[Vector3])


func test_worker_cannot_chop_before_reaching_the_tree() -> void:
	sim.add_tree(TREE_POSITION, 1)
	var worker: WorkerAgent = sim.add_worker(DROP_OFF)
	sim.advance(0.0)
	sim.advance(100.0)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_TREE, "Standing still never reaches the tree")
	assert_eq(sim.stock.wood, 0)

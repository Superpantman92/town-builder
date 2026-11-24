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


func run_one_loop(worker: WorkerAgent) -> void:
	sim.advance(0.0)
	walk_to_end(worker)
	sim.advance(worker.chop_seconds)
	walk_to_end(worker)
	sim.advance(worker.deposit_seconds)


func test_worker_follows_task_flow_from_chop_to_deposit() -> void:
	var tree: TreeRecord = sim.add_tree(TREE_POSITION, 1)
	var worker: WorkerAgent = sim.add_worker(DROP_OFF)
	assert_eq(worker.task, WorkerAgent.Task.IDLE)

	sim.advance(0.0)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_TREE, "Idle worker heads for a standing tree")
	assert_eq(worker.target_tree, tree)
	assert_eq(tree.claimed_by, worker.id, "The tree is claimed so no one else takes it")

	walk_to_end(worker)
	assert_eq(worker.task, WorkerAgent.Task.CHOP, "Arriving at the tree starts the chop")
	sim.advance(worker.chop_seconds * 0.5)
	assert_eq(worker.task, WorkerAgent.Task.CHOP, "Chopping takes time")
	assert_false(tree.is_spent)

	sim.advance(worker.chop_seconds * 0.5)
	assert_true(tree.is_spent, "Finishing the chop fells the tree")
	assert_eq(worker.carried_wood, 1, "The worker carries the tree's wood")
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_DROP_OFF)
	assert_eq(sim.stock.wood, 0, "Wood only counts once deposited")

	walk_to_end(worker)
	assert_eq(worker.task, WorkerAgent.Task.DEPOSIT)
	sim.advance(worker.deposit_seconds)
	assert_eq(worker.task, WorkerAgent.Task.IDLE, "No trees left, so the worker idles")
	assert_eq(worker.carried_wood, 0)


func test_deposit_increases_wood_stock_by_tree_yield() -> void:
	sim.add_tree(TREE_POSITION, 3)
	var worker: WorkerAgent = sim.add_worker(DROP_OFF)
	watch_signals(sim.stock)
	run_one_loop(worker)
	assert_eq(sim.stock.wood, 3)
	assert_signal_emitted_with_parameters(sim.stock, "wood_changed", [3])


func test_spent_tree_rejects_a_further_chop() -> void:
	var tree: TreeRecord = sim.add_tree(TREE_POSITION, 2)
	assert_eq(tree.chop(), 2)
	assert_true(tree.is_spent)
	assert_eq(tree.chop(), 0, "A spent tree gives no more wood")
	assert_false(tree.is_available(), "A spent tree cannot be claimed")
	var worker: WorkerAgent = sim.add_worker(DROP_OFF)
	sim.advance(1.0)
	assert_eq(worker.task, WorkerAgent.Task.IDLE, "There is nothing left to chop")


func test_worker_starts_another_loop_while_trees_stand() -> void:
	sim.add_tree(TREE_POSITION, 1)
	sim.add_tree(Vector3(-5.0, 0.0, 0.0), 1)
	var worker: WorkerAgent = sim.add_worker(DROP_OFF)
	run_one_loop(worker)
	run_one_loop(worker)
	assert_eq(sim.stock.wood, 2)
	assert_eq(sim.standing_tree_count(), 0, "Trees do not respawn")
	sim.advance(1.0)
	assert_eq(worker.task, WorkerAgent.Task.IDLE)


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
	sim.advance(first.chop_seconds)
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

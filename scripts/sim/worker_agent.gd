class_name WorkerAgent
extends RefCounted
## One worker's rules: an explicit task state and the data that task needs.
##
## The agent never moves itself. Presentation (or a test) walks the body
## toward `current_waypoint()` and writes the result back into `position`;
## `advance()` then decides what happens next. This keeps the rules free of
## meshes and physics, and lets any number of agents share one `TownSim`.

signal task_changed(task: Task)
signal deposited(amount: int)

## Lumberjack loop. Tasks are data so later jobs can reuse the same agent.
enum Task { IDLE, WALK_TO_TREE, CHOP, WALK_TO_DROP_OFF, DEPOSIT }

## Distance at which an intermediate waypoint (such as the gate) counts as reached.
const WAYPOINT_REACH: float = 0.3

var id: int = 0
var task: Task = Task.IDLE
var position: Vector3 = Vector3.ZERO
var target_tree: TreeRecord = null
var carried_wood: int = 0
## Seconds spent in the current task. Drives the chop and deposit timers.
var task_time: float = 0.0
var chop_seconds: float = 2.0
var deposit_seconds: float = 0.5

var _route: Array[Vector3] = []
var _final_reach: float = WAYPOINT_REACH


func _init(agent_id: int = 0, start_position: Vector3 = Vector3.ZERO) -> void:
	id = agent_id
	position = start_position


func is_walking() -> bool:
	return task == Task.WALK_TO_TREE or task == Task.WALK_TO_DROP_OFF


## The point the body should steer toward, or the current position when standing still.
func current_waypoint() -> Vector3:
	if not is_walking() or _route.is_empty():
		return position
	return _route[0]


func remaining_route() -> Array[Vector3]:
	return _route.duplicate()


## 0..1 progress through the chop, for presentation.
func chop_progress() -> float:
	if task != Task.CHOP or chop_seconds <= 0.0:
		return 0.0
	return clampf(task_time / chop_seconds, 0.0, 1.0)


func advance(sim: TownSim, delta: float) -> void:
	task_time += delta
	match task:
		Task.IDLE:
			_find_work(sim)
		Task.WALK_TO_TREE:
			if target_tree == null or target_tree.is_spent:
				_release_tree()
				_set_task(Task.IDLE)
			elif _follow_route():
				_set_task(Task.CHOP)
		Task.CHOP:
			if task_time >= chop_seconds:
				_finish_chop(sim)
		Task.WALK_TO_DROP_OFF:
			if _follow_route():
				_set_task(Task.DEPOSIT)
		Task.DEPOSIT:
			if task_time >= deposit_seconds:
				_deposit(sim)


func _find_work(sim: TownSim) -> void:
	var tree: TreeRecord = sim.claim_nearest_tree(self)
	if tree == null:
		return
	target_tree = tree
	_start_route(sim, tree.position, tree.reach)
	_set_task(Task.WALK_TO_TREE)


func _finish_chop(sim: TownSim) -> void:
	var tree: TreeRecord = target_tree
	target_tree = null
	var wood: int = tree.chop() if tree != null else 0
	if wood <= 0:
		_set_task(Task.IDLE)
		return
	carried_wood += wood
	_start_route(sim, sim.drop_off_position, sim.drop_off_reach)
	_set_task(Task.WALK_TO_DROP_OFF)


func _deposit(sim: TownSim) -> void:
	var amount: int = carried_wood
	carried_wood = 0
	sim.stock.add_wood(amount)
	deposited.emit(amount)
	_set_task(Task.IDLE)


func _release_tree() -> void:
	if target_tree != null and target_tree.claimed_by == id:
		target_tree.claimed_by = TreeRecord.UNCLAIMED
	target_tree = null


func _start_route(sim: TownSim, destination: Vector3, final_reach: float) -> void:
	_route = sim.plan_route(position, destination)
	_final_reach = final_reach


## Pops reached waypoints. Returns true once the final destination is in reach.
func _follow_route() -> bool:
	while not _route.is_empty():
		var is_last: bool = _route.size() == 1
		var reach: float = _final_reach if is_last else WAYPOINT_REACH
		if _flat_distance(position, _route[0]) > reach:
			return false
		_route.pop_front()
	return true


func _set_task(new_task: Task) -> void:
	task = new_task
	task_time = 0.0
	task_changed.emit(task)


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

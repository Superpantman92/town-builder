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
enum Task {
	IDLE, WALK_TO_TREE, CHOP, FALL, BUCK, PICK_UP_LOGS, WALK_TO_DROP_OFF, DEPOSIT, RETURN_FOR_LOGS,
	## Autopilot: fetch planks from the lumber yard's output rack for the hall.
	FETCH_PLANKS,
	## Lumber yard: walk to the saw station, then saw logs into planks there.
	WALK_TO_STATION, SAW,
	## Construction: walk to a site, then hammer it (driven by `HubWorkerJob`).
	WALK_TO_SITE, BUILD,
}

const DEFAULT_CHOP_SECONDS: float = 5.5
const DEFAULT_BUCK_SECONDS: float = 4.0
const DEFAULT_CARRY_BUNDLE_SIZE: int = 1

## Distance at which an intermediate waypoint (such as the gate) counts as reached.
const WAYPOINT_REACH: float = 0.3
const WORK_SITE_REACH: float = 0.12

var id: int = 0
var task: Task = Task.IDLE
var position: Vector3 = Vector3.ZERO
var target_tree: TreeRecord = null
var carried_wood: int = 0
## Planks fetched from the lumber yard's output rack on their way to the hall.
var carried_planks: int = 0
## True while this worker stands at the saw and the saw is turning logs into planks.
var saw_active: bool = false
## Seconds spent in the current task.
var task_time: float = 0.0
var chop_seconds: float = DEFAULT_CHOP_SECONDS
var buck_seconds: float = DEFAULT_BUCK_SECONDS
var carry_bundle_size: int = DEFAULT_CARRY_BUNDLE_SIZE
var pickup_seconds: float = 0.4
var deposit_seconds: float = 0.5

var _route: Array[Vector3] = []
var _final_reach: float = WAYPOINT_REACH


func _init(agent_id: int = 0, start_position: Vector3 = Vector3.ZERO) -> void:
	id = agent_id
	position = start_position


func is_walking() -> bool:
	return task in [
		Task.WALK_TO_TREE, Task.WALK_TO_DROP_OFF, Task.RETURN_FOR_LOGS, Task.FETCH_PLANKS,
		Task.WALK_TO_SITE, Task.WALK_TO_STATION,
	]


## The point the body should steer toward, or the current position when standing still.
func current_waypoint() -> Vector3:
	if not is_walking() or _route.is_empty():
		return position
	return _route[0]


func remaining_route() -> Array[Vector3]:
	return _route.duplicate()


func is_chopping() -> bool:
	return task == Task.CHOP or task == Task.BUCK


func is_building() -> bool:
	return task == Task.BUILD


func is_sawing() -> bool:
	return task == Task.SAW and saw_active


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
				target_tree.begin_fall(position)
				_set_task(Task.FALL)
		Task.FALL:
			if target_tree.growth_stage != TreeRecord.GrowthStage.FALLING:
				_set_task(Task.BUCK)
		Task.BUCK:
			if task_time >= buck_seconds:
				target_tree.buck()
				_set_task(Task.PICK_UP_LOGS)
		Task.RETURN_FOR_LOGS:
			if _follow_route():
				_set_task(Task.PICK_UP_LOGS)
		Task.PICK_UP_LOGS:
			if task_time >= pickup_seconds:
				_pick_up_logs(sim)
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
	_route_to_work_site(sim)
	_set_task(Task.WALK_TO_TREE)


func _route_to_work_site(sim: TownSim) -> void:
	var work_site: Vector3 = target_tree.work_position(position)
	var reach: float = target_tree.reach if work_site == target_tree.position else WORK_SITE_REACH
	_start_route(sim, work_site, reach)


func _pick_up_logs(sim: TownSim) -> void:
	carried_wood = target_tree.take_logs(maxi(carry_bundle_size, 1))
	if carried_wood == 0:
		_release_tree()
		_set_task(Task.IDLE)
		return
	_start_route(sim, sim.drop_off_position, sim.drop_off_reach)
	_set_task(Task.WALK_TO_DROP_OFF)


func _deposit(sim: TownSim) -> void:
	var amount: int = carried_wood
	carried_wood = 0
	sim.stock.add_wood(amount)
	deposited.emit(amount)
	if target_tree.ground_logs > 0:
		_route_to_work_site(sim)
		_set_task(Task.RETURN_FOR_LOGS)
	else:
		_release_tree()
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

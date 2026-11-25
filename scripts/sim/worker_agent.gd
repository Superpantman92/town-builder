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

## Which job family drives this agent. Lumberjacks chop trees and haul logs /
## planks; stonemasons (#49) mine inside rocks, cut slabs, and haul slabs.
## The same task states and routing serve both trades.
enum Trade { LUMBER, MASON }

## Lumberjack loop. Tasks are data so later jobs can reuse the same agent.
enum Task {
	IDLE, WALK_TO_TREE, CHOP, FALL, BUCK, PICK_UP_LOGS, WALK_TO_DROP_OFF, DEPOSIT, RETURN_FOR_LOGS,
	## Autopilot: fetch planks from the lumber yard's output rack for the hall.
	FETCH_PLANKS,
	## Processing bench: walk to the station, then work it there. For a
	## lumberjack this saws logs into planks; for a mason it cuts stone into slabs.
	WALK_TO_STATION, SAW,
	## Construction: walk to a site, then hammer it (driven by `HubWorkerJob`).
	WALK_TO_SITE, BUILD,
	## Stonemasons: walk to an inside rock, strike it until a chunk breaks off.
	WALK_TO_ROCK, MINE,
	## Autopilot: fetch slabs from the masonhouse's output rack for the hall.
	FETCH_SLABS,
	## Refinery: report to the furnace and tend it until released.
	WALK_TO_SMELTER, SMELT,
	KNOCKED_DOWN, RETURN_TO_HALL, SHELTER,
}

const DEFAULT_CHOP_SECONDS: float = 5.5
const DEFAULT_BUCK_SECONDS: float = 4.0
const DEFAULT_CARRY_BUNDLE_SIZE: int = 1
const DEFAULT_MINE_SECONDS: float = 3.0

## Distance at which an intermediate waypoint (such as the gate) counts as reached.
const WAYPOINT_REACH: float = 0.3
const WORK_SITE_REACH: float = 0.12
const CHOP_REACH: float = 0.06
## Radius of the worker capsule in peasant_worker.tscn.
const BODY_RADIUS: float = 0.3

var id: int = 0
var trade: Trade = Trade.LUMBER
var task: Task = Task.IDLE
var position: Vector3 = Vector3.ZERO
## Outside slots can be struck by raiders using the same health as combat units.
var health: Health
var raid_target: Combatant
var target_tree: TreeRecord = null
var carried_wood: int = 0
## Planks fetched from the lumber yard's output rack on their way to the hall.
var carried_planks: int = 0
## A raw stone chunk on its way to the masonhouse input pile.
var carried_stone: int = 0
## Slabs fetched from the masonhouse's output rack on their way to the hall.
var carried_slabs: int = 0
## The rock a mason has claimed, or null.
var target_rock: RockRecord = null
## True while this worker stands at the saw and the saw is turning logs into planks.
var saw_active: bool = false
## Seconds spent in the current task.
var task_time: float = 0.0
var chop_seconds: float = DEFAULT_CHOP_SECONDS
var buck_seconds: float = DEFAULT_BUCK_SECONDS
var mine_seconds: float = DEFAULT_MINE_SECONDS
var carry_bundle_size: int = DEFAULT_CARRY_BUNDLE_SIZE
var pickup_seconds: float = 0.4
var deposit_seconds: float = 0.5

var _route: Array[Vector3] = []
var _final_reach: float = WAYPOINT_REACH


func _init(agent_id: int = 0, start_position: Vector3 = Vector3.ZERO) -> void:
	id = agent_id
	position = start_position


func enable_raid_hits(max_hp: int) -> void:
	raid_target = Combatant.new(position, Combatant.Faction.TOWN, max_hp)
	health = raid_target.health
	health.died.connect(_knock_down)


func _knock_down() -> void:
	_release_tree()
	_route.clear()
	saw_active = false
	_set_task(Task.KNOCKED_DOWN)


func is_walking() -> bool:
	return (task == Task.FALL and not _route.is_empty()) or task in [
		Task.WALK_TO_TREE, Task.WALK_TO_DROP_OFF, Task.RETURN_FOR_LOGS, Task.FETCH_PLANKS,
		Task.WALK_TO_SITE, Task.WALK_TO_STATION, Task.WALK_TO_ROCK, Task.FETCH_SLABS,
		Task.WALK_TO_SMELTER, Task.RETURN_TO_HALL,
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


func is_mining() -> bool:
	return task == Task.MINE


## True while anything (log, plank, stone chunk, slab) is in this worker's hands.
func is_carrying() -> bool:
	return carried_wood > 0 or carried_planks > 0 or carried_stone > 0 or carried_slabs > 0


func is_mason() -> bool:
	return trade == Trade.MASON


func is_building() -> bool:
	return task == Task.BUILD


func is_sawing() -> bool:
	return task == Task.SAW and saw_active


func advance(sim: TownSim, delta: float) -> void:
	task_time += delta * sim.worker_strike_speed() if task == Task.CHOP else delta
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
				if _route.is_empty():
					_route_to_buck_site(sim)
				if _follow_route():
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
	var approach: Array[Vector3] = sim.plan_route(position, target_tree.position)
	var from: Vector3 = approach[-2] if approach.size() > 1 else position
	var work_site: Vector3 = target_tree.work_position(from)
	var reach: float = target_tree.reach if work_site == target_tree.position else CHOP_REACH
	_start_route(sim, work_site, reach)


func _route_to_buck_site(sim: TownSim) -> void:
	_start_route(sim, target_tree.buck_position(position), WORK_SITE_REACH)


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


func _release_rock() -> void:
	if target_rock != null and target_rock.claimed_by == id:
		target_rock.claimed_by = RockRecord.UNCLAIMED
	target_rock = null


func _start_route(sim: TownSim, destination: Vector3, final_reach: float) -> void:
	_route = _plan_route(sim, destination)
	_final_reach = final_reach


func _plan_route(sim: TownSim, destination: Vector3) -> Array[Vector3]:
	var route: Array[Vector3] = sim.plan_route(position, destination)
	for tree: TreeRecord in sim.trees:
		if tree.collision_radius <= 0.0:
			continue
		var start: Vector3 = position
		var detoured: Array[Vector3] = []
		for point: Vector3 in route:
			detoured.append_array(_around_trunk(tree, start, point))
			detoured.append(point)
			start = point
		route = detoured
	return route


static func _around_trunk(tree: TreeRecord, from: Vector3, to: Vector3) -> Array[Vector3]:
	var center: Vector2 = Vector2(tree.collision_center.x, tree.collision_center.z)
	var start: Vector2 = Vector2(from.x, from.z) - center
	var end: Vector2 = Vector2(to.x, to.z) - center
	var radius: float = tree.collision_radius + BODY_RADIUS
	if Geometry2D.get_closest_point_to_segment(Vector2.ZERO, start, end).length() >= radius:
		return []
	# Use an octagon wide enough for the capsule to cut intermediate corners.
	const CORNERS: int = 8
	var ring_radius: float = (radius + WAYPOINT_REACH) / cos(PI / CORNERS)
	var graph: AStar2D = AStar2D.new()
	graph.add_point(CORNERS, start)
	graph.add_point(CORNERS + 1, end)
	for index: int in CORNERS:
		var corner: Vector2 = Vector2.RIGHT.rotated(TAU * index / CORNERS) * ring_radius
		graph.add_point(index, corner)
		if Geometry2D.get_closest_point_to_segment(Vector2.ZERO, start, corner).length() >= radius:
			graph.connect_points(index, CORNERS)
		if Geometry2D.get_closest_point_to_segment(Vector2.ZERO, end, corner).length() >= radius:
			graph.connect_points(index, CORNERS + 1)
	for index: int in CORNERS:
		graph.connect_points(index, (index + 1) % CORNERS)
	var detour: Array[Vector3] = []
	for id: int in graph.get_id_path(CORNERS, CORNERS + 1):
		if id < CORNERS:
			var point: Vector2 = center + graph.get_point_position(id)
			detour.append(Vector3(point.x, to.y, point.y))
	return detour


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

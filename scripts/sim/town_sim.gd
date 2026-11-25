class_name TownSim
extends RefCounted
## The town economy without any meshes: wood stock, trees, workers, routing.
##
## Call `advance(delta)` once per tick. Scene nodes read this state; tests can
## build a `TownSim` directly and drive it with explicit positions and time.

## Later design: two workers inside the walls and two outside. Only one is placed today.
const MAX_WORKERS: int = 4

var stock: TownStock = TownStock.new()
var trees: Array[TreeRecord] = []
var workers: Array[WorkerAgent] = []
var drop_off_position: Vector3 = Vector3.ZERO
## How close a worker must stand to the drop-off to deposit.
var drop_off_reach: float = 0.9

## Returns true for points inside the walls. Without walls everything is "outside".
var _is_inside_yard: Callable = func(_point: Vector3) -> bool: return false
var _gate_inside: Vector3 = Vector3.ZERO
var _gate_outside: Vector3 = Vector3.ZERO
## Optional scene-provided detour for a route segment that touches the yard.
var yard_detour: Callable


## Routes between the yard and the outside go through these two gate points.
func set_yard(is_inside: Callable, gate_inside: Vector3, gate_outside: Vector3) -> void:
	_is_inside_yard = is_inside
	_gate_inside = gate_inside
	_gate_outside = gate_outside


func add_tree(
	position: Vector3,
	wood_yield: int = TreeRecord.DEFAULT_WOOD_YIELD,
	regrow_seconds: float = TreeRecord.DEFAULT_REGROW_SECONDS
) -> TreeRecord:
	var tree: TreeRecord = TreeRecord.new(position, wood_yield, regrow_seconds)
	trees.append(tree)
	return tree


## Returns null when the town already has `MAX_WORKERS`.
func add_worker(position: Vector3) -> WorkerAgent:
	if workers.size() >= MAX_WORKERS:
		push_warning("TownSim already has %d workers" % MAX_WORKERS)
		return null
	var worker: WorkerAgent = WorkerAgent.new(workers.size(), position)
	workers.append(worker)
	return worker


func advance(delta: float) -> void:
	for tree: TreeRecord in trees:
		tree.advance(delta)
	for worker: WorkerAgent in workers:
		worker.advance(self, delta)


## Multiplier on worker strike progress. The hub can improve it for its roster.
func worker_strike_speed() -> float:
	return 1.0


func standing_tree_count() -> int:
	var count: int = 0
	for tree: TreeRecord in trees:
		if not tree.is_spent:
			count += 1
	return count


func claim_nearest_tree(worker: WorkerAgent) -> TreeRecord:
	var nearest_inside: TreeRecord = null
	var nearest_outside: TreeRecord = null
	var inside_distance: float = INF
	var outside_distance: float = INF
	var available_inside: int = 0
	var inside_recovering_or_claimed: bool = false
	for tree: TreeRecord in trees:
		var inside: bool = is_inside_yard(tree.position)
		var distance: float = worker.position.distance_squared_to(tree.position)
		if inside:
			if not tree.is_available():
				inside_recovering_or_claimed = true
				continue
			available_inside += 1
			if distance < inside_distance:
				nearest_inside = tree
				inside_distance = distance
		elif tree.is_available() and distance < outside_distance:
			nearest_outside = tree
			outside_distance = distance
	# An existing claim can also turn into a stump before the next tree regrows.
	# Keep one tree available and wait for the yard supply instead of going outside.
	if inside_recovering_or_claimed and available_inside <= 1:
		return null
	var target: TreeRecord = nearest_inside if nearest_inside != null else nearest_outside
	if target != null:
		target.claimed_by = worker.id
	return target


func is_inside_yard(point: Vector3) -> bool:
	return bool(_is_inside_yard.call(point))


## Waypoints from `from` to `to`, detouring through the gate when crossing the wall.
func plan_route(from: Vector3, to: Vector3, use_worker_detours: bool = true) -> Array[Vector3]:
	var route: Array[Vector3] = []
	var from_inside: bool = is_inside_yard(from)
	if from_inside != is_inside_yard(to):
		if from_inside:
			route.append(_gate_inside)
			route.append(_gate_outside)
		else:
			route.append(_gate_outside)
			route.append(_gate_inside)
	route.append(to)
	if not use_worker_detours or not yard_detour.is_valid():
		return route
	var detoured: Array[Vector3] = []
	var start: Vector3 = from
	for point: Vector3 in route:
		if is_inside_yard(start) or is_inside_yard(point):
			var corners: Array[Vector3] = yard_detour.call(start, point)
			detoured.append_array(corners)
		detoured.append(point)
		start = point
	return detoured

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


## Routes between the yard and the outside go through these two gate points.
func set_yard(is_inside: Callable, gate_inside: Vector3, gate_outside: Vector3) -> void:
	_is_inside_yard = is_inside
	_gate_inside = gate_inside
	_gate_outside = gate_outside


func add_tree(position: Vector3, wood_yield: int = 1) -> TreeRecord:
	var tree: TreeRecord = TreeRecord.new(position, wood_yield)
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
	for worker: WorkerAgent in workers:
		worker.advance(self, delta)


func standing_tree_count() -> int:
	var count: int = 0
	for tree: TreeRecord in trees:
		if not tree.is_spent:
			count += 1
	return count


func claim_nearest_tree(worker: WorkerAgent) -> TreeRecord:
	var best: TreeRecord = null
	var best_distance: float = INF
	for tree: TreeRecord in trees:
		if not tree.is_available():
			continue
		var distance: float = worker.position.distance_squared_to(tree.position)
		if distance < best_distance:
			best = tree
			best_distance = distance
	if best != null:
		best.claimed_by = worker.id
	return best


func is_inside_yard(point: Vector3) -> bool:
	return bool(_is_inside_yard.call(point))


## Waypoints from `from` to `to`, detouring through the gate when crossing the wall.
func plan_route(from: Vector3, to: Vector3) -> Array[Vector3]:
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
	return route

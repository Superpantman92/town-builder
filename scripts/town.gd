class_name Town
extends Node3D
## Owns the hub economy and binds the town's trees, lumberhouse, hall, and workers to it.

signal wood_changed(total: int)

const WORKER_SCENE: PackedScene = preload("res://scenes/peasant_worker.tscn")

## Optional. When set, workers route through its gate instead of through the wall.
@export var perimeter: PerimeterWalls
## Optional. Workers pass through the town leader instead of getting stuck on them.
@export var leader: PhysicsBody3D
@export var hall: TownHall
## How far inside the yard workers line up before walking out of the gate.
@export var gate_inside_depth: float = 1.0
## How far outside the gate workers walk before turning toward a tree.
@export var gate_outside_depth: float = 1.5
## Coins generated per worker per second.
@export_range(0.0, 1.0, 0.005, "or_greater") var tax_rate: float = HubEconomy.DEFAULT_TAX_RATE
@export_range(1, 100, 1, "or_greater") var tax_pot_cap: int = HubEconomy.DEFAULT_TAX_POT_CAP

var sim: HubEconomy = HubEconomy.new()
var _worker_views: Array[PeasantWorker] = []
var _lumberhouse: Lumberhouse


func _ready() -> void:
	sim.tax_rate = tax_rate
	sim.tax_pot_cap = tax_pot_cap
	if perimeter != null:
		sim.set_yard(
			perimeter.is_inside_perimeter,
			perimeter.gate_point(-gate_inside_depth),
			perimeter.gate_point(gate_outside_depth)
		)
	for child: Node in get_children():
		if child is HarvestableTree:
			var tree_view: HarvestableTree = child as HarvestableTree
			tree_view.bind(sim.add_tree(
				tree_view.global_position, tree_view.wood_yield, tree_view.regrow_seconds
			))
		elif child is Lumberhouse:
			_lumberhouse = child as Lumberhouse
			sim.pile_position = _lumberhouse.delivery_position()
			sim.drop_off_reach = _lumberhouse.reach
			_lumberhouse.bind(sim)
		elif child is PeasantWorker:
			var worker_view: PeasantWorker = child as PeasantWorker
			var agent: WorkerAgent = WorkerAgent.new(0, worker_view.global_position)
			if sim.register_starting_worker(agent):
				_bind_worker(worker_view, agent)
	if hall != null:
		sim.hub_position = hall.delivery_position()
		hall.bind(sim, _try_spawn_worker)
	sim.yard_detour = _worker_detour
	sim.hub_wood_changed.connect(wood_changed.emit)


func _worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	var points: Array[Vector3] = hall.worker_detour(from, to) if hall != null else []
	points.append(to)
	var result: Array[Vector3] = []
	var start: Vector3 = from
	for point: Vector3 in points:
		if _lumberhouse != null:
			result.append_array(_lumberhouse.worker_detour(start, point))
		result.append(point)
		start = point
	result.pop_back()
	return result


func _try_spawn_worker() -> HubEconomy.SpawnStatus:
	# Both outside slots start here and follow the yard's gate route to work.
	var start: Vector3 = hall.worker_spawn.global_position
	var result: HubEconomy.SpawnResult = sim.try_spawn_worker(start)
	if result.status != HubEconomy.SpawnStatus.SUCCESS:
		return result.status
	var worker_view: PeasantWorker = WORKER_SCENE.instantiate() as PeasantWorker
	worker_view.name = "Worker%d" % (result.worker.id + 1)
	worker_view.position = to_local(start)
	add_child(worker_view)
	_bind_worker(worker_view, result.worker)
	return result.status


func _bind_worker(worker_view: PeasantWorker, agent: WorkerAgent) -> void:
	worker_view.bind(agent)
	if leader != null:
		worker_view.add_collision_exception_with(leader)
	# Carriers share delivery waypoints and cross each other at the gate.
	for other: PeasantWorker in _worker_views:
		worker_view.add_collision_exception_with(other)
	_worker_views.append(worker_view)


func _physics_process(delta: float) -> void:
	sim.advance(delta)

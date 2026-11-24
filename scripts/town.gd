class_name Town
extends Node3D
## Scene glue for the town economy. Owns one `TownSim` and binds its children to it.
##
## Children that are `HarvestableTree`, `DropOff`, or `PeasantWorker` are
## registered at start. Adding a second worker is just another child scene.

signal wood_changed(total: int)

## Optional. When set, workers route through its gate instead of through the wall.
@export var perimeter: PerimeterWalls
## Optional. Workers pass through the town leader instead of getting stuck on them.
@export var leader: PhysicsBody3D
## How far inside the yard workers line up before walking out of the gate.
@export var gate_inside_depth: float = 1.0
## How far outside the gate workers walk before turning toward a tree.
@export var gate_outside_depth: float = 1.5

var sim: TownSim = TownSim.new()


func _ready() -> void:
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
		elif child is DropOff:
			var drop_off: DropOff = child as DropOff
			sim.drop_off_position = drop_off.global_position
			sim.drop_off_reach = drop_off.reach
			drop_off.bind(sim.stock)
		elif child is PeasantWorker:
			var worker_view: PeasantWorker = child as PeasantWorker
			var agent: WorkerAgent = sim.add_worker(worker_view.global_position)
			if agent != null:
				worker_view.bind(agent)
			if leader != null:
				worker_view.add_collision_exception_with(leader)
	sim.stock.wood_changed.connect(wood_changed.emit)


func _physics_process(delta: float) -> void:
	sim.advance(delta)

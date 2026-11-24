extends GutTest
## Scene wiring for the lumberjack loop in the main scene, plus one live run.

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const WORKER_SCENE: PackedScene = preload("res://scenes/peasant_worker.tscn")

var main: Node3D
var town: Town
var walls: PerimeterWalls
var player: Player


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	walls = main.get_node("PerimeterWalls") as PerimeterWalls
	player = main.get_node("Player") as Player
	player.set_physics_process(false)


func after_each() -> void:
	Engine.time_scale = 1.0


func workers() -> Array[PeasantWorker]:
	var found: Array[PeasantWorker] = []
	for child: Node in town.get_children():
		if child is PeasantWorker:
			found.append(child as PeasantWorker)
	return found


func test_main_has_one_lumberjack_trees_and_a_drop_off_inside_the_walls() -> void:
	assert_eq(workers().size(), 1, "Exactly one worker ships in the scene")
	assert_eq(town.sim.workers.size(), 1)
	assert_eq(workers()[0].agent, town.sim.workers[0], "The body is bound to its sim agent")
	assert_gt(town.sim.standing_tree_count(), 0, "At least one harvestable tree stands")
	var inside_count: int = 0
	var outside_count: int = 0
	for child: Node in town.get_children():
		if child is HarvestableTree:
			var tree_view: HarvestableTree = child as HarvestableTree
			assert_has(town.sim.trees, tree_view.record, "The tree is registered with the sim")
			if walls.is_inside_perimeter(tree_view.global_position):
				inside_count += 1
			else:
				outside_count += 1
	assert_gt(inside_count, 0, "At least one harvestable tree grows inside")
	assert_gt(outside_count, 0, "At least one harvestable tree grows outside")
	var drop_off: DropOff = town.get_node("DropOff") as DropOff
	assert_true(walls.is_inside_perimeter(drop_off.global_position), "The drop-off is inside the walls")
	assert_eq(town.sim.drop_off_position, drop_off.global_position)


func test_tree_view_shows_a_stump_when_spent() -> void:
	var tree_view: HarvestableTree = town.get_node("HarvestableTreeEast") as HarvestableTree
	assert_false(tree_view.stump.visible)
	tree_view.record.chop()
	assert_true(tree_view.stump.visible, "A spent tree shows its stump")
	var other: HarvestableTree = town.get_node("HarvestableTreeWest") as HarvestableTree
	assert_false(other.stump.visible, "Felling one tree leaves the other standing")


func test_worker_scene_can_be_instanced_twice() -> void:
	var sim: TownSim = TownSim.new()
	var first: PeasantWorker = WORKER_SCENE.instantiate() as PeasantWorker
	var second: PeasantWorker = WORKER_SCENE.instantiate() as PeasantWorker
	add_child_autofree(first)
	add_child_autofree(second)
	first.bind(sim.add_worker(Vector3.ZERO))
	second.bind(sim.add_worker(Vector3.ONE))
	assert_ne(first.agent, second.agent)
	assert_eq(sim.workers.size(), 2)


func test_planned_routes_avoid_the_palisade() -> void:
	await wait_physics_frames(2)
	var worker: PeasantWorker = workers()[0]
	var drop_off: Vector3 = town.sim.drop_off_position
	for tree: TreeRecord in town.sim.trees:
		var drop_reach: float = town.sim.drop_off_reach
		for leg: Array in [[drop_off, tree.position, drop_reach, tree.reach],
				[tree.position, drop_off, tree.reach, drop_reach]]:
			var points: Array[Vector3] = [leg[0]]
			points.append_array(town.sim.plan_route(leg[0], leg[1]))
			if walls.is_inside_perimeter(tree.position):
				assert_eq(points.size(), 2, "Inside trees have a direct route")
			else:
				assert_eq(points.size(), 4, "Crossing the wall routes through both gate points")
			# The worker starts and stops at reach distance from the drop-off and the tree.
			for index: int in points.size() - 1:
				var from: Vector3 = points[index]
				var to: Vector3 = points[index + 1]
				var start: Vector3 = from.move_toward(to, leg[2]) if index == 0 else from
				var end: Vector3 = to.move_toward(from, leg[3] - 0.05) if index == points.size() - 2 else to
				start.y = 2.3
				end.y = 2.3
				var hit: KinematicCollision3D = KinematicCollision3D.new()
				var blocked: bool = worker.test_move(Transform3D(Basis.IDENTITY, start), end - start, hit)
				assert_false(blocked, "Route leg %s -> %s is clear (hit %s)" % [
					start, end, hit.get_collider() if blocked else null])
	var outside_tree: HarvestableTree = town.get_node("HarvestableTreeWest") as HarvestableTree
	var straight_start: Vector3 = drop_off.move_toward(
		outside_tree.global_position, town.sim.drop_off_reach
	) + Vector3.UP * 0.1
	var straight: Vector3 = outside_tree.global_position - straight_start
	straight.y = 0.0
	var hit: KinematicCollision3D = KinematicCollision3D.new()
	assert_true(worker.test_move(Transform3D(Basis.IDENTITY, straight_start), straight, hit))
	assert_eq(hit.get_collider(), walls, "A direct route to the west tree hits the wall")


func test_lumberjack_harvests_all_trees_and_uses_the_gate() -> void:
	Engine.time_scale = 4.0
	var worker: PeasantWorker = workers()[0]
	var saw_outside: Array[bool] = [false]
	var cross_points: Array[Vector3] = []
	var was_inside: Array[bool] = [walls.is_inside_perimeter(worker.global_position)]
	var track: Callable = func() -> void:
		var inside: bool = walls.is_inside_perimeter(worker.global_position)
		if not inside:
			saw_outside[0] = true
		if inside != was_inside[0]:
			cross_points.append(worker.global_position)
			was_inside[0] = inside
	get_tree().physics_frame.connect(track)
	await wait_until(func() -> bool: return town.sim.stock.wood >= 3, 45.0)
	get_tree().physics_frame.disconnect(track)
	assert_eq(town.sim.stock.wood, 3, "The lumberjack deposited a log from each tree")
	var yard_tree: HarvestableTree = town.get_node("HarvestableTreeYard") as HarvestableTree
	assert_true(yard_tree.record.is_spent)
	assert_eq(town.sim.standing_tree_count(), 0, "All three trees are spent")
	assert_true(saw_outside[0], "The lumberjack left the yard")
	assert_eq(cross_points.size(), 4, "Out and back once for each outside tree")
	var gate: Vector3 = walls.gate_point(0.0)
	for point: Vector3 in cross_points:
		assert_lt(Vector2(point.x - gate.x, point.z - gate.z).length(), 1.0,
			"Crossed the wall line at the gate: %s" % point)
	assert_eq((main.get_node("Hud/WoodCounter") as Label).text, "Wood: 3", "The counter follows the stock")

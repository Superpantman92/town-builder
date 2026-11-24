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
	assert_true(walls.is_inside_perimeter(workers()[0].global_position), "The worker starts inside")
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
				var local_position: Vector3 = walls.to_local(tree_view.global_position)
				assert_gt(Vector2(local_position.x, local_position.z).length(), walls.inner_radius)
				assert_gt(local_position.z, walls.gate_center.z, "Outside trees are past the gate line")
	assert_eq(inside_count, 3, "Three harvestable trees grow inside")
	assert_gt(outside_count, 0, "At least one harvestable tree grows outside")
	assert_eq(town.sim.standing_tree_count(), inside_count + outside_count)
	var drop_off: DropOff = town.get_node("DropOff") as DropOff
	assert_true(walls.is_inside_perimeter(drop_off.global_position), "The drop-off is inside the walls")
	assert_eq(town.sim.drop_off_position, drop_off.global_position)


func test_tree_view_shows_growth_stages_and_restores_the_trunk_collider() -> void:
	var tree_view: HarvestableTree = town.get_node("HarvestableTreeYard") as HarvestableTree
	var other: HarvestableTree = town.get_node("HarvestableTreeYardWest") as HarvestableTree
	var shape: CylinderShape3D = tree_view.trunk_collision.shape as CylinderShape3D
	var other_shape: CylinderShape3D = other.trunk_collision.shape as CylinderShape3D
	var full_height: float = shape.height
	var full_center: Vector3 = tree_view.trunk_collision.position
	assert_eq(tree_view.record.regrow_seconds, tree_view.regrow_seconds)

	tree_view.record.chop()
	assert_true(tree_view.stump.visible, "A spent tree shows its stump")
	assert_false(other.stump.visible, "Felling one tree leaves the other standing")
	assert_lt(shape.height, full_height, "The stump has a low collider")
	assert_eq(other_shape.height, full_height, "Other trees keep their colliders")

	var half_delay: float = tree_view.regrow_seconds * 0.5
	town.sim.advance(half_delay)
	assert_false(tree_view.stump.visible)
	assert_true(tree_view.standing.visible, "The sapling is visible halfway through the delay")
	assert_between(tree_view.standing.scale.y, 0.1, 0.6)
	assert_eq(tree_view.standing.rotation.z, 0.0, "The sapling is upright")
	assert_lt(shape.height, full_height)

	town.sim.advance(half_delay)
	assert_true(tree_view.standing.visible)
	assert_eq(tree_view.standing.scale, Vector3.ONE)
	assert_eq(shape.height, full_height, "The standing collider is restored")
	assert_eq(tree_view.trunk_collision.position, full_center)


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


func test_lumberjack_keeps_harvesting_after_regrowth_without_leaving_the_yard() -> void:
	Engine.time_scale = 4.0
	var worker: PeasantWorker = workers()[0]
	var saw_outside: Array[bool] = [false]
	var track: Callable = func() -> void:
		if not walls.is_inside_perimeter(worker.global_position):
			saw_outside[0] = true
	get_tree().physics_frame.connect(track)
	await wait_until(func() -> bool: return town.sim.stock.wood >= 4, 65.0)
	get_tree().physics_frame.disconnect(track)
	assert_gte(town.sim.stock.wood, 4, "Four logs from three yard trees require a repeat harvest")
	assert_false(saw_outside[0], "The lumberjack stayed inside for the whole run")
	assert_eq((main.get_node("Hud/WoodCounter") as Label).text, "Wood: %d" % town.sim.stock.wood)

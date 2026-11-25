extends GutTest
## Scene wiring for the lumberjack loop in the main scene, plus one live run.

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const LUMBER_YARD_POSITION: Vector3 = Vector3(-0.8, 2.2, -14.8)
const WORKER_SCENE: PackedScene = preload("res://scenes/peasant_worker.tscn")
const BROADLEAF: PackedScene = preload("res://assets/models/nature/tree_broadleaf.glb")

var main: Node3D
var town: Town
var walls: PerimeterWalls
var player: Player


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	# #62: the yard starts without a lumberhouse; build the first one where
	# the old pre-placed one stood so these existing cases keep their layout.
	town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, LUMBER_YARD_POSITION)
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
	assert_true(walls.is_inside_perimeter(player.global_position), "The player spawns inside")
	var inside_count: int = 0
	var outside_count: int = 0
	var trees: Array[HarvestableTree] = []
	var drop_off: Lumberhouse = town.get_node("Lumberhouse") as Lumberhouse
	var scatter: ScatteredProps = main.get_node("ScatteredProps") as ScatteredProps
	for child: Node in town.get_children():
		if child is HarvestableTree:
			var tree_view: HarvestableTree = child as HarvestableTree
			trees.append(tree_view)
			assert_has(town.sim.trees, tree_view.record, "The tree is registered with the sim")
			var local: Vector3 = walls.to_local(tree_view.global_position)
			var canopy: float = ScatteredProps.CANOPY_RADIUS
			var radius: float = Vector2(local.x, local.z).length()
			assert_gt(tree_view.global_position.distance_to(drop_off.global_position), canopy + 0.6)
			if local.z + canopy > 0.0:
				assert_gt(absf(local.x) - canopy, scatter.gate_lane_half_width, "The gate lane is clear")
			if walls.is_inside_perimeter(tree_view.global_position):
				inside_count += 1
				assert_between(radius, 12.0, walls.inner_radius - canopy)
				_assert_fall_clears_walls_and_pile(tree_view, drop_off.global_position)
				for side: float in [-1.0, 1.0]:
					var tree: TreeRecord = tree_view.record
					var lateral: Vector3 = tree.preferred_fall_direction.cross(Vector3.UP)
					var stance: Vector3 = tree.work_position(tree.position + lateral * side * 3.0)
					assert_true(walls.is_inside_perimeter(stance))
					assert_gt((stance - tree.position).dot(lateral * side), 0.0,
						"The worker chops on the side they approached from")
			else:
				outside_count += 1
				assert_gt(radius - canopy, walls.inner_radius)
				assert_gt(local.z - canopy, walls.gate_center.z, "Outside trees are past the gate line")
	assert_eq(inside_count, 3, "Three harvestable trees grow inside")
	assert_gt(outside_count, 0, "At least one harvestable tree grows outside")
	assert_eq(town.sim.standing_tree_count(), inside_count + outside_count)
	assert_true(walls.is_inside_perimeter(drop_off.global_position), "The drop-off is inside the walls")
	assert_eq(town.sim.drop_off_position, drop_off.delivery_position())
	for index: int in trees.size():
		for other: int in range(index + 1, trees.size()):
			assert_gt(trees[index].global_position.distance_to(trees[other].global_position),
				ScatteredProps.CANOPY_RADIUS * 2.0, "Standing canopies have space between them")


func _assert_fall_clears_walls_and_pile(tree: HarvestableTree, pile: Vector3) -> void:
	var model: MeshInstance3D = tree.toppling.get_node("Broadleaf/Tree") as MeshInstance3D
	var vertices: PackedVector3Array = model.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var furthest: float = 0.0
	var nearest_pile: float = INF
	for step: int in range(13):
		var angle: float = -PI * 0.5 * step / 12.0
		for vertex: Vector3 in vertices:
			var world: Vector3 = tree.to_global(
				(vertex * model.get_parent_node_3d().scale).rotated(Vector3.BACK, angle)
			)
			var local: Vector3 = walls.to_local(world)
			furthest = maxf(furthest, Vector2(local.x, local.z).length())
			nearest_pile = minf(nearest_pile, Vector2(world.x - pile.x, world.z - pile.z).length())
	assert_lt(furthest, walls.inner_radius, "The whole topple clears the walls")
	assert_gt(nearest_pile, 0.6, "The whole topple clears the log pad")


## Measure the bark along the stance's approach at the peasant's shoulder height.
func _bark_radius(tree: HarvestableTree, stance: Vector3) -> float:
	var model: MeshInstance3D = tree.standing.get_node("Broadleaf/Tree") as MeshInstance3D
	var center: Vector3 = tree.record.position + tree.record.trunk_center_offset
	var ends: Vector3 = Vector3(stance.x, center.y + 1.15, stance.z)
	var start: Vector3 = center + Vector3.UP * 1.15
	var local_start: Vector3 = model.to_local(start)
	var local_end: Vector3 = model.to_local(ends)
	var faces: PackedVector3Array = model.mesh.get_faces()
	var radius: float = 0.0
	for index: int in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(
			local_start, local_end, faces[index], faces[index + 1], faces[index + 2]
		)
		if hit != null:
			radius = maxf(radius, start.distance_to(model.to_global(hit)))
	return radius


func test_chop_work_position_clears_the_bark_on_each_side() -> void:
	var tree: HarvestableTree = town.get_node("HarvestableTreeYard") as HarvestableTree
	var center: Vector3 = tree.record.position + tree.record.trunk_center_offset
	for index: int in 8:
		var approach: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * index / 8.0)
		var stance: Vector3 = tree.record.work_position(center + approach * 4.0)
		var bark_radius: float = _bark_radius(tree, stance)
		assert_gt(bark_radius, 0.65, "The measurement found the bark")
		assert_between(center.distance_to(stance) - bark_radius, 0.35, 0.65)
		assert_gt(approach.dot(stance - center), 0.0, "The stance stays on the approaching side")


func test_lumberjack_reaches_chop_outside_the_bark_and_moves_beside_the_log() -> void:
	Engine.time_scale = 3.0
	var worker: PeasantWorker = workers()[0]
	var agent: WorkerAgent = worker.agent
	await wait_until(func() -> bool: return agent.task == WorkerAgent.Task.CHOP, 25.0)
	assert_eq(agent.task, WorkerAgent.Task.CHOP)
	if agent.task != WorkerAgent.Task.CHOP:
		return
	var tree: HarvestableTree
	for child: Node in town.get_children():
		if child is HarvestableTree and (child as HarvestableTree).record == agent.target_tree:
			tree = child as HarvestableTree
			break
	assert_not_null(tree)
	var chop: Vector3 = agent.position
	chop.y = tree.record.position.y
	var bark_radius: float = _bark_radius(tree, chop)
	assert_gt(bark_radius, 0.65)
	assert_gt(chop.distance_to(tree.record.position + tree.record.trunk_center_offset), bark_radius)

	await wait_until(func() -> bool: return agent.task == WorkerAgent.Task.BUCK, 20.0)
	assert_eq(agent.task, WorkerAgent.Task.BUCK)
	var from_log: Vector3 = agent.position - tree.fallen_trunk.global_position
	var log_mesh: CylinderMesh = tree.fallen_trunk.mesh as CylinderMesh
	assert_lt(absf(from_log.dot(tree.record.fall_direction)), log_mesh.height * 0.5,
		"The worker is alongside the log")
	assert_gt(absf(from_log.dot(tree.record.fall_direction.cross(Vector3.UP))), log_mesh.bottom_radius,
		"The worker is outside the fallen bark")


func test_tree_view_shows_growth_stages_and_restores_the_trunk_collider() -> void:
	var tree_view: HarvestableTree = town.get_node("HarvestableTreeYard") as HarvestableTree
	var other: HarvestableTree = town.get_node("HarvestableTreeYardWest") as HarvestableTree
	var shape: CylinderShape3D = tree_view.trunk_collision.shape as CylinderShape3D
	var other_shape: CylinderShape3D = other.trunk_collision.shape as CylinderShape3D
	var full_height: float = shape.height
	var full_radius: float = shape.radius
	var full_center: Vector3 = tree_view.trunk_collision.position
	assert_eq(tree_view.record.regrow_seconds, tree_view.regrow_seconds)
	assert_between(full_height, 2.4, 2.9)
	assert_between(full_radius, 0.98, 1.08)
	var broadleaf: Node3D = tree_view.standing.get_node("Broadleaf") as Node3D
	var mesh_view: MeshInstance3D = broadleaf.get_node("Tree") as MeshInstance3D
	var falling_view: MeshInstance3D = tree_view.toppling.get_node("Broadleaf/Tree") as MeshInstance3D
	assert_eq(broadleaf.scene_file_path, BROADLEAF.resource_path)
	assert_eq(falling_view.mesh, mesh_view.mesh)
	assert_almost_eq(mesh_view.get_aabb().size.y * broadleaf.scale.y, 8.0, 0.1)
	assert_eq(tree_view.standing.global_position, falling_view.global_position)

	var record: TreeRecord = tree_view.record
	assert_eq(record.fall_seconds, tree_view.fall_seconds)
	assert_not_null(tree_view.impact.stream, "The tree has a local impact sound")
	record.begin_fall(Vector3.ZERO)
	assert_true(tree_view.toppling.visible, "The broadleaf stays visible during the fall")
	assert_false(tree_view.fallen_trunk.visible)
	assert_false(tree_view.standing.visible)
	assert_true(tree_view.stump.visible, "Felling exposes the stump")
	assert_false(other.stump.visible, "Felling one tree leaves the other standing")
	assert_lt(shape.height, full_height, "The stump has a low collider")
	assert_eq(other_shape.height, full_height, "Other trees keep their colliders")

	record.advance(tree_view.fall_seconds * 0.5)
	assert_almost_eq(tree_view.toppling.rotation.z, -PI * 0.125, 0.001)
	assert_eq(falling_view.global_position, tree_view.global_position, "The base stays fixed")
	assert_almost_eq(tree_view.fall_site.global_basis.x, record.fall_direction, Vector3.ONE * 0.001)
	record.advance(tree_view.fall_seconds * 0.5)
	assert_almost_eq(tree_view.toppling.rotation.z, -PI * 0.5, 0.001)
	assert_false(tree_view.toppling.visible)
	assert_true(tree_view.impact.playing, "The thud starts on impact")
	assert_true(tree_view.fallen_trunk.visible, "The trunk stays on the ground during bucking")
	assert_eq(tree_view.ground_logs.get_child_count(), 0)
	record.buck()
	assert_false(tree_view.fallen_trunk.visible)
	assert_eq(tree_view.ground_logs.get_child_count(), record.wood_yield)
	record.take_logs(1)
	assert_eq(tree_view.ground_logs.get_child_count(), record.wood_yield - 1)

	var half_delay: float = tree_view.regrow_seconds * 0.5
	record.advance(half_delay)
	assert_false(tree_view.stump.visible)
	assert_true(tree_view.standing.visible, "The sapling is visible halfway through the delay")
	assert_between(tree_view.standing.scale.y, 0.1, 0.6)
	assert_eq(tree_view.standing.rotation.z, 0.0, "The sapling is upright")
	assert_lt(shape.height, full_height)
	assert_lt(shape.radius, full_radius)

	assert_eq(tree_view.ground_logs.get_child_count(), record.wood_yield - 1,
		"The sapling and the remaining logs coexist")
	record.advance(half_delay)
	assert_true(tree_view.standing.visible)
	assert_eq(tree_view.standing.scale, Vector3.ONE)
	assert_eq(shape.height, full_height, "The standing collider is restored")
	assert_eq(shape.radius, full_radius)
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


func test_planned_routes_avoid_the_palisade_hall_and_trunks() -> void:
	await wait_physics_frames(2)
	var worker: PeasantWorker = workers()[0]
	var probe: WorkerAgent = WorkerAgent.new()
	var drop_off: Vector3 = town.sim.drop_off_position
	for tree: TreeRecord in town.sim.trees:
		var inside: bool = walls.is_inside_perimeter(tree.position)
		var drop_reach: float = town.sim.drop_off_reach
		probe.position = drop_off
		probe.target_tree = tree
		probe._route_to_work_site(town.sim)
		var approach: Array[Vector3] = [drop_off]
		approach.append_array(probe.remaining_route())
		probe.position = approach.back()
		probe._start_route(town.sim, drop_off, drop_reach)
		var back: Array[Vector3] = [probe.position]
		back.append_array(probe.remaining_route())
		for leg: Array in [[approach, drop_reach, 0.0], [back, 0.0, drop_reach]]:
			var points: Array[Vector3] = leg[0]
			assert_eq(
				points.has(walls.gate_point(-town.gate_inside_depth)), not inside,
				"Only outside routes use the gate"
			)
			assert_eq(points.has(walls.gate_point(town.gate_outside_depth)), not inside)
			for index: int in points.size() - 1:
				var from: Vector3 = points[index]
				var to: Vector3 = points[index + 1]
				var start: Vector3 = from.move_toward(to, leg[1]) if index == 0 else from
				var end: Vector3 = to.move_toward(from, leg[2]) if index == points.size() - 2 else to
				start.y = 2.3
				end.y = 2.3
				var hit: KinematicCollision3D = KinematicCollision3D.new()
				var blocked: bool = worker.test_move(Transform3D(Basis.IDENTITY, start), end - start, hit)
				assert_false(blocked, "Route leg %s -> %s is clear (hit %s)" % [
					start, end, hit.get_collider() if blocked else null])
	var outside_tree: HarvestableTree = town.get_node("HarvestableTreeWest") as HarvestableTree
	var inside_tree: HarvestableTree = town.get_node("HarvestableTreeYardWest") as HarvestableTree
	var straight_start: Vector3 = inside_tree.global_position + Vector3(0.0, 0.1, 1.3)
	var straight: Vector3 = outside_tree.global_position - straight_start
	straight.y = 0.0
	var hit: KinematicCollision3D = KinematicCollision3D.new()
	assert_true(worker.test_move(Transform3D(Basis.IDENTITY, straight_start), straight, hit))
	assert_eq(hit.get_collider(), walls, "A direct route to the west tree hits the wall")


func test_lumberhouse_racks_fill_through_capacity_and_show_full() -> void:
	var lumberhouse: Lumberhouse = town.get_node("Lumberhouse") as Lumberhouse
	assert_eq(lumberhouse.capacity, 40)
	assert_eq(lumberhouse.stack.get_child_count(), 0)
	assert_false(lumberhouse.full_sign.visible)
	for total: int in range(1, lumberhouse.capacity + 1):
		assert_eq(town.sim.add_pile_wood(1), 1)
		assert_eq(lumberhouse.stack.get_child_count(), total)
		assert_eq(lumberhouse.full_sign.visible, total == lumberhouse.capacity)
	assert_gt((lumberhouse.stack.get_child(10) as Node3D).position.y,
		(lumberhouse.stack.get_child(0) as Node3D).position.y, "The stack builds upward")
	assert_eq(town.sim.add_pile_wood(1), 0)
	assert_eq(town.sim.try_take_pile_wood(1), 1)
	assert_eq(lumberhouse.stack.get_child_count(), 39)
	assert_false(lumberhouse.full_sign.visible)


func test_worker_routes_around_the_solid_lumberhouse_from_behind() -> void:
	await wait_physics_frames(2)
	var worker: PeasantWorker = workers()[0]
	var lumberhouse: Lumberhouse = town.get_node("Lumberhouse") as Lumberhouse
	var start: Vector3 = lumberhouse.global_position + Vector3(0.0, 0.1, -1.46)
	var finish: Vector3 = lumberhouse.delivery_position() + Vector3.UP * 0.1
	var hit: KinematicCollision3D = KinematicCollision3D.new()
	assert_true(worker.test_move(Transform3D(Basis.IDENTITY, start), finish - start, hit))
	assert_eq(hit.get_collider(), lumberhouse)

	var route: Array[Vector3] = town.sim.plan_route(start, finish)
	assert_gt(route.size(), 1)
	assert_eq(route.back(), finish)
	for waypoint: Vector3 in route:
		assert_true(walls.is_inside_perimeter(waypoint))
		var point: Vector3 = Vector3(waypoint.x, start.y, waypoint.z)
		var blocked: bool = worker.test_move(Transform3D(Basis.IDENTITY, start), point - start, hit)
		assert_false(blocked, "Route leg %s -> %s is clear (hit %s)" % [
			start, point, hit.get_collider() if blocked else null])
		start = point


func test_lumberjack_keeps_harvesting_after_regrowth_without_leaving_the_yard() -> void:
	Engine.time_scale = 8.0
	var worker: PeasantWorker = workers()[0]
	var drop_off: Lumberhouse = town.get_node("Lumberhouse") as Lumberhouse
	var harvests: Dictionary[TreeRecord, int] = {}
	var deposits: Array[int] = []
	var saw_outside: Array[bool] = [false]
	var track: Callable = func() -> void:
		if not walls.is_inside_perimeter(worker.global_position):
			saw_outside[0] = true
	get_tree().physics_frame.connect(track)
	worker.agent.task_changed.connect(func(task: WorkerAgent.Task) -> void:
		if task == WorkerAgent.Task.FALL:
			var target: TreeRecord = worker.agent.target_tree
			harvests[target] = harvests.get(target, 0) + 1
	)
	worker.agent.deposited.connect(func(amount: int) -> void: deposits.append(amount))
	# Three trees at three logs each can supply nine logs before any repeat harvest.
	await wait_until(func() -> bool: return town.sim.pile_wood >= 10, 210.0)
	get_tree().physics_frame.disconnect(track)
	assert_gte(town.sim.pile_wood, 10, "The worker completed a deposit after a repeat harvest")
	assert_gt(harvests.size(), 1, "The lumberjack harvested multiple trees")
	assert_true(harvests.values().any(func(count: int) -> bool: return count >= 2),
		"A tree was felled again after regrowth")
	assert_false(saw_outside[0], "The lumberjack stayed inside for the whole run")
	assert_eq(deposits.size(), town.sim.pile_wood, "Each trip deposited one log")
	assert_eq(drop_off.stack.get_child_count(), town.sim.pile_wood)
	assert_eq(town.sim.hub_planks, 0)
	assert_eq((main.get_node("Hud/WoodCounter") as Label).text, "Planks: 0")

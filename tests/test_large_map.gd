extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const SCATTER_SCENE: PackedScene = preload("res://scenes/props/scattered_props.tscn")

var main: Node3D
var scatter: ScatteredProps
var player: Player


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	scatter = main.get_node("ScatteredProps") as ScatteredProps
	player = main.get_node("Player") as Player
	player.set_physics_process(false)


func test_ground_collision_matches_the_larger_mesh_at_the_rim() -> void:
	await wait_physics_frames(2)
	var island: MeshInstance3D = main.get_node("Island") as MeshInstance3D
	var mesh: CylinderMesh = island.mesh as CylinderMesh
	var ground: StaticBody3D = main.get_node("Ground") as StaticBody3D
	assert_between(mesh.top_radius * 2.0, 310.0, 330.0)
	var top_y: float = island.global_position.y + mesh.height * 0.5
	var centre: Vector3 = LumbriaMap.WORLD_CENTRE
	for angle: float in [0.0, PI / 7.0, PI / 3.0]:
		var outward: Vector3 = Vector3.BACK.rotated(Vector3.UP, angle)
		var edge: Vector3 = centre + outward * (mesh.top_radius - 0.1)
		var hit: Dictionary = _ray(edge + Vector3.UP * 6.0, edge - Vector3.UP * 4.0)
		assert_eq(hit.get("collider"), ground, "A point near the visual rim has ground beneath it")
		if not hit.is_empty():
			assert_almost_eq((hit["position"] as Vector3).y, top_y, 0.01)
		var beyond: Vector3 = centre + outward * (mesh.bottom_radius + 0.2)
		assert_true(_ray(beyond + Vector3.UP * 6.0, beyond - Vector3.UP * 4.0).is_empty())


func test_player_can_walk_over_the_rim_and_respawn() -> void:
	var island: MeshInstance3D = main.get_node("Island") as MeshInstance3D
	var radius: float = (island.mesh as CylinderMesh).top_radius
	player.global_position = LumbriaMap.WORLD_CENTRE + Vector3(0.0, 2.35, radius - 2.5)
	player.set_physics_process(true)
	Input.action_press(&"move_back")
	await wait_until(func() -> bool: return player.global_position.z < 10.0, 5.0)
	Input.action_release(&"move_back")
	assert_lt(player.global_position.distance_to(player.spawn_position), 1.0,
		"The leader walked off the rim and returned to the spawn")


func test_same_seed_reproduces_tree_and_rock_layouts() -> void:
	var copy: ScatteredProps = SCATTER_SCENE.instantiate() as ScatteredProps
	copy.scatter_seed = scatter.scatter_seed
	copy.scatter_radius = scatter.scatter_radius
	copy.clearing_radius = scatter.clearing_radius
	copy.plaza_surface = scatter.plaza_surface
	add_child_autofree(copy)
	var different: ScatteredProps = SCATTER_SCENE.instantiate() as ScatteredProps
	different.scatter_seed = scatter.scatter_seed + 1
	different.scatter_radius = scatter.scatter_radius
	different.clearing_radius = scatter.clearing_radius
	different.plaza_surface = scatter.plaza_surface
	add_child_autofree(different)
	for trees: bool in [true, false]:
		var original: PackedVector3Array = _obstacle_centers(scatter, trees)
		assert_gt(original.size(), 0)
		assert_eq(original, _obstacle_centers(copy, trees))
		assert_true(original != _obstacle_centers(different, trees), "A different seed changes the layout")


func test_scatter_keeps_the_clearing_and_gate_lane_open() -> void:
	var town: Town = main.get_node("Town") as Town
	var walls: PerimeterWalls = town.perimeter
	for trees: bool in [true, false]:
		var closest: float = INF
		var closest_to_lane: float = INF
		for position: Vector3 in _obstacle_centers(scatter, trees):
			var flat: Vector2 = Vector2(position.x, position.z)
			closest = minf(closest, flat.length())
			if position.z >= 0.0:
				closest_to_lane = minf(closest_to_lane, absf(position.x))
		assert_gt(closest, walls.inner_radius + 4.0, "There is room to walk around the walls")
		assert_gt(closest, scatter.clearing_radius, "The clearing includes the gate and harvest routes")
		assert_gt(closest_to_lane, scatter.gate_lane_half_width, "The lane stays open past the gate")
	for center: Vector3 in _obstacle_centers(scatter, true):
		var spot: Vector2 = Vector2(center.x, center.z)
		var radius: float = ScatteredProps.CANOPY_RADIUS * center.y * 2.0 / ScatteredProps.TRUNK_HEIGHT
		if spot.length() <= scatter.clearing_radius + radius:
			fail_test("A decorative canopy reaches the clearing at %s" % spot)
		if spot.y >= 0.0 and absf(spot.x) <= scatter.gate_lane_half_width + radius:
			fail_test("A decorative canopy reaches the gate lane at %s" % spot)


func test_scattered_props_use_multimeshes_and_stop_the_player_capsule() -> void:
	await wait_physics_frames(2)
	var trunks: PackedVector3Array = _obstacle_centers(scatter, true)
	var rocks: PackedVector3Array = _obstacle_centers(scatter, false)
	assert_eq(_instance_count("Trees"), trunks.size())
	assert_eq(_instance_count("Rocks"), rocks.size())
	var harvest_tree: HarvestableTree = main.get_node("Town/HarvestableTreeYard") as HarvestableTree
	var harvest_mesh: MeshInstance3D = harvest_tree.standing.get_node("Broadleaf/Tree") as MeshInstance3D
	for patch: StaticBody3D in scatter.get_children():
		var batch: MultiMeshInstance3D = patch.get_node_or_null("Trees") as MultiMeshInstance3D
		if batch == null:
			continue
		assert_eq(batch.multimesh.mesh, harvest_mesh.mesh, "Patches share the harvestable mesh and its material")
		for owner_id: int in patch.get_shape_owners():
			var shape: CylinderShape3D = patch.shape_owner_get_shape(owner_id, 0) as CylinderShape3D
			if shape == null:
				continue
			var size: float = shape.height / ScatteredProps.TRUNK_HEIGHT
			assert_between(size, 0.85, 1.15)
			assert_almost_eq(shape.radius, ScatteredProps.TRUNK_RADIUS * size, 0.001)
			assert_almost_eq(patch.shape_owner_get_transform(owner_id).origin.y, shape.height * 0.5, 0.001)

	for centers: PackedVector3Array in [trunks, rocks]:
		var center: Vector3 = scatter.to_global(centers[centers.size() >> 1])
		var hit: Dictionary = _ray(center + Vector3.UP * 3.0, center)
		var collider: StaticBody3D = hit.get("collider") as StaticBody3D
		assert_not_null(collider, "A ray queries the obstacle at %s" % center)
		if collider == null:
			continue
		assert_eq(collider.get_parent(), scatter)
		var start: Vector3 = center + Vector3.RIGHT * 1.85
		start.y = scatter.global_position.y + 0.08
		var collision: KinematicCollision3D = KinematicCollision3D.new()
		assert_true(player.test_move(Transform3D(Basis.IDENTITY, start), Vector3.LEFT * 1.85, collision))
		assert_eq(collision.get_collider(), collider, "The scattered obstacle stops the leader")
		if centers == trunks:
			assert_false(player.test_move(Transform3D(Basis.IDENTITY, start), Vector3.BACK * 0.75),
				"The player can walk below the foliage beside the trunk")


func test_bank_plaza_stays_clear_and_the_player_can_reach_the_counter() -> void:
	var town: Town = main.get_node("Town") as Town
	var bank: BankOfLumbria = main.get_node("BankPlaza/BankOfLumbria") as BankOfLumbria
	var plaza: MeshInstance3D = main.get_node("BankPlaza/Surface") as MeshInstance3D
	assert_same(scatter.plaza_surface, plaza)
	var bounds: AABB = scatter.global_transform.affine_inverse() * plaza.global_transform * plaza.get_aabb()
	var plaza_rect: Rect2 = Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
	for patch: StaticBody3D in scatter.get_children():
		for owner_id: int in patch.get_shape_owners():
			var shape: Shape3D = patch.shape_owner_get_shape(owner_id, 0)
			var center: Vector3 = patch.shape_owner_get_transform(owner_id).origin
			var spot: Vector2 = Vector2(center.x, center.z)
			var canopy: CylinderShape3D = shape as CylinderShape3D
			var radius: float = (ScatteredProps.CANOPY_RADIUS * canopy.height / ScatteredProps.TRUNK_HEIGHT
				if canopy != null else (shape as SphereShape3D).radius)
			if plaza_rect.grow(radius).has_point(spot):
				fail_test("A scattered obstacle reaches the bank plaza at %s" % spot)

	await wait_physics_frames(2)
	var gate: Vector3 = town.perimeter.gate_point(-2.0) + Vector3.UP * 0.08
	var arrival: Vector3 = Vector3(gate.x, gate.y, bank.global_position.z - 6.0)
	var counter_approach: Vector3 = Vector3(bank.counter.global_position.x, gate.y, arrival.z)
	assert_false(player.test_move(Transform3D(Basis.IDENTITY, gate), arrival - gate))
	assert_false(player.test_move(Transform3D(Basis.IDENTITY, arrival), counter_approach - arrival))
	assert_false(player.test_move(Transform3D(Basis.IDENTITY, counter_approach), Vector3.BACK * 1.9))
	assert_true(player.test_move(Transform3D(Basis.IDENTITY, counter_approach), Vector3.BACK * 3.5),
		"The counter stops the capsule after the clear approach")


func test_broadleaf_material_imports_mipmapped_embedded_textures() -> void:
	var tree: HarvestableTree = main.get_node("Town/HarvestableTreeYard") as HarvestableTree
	var view: MeshInstance3D = tree.standing.get_node("Broadleaf/Tree") as MeshInstance3D
	var material: StandardMaterial3D = view.mesh.surface_get_material(0) as StandardMaterial3D
	assert_not_null(material)
	if material == null:
		return
	for texture: Texture2D in [material.albedo_texture, material.normal_texture, material.roughness_texture]:
		assert_not_null(texture)
		if texture != null:
			assert_eq(texture.get_size(), Vector2(1024.0, 1024.0))
			assert_true(texture.get_image().has_mipmaps())


func _obstacle_centers(props: ScatteredProps, trees: bool) -> PackedVector3Array:
	var centers: PackedVector3Array = []
	for child: Node in props.get_children():
		if child is StaticBody3D:
			var body: StaticBody3D = child as StaticBody3D
			for owner_id: int in body.get_shape_owners():
				var shape: Shape3D = body.shape_owner_get_shape(owner_id, 0)
				if (shape is CylinderShape3D) == trees:
					centers.append(body.shape_owner_get_transform(owner_id).origin)
	return centers


func _instance_count(batch_name: String) -> int:
	var count: int = 0
	for patch: Node in scatter.get_children():
		var batch: MultiMeshInstance3D = patch.get_node_or_null(batch_name) as MultiMeshInstance3D
		if batch != null:
			count += batch.multimesh.instance_count
	return count


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))

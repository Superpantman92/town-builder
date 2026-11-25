extends GutTest

const MAIN: PackedScene = preload("res://scenes/main.tscn")
const LUMBER_PLOT: Vector3 = Vector3(-0.8, 2.2, -14.8)

var main: Node3D
var town: Town
var yard: YardDressing


func test_gate_path_and_scatter_are_seeded() -> void:
	_load_yard()
	var gate: Vector2 = _xz(town.perimeter.gate_point(0.0))
	var console: Vector2 = _xz(town.hall.delivery_position())
	var trail: PackedVector2Array = yard.paths.trails[0].points
	var props: PackedVector3Array = yard.prop_positions()
	assert_eq(trail[0], gate)
	assert_eq(trail[-1], console)
	var largest_bend: float = 0.0
	for point: Vector2 in trail:
		var straight: Vector2 = Geometry2D.get_closest_point_to_segment(point, gate, console)
		largest_bend = maxf(largest_bend, point.distance_to(straight))
	assert_gt(largest_bend, 0.3)

	main.free()
	_load_yard()
	assert_eq(yard.paths.trails[0].points, trail)
	assert_eq(yard.prop_positions(), props)

	main.free()
	_load_yard(5239)
	assert_ne(yard.paths.trails[0].points, trail)
	assert_ne(yard.prop_positions(), props)


func test_site_clears_props_and_its_path_appears_on_completion() -> void:
	_load_yard()
	var recipe: BuildingRecipe = town.catalog.find(BuildingRecipe.LUMBER_YARD)
	var footprint: Rect2 = Town.footprint_rect(recipe, LUMBER_PLOT, 0.0)
	var before: PackedVector3Array = yard.prop_positions()
	var base_indices: int = yard.paths.mesh.surface_get_array_index_len(0)
	assert_gt(_points_in(footprint, before), 0, "The plot has props to clear")
	assert_eq(yard.paths.trails.size(), 1)

	assert_eq(town.try_place_building(recipe, LUMBER_PLOT, 0.0), Town.PlaceStatus.PLACED)
	assert_eq(_points_in(footprint, yard.prop_positions()), 0, "The active site clears its footprint")
	assert_eq(yard.paths.trails.size(), 1, "The site has no path yet")
	assert_eq(yard.paths.mesh.surface_get_array_index_len(0), base_indices)
	var site: ConstructionSite = town.sites[0]
	for delivered: int in recipe.log_cost:
		site.record.deliver_log()
	site.record.add_work(recipe.total_work_seconds())

	var lumberhouse: Lumberhouse = town.lumberhouse()
	assert_not_null(lumberhouse)
	assert_eq(town.sites.size(), 0)
	assert_eq(yard.paths.trails.size(), 2)
	assert_gt(yard.paths.mesh.surface_get_array_index_len(0), base_indices)
	assert_eq(yard.paths.trails[1].points[0], _xz(town.hall.delivery_position()))
	assert_eq(yard.paths.trails[1].points[-1], _xz(lumberhouse.delivery_position()))
	assert_eq(_points_in(footprint, yard.prop_positions()), 0)


func test_full_yard_reserves_footprints_paths_and_progression_props() -> void:
	_load_yard()
	town.progress.unlock_all()
	for plot: Array in [
		[BuildingRecipe.LUMBER_YARD, LUMBER_PLOT, 0.0],
		[BuildingRecipe.MASONHOUSE, Vector3(9.0, 2.2, 7.0), 0.0],
		[BuildingRecipe.REFINERY, Vector3(-10.0, 2.2, 6.5), 0.0],
		[BuildingRecipe.ARTISAN, Vector3(-9.0, 2.2, -6.0), 0.0],
		[BuildingRecipe.BLACKSMITH, Vector3(-6.0, 2.2, 11.2), PI * 0.5],
		[BuildingRecipe.BARRACKS, Vector3(9.0, 2.2, -5.55), PI],
	]:
		var recipe: BuildingRecipe = town.catalog.find(plot[0])
		assert_eq(town.placement_problem(recipe, plot[1], plot[2]), "", String(recipe.id))
		assert_not_null(town.spawn_finished_building(plot[0], plot[1], plot[2]))

	var props: PackedVector3Array = yard.prop_positions()
	assert_eq(yard.paths.trails.size(), town.buildings.size() + 1)
	for building: Node3D in town.buildings:
		assert_eq(_points_in(town.building_rect(building), props), 0, String(building.name))
	assert_eq(_points_in(town._gate_lane_rect(), props), 0, "Gate lane")
	assert_eq(_points_in(town.hall.keep_out_rect(), props), 0, "Forecourt, console and boards")
	assert_eq(_points_in(town.hall.building_rect(), props), 0, "Hall building")
	var rally: Vector2 = _xz(town.rally_point.global_position)
	assert_eq(_points_in(Rect2(rally - Town.RALLY_HALF_SIZE, Town.RALLY_HALF_SIZE * 2.0), props), 0, "Army rally")
	for node: Node in get_tree().get_nodes_in_group(Interactable.GROUP):
		if node is MineableRock or node is HarvestableTree:
			var centre: Vector2 = _xz((node as Node3D).global_position)
			assert_eq(_points_in(Rect2(centre - Vector2.ONE, Vector2.ONE * 2.0), props), 0, String(node.name))

	var blocked: PackedVector3Array = PackedVector3Array()
	for point: Vector3 in props:
		if not town.perimeter.is_inside_perimeter(point):
			blocked.append(point)
			continue
		for trail: YardPaths.Trail in yard.paths.trails:
			if YardPaths.near_line(trail.points, _xz(point), 0.5):
				blocked.append(point)
				break
	assert_true(blocked.is_empty(), "Prop centres outside the yard or within 0.5 m of a path: %s" % [blocked])


func test_dressing_uses_one_surface_per_batch_and_adds_no_collision_or_script_ticks() -> void:
	_load_yard()
	var island: MeshInstance3D = main.get_node("Island") as MeshInstance3D
	assert_true(island.material_override is ShaderMaterial)
	assert_false(yard.is_processing())
	assert_false(yard.is_physics_processing())
	assert_false(yard.paths.is_processing())
	assert_false(yard.paths.is_physics_processing())
	assert_true(yard.find_children("*", "CollisionObject3D", true, false).is_empty())
	assert_true(yard.find_children("*", "CollisionShape3D", true, false).is_empty())

	var instances: int = 0
	var draws: int = 0
	var batches: Array[Node] = yard.find_children("*", "MultiMeshInstance3D", true, false)
	var ribbons: Array[Node] = yard.find_children("*", "MeshInstance3D", true, false)
	assert_eq(batches.size(), 4)
	assert_eq(ribbons.size(), 1)
	for view: MultiMeshInstance3D in batches:
		assert_eq(view.multimesh.mesh.get_surface_count(), 1, String(view.name))
		assert_eq(view.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		assert_gt(view.multimesh.instance_count, 0, String(view.name))
		instances += view.multimesh.instance_count
		draws += view.multimesh.mesh.get_surface_count()
	for view: MeshInstance3D in ribbons:
		assert_eq(view.mesh.get_surface_count(), 1)
		assert_eq(view.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		draws += view.mesh.get_surface_count()
	assert_lt(instances, 3000)
	assert_eq(instances, yard.prop_positions().size())
	assert_lte(draws, 6)


func _load_yard(seed_value: int = 4127) -> void:
	main = MAIN.instantiate() as Node3D
	town = main.get_node("Town") as Town
	yard = main.get_node("YardDressing") as YardDressing
	yard.scatter_seed = seed_value
	add_child_autofree(main)
	main.set_physics_process(false)
	town.set_physics_process(false)


static func _points_in(rect: Rect2, points: PackedVector3Array) -> int:
	var count: int = 0
	for point: Vector3 in points:
		if rect.has_point(_xz(point)):
			count += 1
	return count


static func _xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)

extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")


func test_town_sites_form_an_even_ring_with_gates_facing_the_bank() -> void:
	assert_eq(LumbriaMap.WORLD_CENTRE, Vector3(0.0, 0.0, 85.0))
	var sites: Array[Dictionary] = LumbriaMap.TOWN_SITES
	assert_eq(sites.size(), 7)
	assert_eq(sites[0]["position"], Vector3(0.0, 2.2, 0.0))
	assert_eq(sites[0]["facing"], 0.0)
	var names: Array[String] = []
	for index: int in sites.size():
		var site: Dictionary = sites[index]
		var position: Vector3 = site["position"]
		var next_position: Vector3 = sites[(index + 1) % sites.size()]["position"]
		var radius: Vector3 = position - LumbriaMap.BANK_POSITION
		var next_radius: Vector3 = next_position - LumbriaMap.BANK_POSITION
		var facing: float = site["facing"]
		assert_almost_eq(radius.length(), 85.0, 0.001)
		assert_almost_eq(radius.signed_angle_to(next_radius, Vector3.DOWN), TAU / 7.0, 0.001)
		assert_true(Vector3.BACK.rotated(Vector3.UP, facing).is_equal_approx(-radius.normalized()))
		if index > 0:
			names.append(site["name"])
	assert_eq(names, ["Brackenmoor", "Highcairn", "Wyndlemere", "Fernhollow", "Stonebridge", "Corrowick"])


func test_main_places_the_bank_and_six_static_sites_on_the_map() -> void:
	var main: Node3D = _load_main()
	var island: MeshInstance3D = main.get_node("Island") as MeshInstance3D
	assert_eq(Vector3(island.position.x, 0.0, island.position.z), LumbriaMap.WORLD_CENTRE)
	var plaza: Node3D = main.get_node("BankPlaza") as Node3D
	assert_eq(plaza.global_position, LumbriaMap.BANK_POSITION)
	assert_eq(BankOfLumbria.MAP_CENTRE, plaza.global_position)
	var town: Town = main.get_node("Town") as Town
	assert_eq(town.perimeter.global_position, LumbriaMap.TOWN_SITES[0]["position"])
	assert_eq(town.hall.global_position, LumbriaMap.TOWN_SITES[0]["position"])

	var sites: Node3D = main.get_node("RivalTowns") as Node3D
	assert_eq(sites.get_child_count(), 6)
	for site: RivalTownSite in sites.get_children():
		var layout: Dictionary = LumbriaMap.TOWN_SITES[site.site_index]
		assert_eq(site.global_position, layout["position"])
		assert_eq(site.banner.text, layout["name"])
		assert_eq(site.hall_board.text, "%s\nPopulation 4 · Steady" % layout["name"])
		assert_eq(site.villagers.multimesh.visible_instance_count, 2)
		assert_true(site.get_node("Hall") is StaticBody3D)
		var gate: Vector3 = site.walls.gate_point(0.0)
		assert_true(site.global_basis.z.is_equal_approx(gate.direction_to(plaza.global_position)))
		var start: Vector3 = site.road.to_global(Vector3.FORWARD * 0.5)
		assert_almost_eq(start.distance_to(gate), 0.15, 0.001)
		assert_true(site.road.to_global(Vector3.BACK * 0.5).is_equal_approx(plaza.global_position))


func test_rival_hall_board_and_villagers_follow_daily_population() -> void:
	var main: Node3D = _load_main()
	var clock: DayClock = main.get_node("DayClock") as DayClock
	var economy: RivalEconomy = main.get("rival_economy")
	var site: RivalTownSite = main.get_node("RivalTowns/Brackenmoor") as RivalTownSite
	var town: RivalTown = economy.towns[site.site_index - 1]
	town.gold = 10000

	clock.advance(clock.day_length)
	assert_eq(site.hall_board.text, "Brackenmoor\nPopulation 5 · Thriving")
	assert_eq(site.villagers.multimesh.visible_instance_count, 2)
	clock.advance(clock.day_length)
	assert_string_contains(site.hall_board.text, "Population 6")
	assert_eq(site.villagers.multimesh.visible_instance_count, 3)
	clock.advance(clock.day_length * 15.0)
	assert_string_contains(site.hall_board.text, "Population 16")
	assert_eq(site.villagers.multimesh.visible_instance_count, 8)
	assert_eq(site.villagers.multimesh.mesh.get_surface_count(), 1)
	for point: Vector3 in RivalVillagers.YARD_POINTS:
		assert_true(site.walls.is_inside_perimeter(site.villagers.to_global(point)))


func test_the_player_capsule_can_walk_from_the_gate_via_the_plaza_to_each_rival() -> void:
	var main: Node3D = _load_main()
	var town: Town = main.get_node("Town") as Town
	var player: Player = main.get_node("Player") as Player
	var lift: Vector3 = Vector3.UP * 0.08
	var centre: Vector3 = LumbriaMap.BANK_POSITION + lift
	var plaza_radius: float = 6.5
	var arrival: Vector3 = centre + Vector3.FORWARD * plaza_radius
	await wait_physics_frames(2)

	assert_false(_blocked(player, town.perimeter.gate_point(-2.0) + lift, arrival),
		"The player's gate leads to the bank plaza")
	for site: RivalTownSite in main.get_node("RivalTowns").get_children():
		var previous: Vector3 = arrival
		var turn: float = Vector3.FORWARD.signed_angle_to(-site.global_basis.z, Vector3.UP)
		# Walk around the bank building on the plaza before taking the next road.
		for step: int in range(1, 16):
			var point: Vector3 = centre + Vector3.FORWARD.rotated(Vector3.UP, turn * step / 15.0) * plaza_radius
			assert_false(_blocked(player, previous, point), "Clear plaza approach to %s" % site.name)
			previous = point
		assert_false(_blocked(player, previous, site.walls.gate_point(-2.0) + lift),
			"The road reaches through %s's gate" % site.name)


func test_scatter_leaves_all_clearings_and_road_corridors_open_at_the_original_budget() -> void:
	var main: Node3D = _load_main()
	var scatter: ScatteredProps = main.get_node("ScatteredProps") as ScatteredProps
	var centre: Vector2 = Vector2(LumbriaMap.WORLD_CENTRE.x, LumbriaMap.WORLD_CENTRE.z)
	var tree_count: int = 0
	var rock_count: int = 0
	for patch: StaticBody3D in scatter.get_children():
		for owner: int in patch.get_shape_owners():
			var shape: Shape3D = patch.shape_owner_get_shape(owner, 0)
			var position: Vector3 = patch.to_global(patch.shape_owner_get_transform(owner).origin)
			var spot: Vector2 = Vector2(position.x, position.z)
			var radius: float
			if shape is CylinderShape3D:
				tree_count += 1
				radius = ScatteredProps.CANOPY_RADIUS * (shape as CylinderShape3D).height / ScatteredProps.TRUNK_HEIGHT
			else:
				rock_count += 1
				radius = (shape as SphereShape3D).radius
			for site: Dictionary in LumbriaMap.TOWN_SITES:
				var site_position: Vector3 = site["position"]
				var site_centre: Vector2 = Vector2(site_position.x, site_position.z)
				var road_point: Vector2 = Geometry2D.get_closest_point_to_segment(spot, site_centre, centre)
				if spot.distance_to(site_centre) <= LumbriaMap.SITE_CLEARING_RADIUS + radius:
					fail_test("Scatter at %s overlaps the %s clearing" % [spot, site["name"]])
				if spot.distance_to(road_point) <= scatter.gate_lane_half_width + radius:
					fail_test("Scatter at %s overlaps the %s road" % [spot, site["name"]])
	assert_between(tree_count, 315, 385, "Within 10 percent of the original 350 trees")
	assert_between(rock_count, 145, 177, "Within 10 percent of the original 161 rocks")


func test_raid_spawn_markers_are_on_the_rim_outside_the_town_clearings() -> void:
	var main: Node3D = _load_main()
	var raids: RaidController = main.get_node("Raids") as RaidController
	var ground: StaticBody3D = main.get_node("Ground") as StaticBody3D
	var island: MeshInstance3D = main.get_node("Island") as MeshInstance3D
	var radius: float = (island.mesh as CylinderMesh).top_radius
	await wait_physics_frames(2)

	for spawn: Vector3 in raids.spawn_points:
		var point: Vector3 = raids.to_global(spawn)
		assert_between(point.distance_to(LumbriaMap.BANK_POSITION), radius - 4.0, radius)
		for site: Dictionary in LumbriaMap.TOWN_SITES:
			assert_gt(point.distance_to(site["position"]), LumbriaMap.SITE_CLEARING_RADIUS)
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			point + Vector3.UP, point - Vector3.UP
		)
		var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(ray)
		assert_eq(hit.get("collider"), ground)


func _load_main() -> Node3D:
	var main: Node3D = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	main.set_physics_process(false)
	main.get_node("Player").set_physics_process(false)
	return main


func _blocked(player: Player, start: Vector3, end: Vector3) -> bool:
	return player.test_move(Transform3D(Basis.IDENTITY, start), end - start)

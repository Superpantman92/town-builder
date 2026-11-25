extends GutTest
## #62: the yard starts with only the town centre; buildings are planned on the
## hall's build board, placed as a ghost, and raised at a construction site.

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const LUMBERHOUSE_SCENE: PackedScene = preload("res://scenes/props/lumberhouse.tscn")
const YARD_SPOT: Vector3 = Vector3(-0.8, 2.2, -14.8)

var main: Node3D
var town: Town
var player: Player
var board: BuildBoard
var recipe: BuildingRecipe


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	player = main.get_node("Player") as Player
	board = town.get_node("BuildBoard") as BuildBoard
	recipe = town.catalog.find(BuildingRecipe.LUMBER_YARD)
	player.set_physics_process(false)
	town.set_physics_process(false)
	for child: Node in town.get_children():
		if child is PeasantWorker:
			child.set_physics_process(false)


func _place_yard() -> ConstructionSite:
	assert_eq(town.try_place_building(recipe, YARD_SPOT, 0.0), Town.PlaceStatus.PLACED)
	return town.sites[0]


func _deliver_logs(site: ConstructionSite, count: int) -> void:
	for index: int in count:
		player.pick_up_log()
		site.interact(player)


func _starting_worker() -> WorkerAgent:
	return town.sim.workers[0]


func test_new_game_starts_with_the_town_centre_and_no_lumberhouse() -> void:
	assert_null(town.get_node_or_null("Lumberhouse"), "No pre-placed lumberhouse")
	for child: Node in town.get_children():
		assert_false(child is Lumberhouse, "No production building at start")
	assert_null(town.lumberhouse())
	assert_not_null(town.hall, "The town centre is still there")
	assert_eq(town.sim.workers.size(), 1, "The starting worker is registered")
	assert_not_null(town.sim.worker_job(_starting_worker()))
	assert_false(town.sim.has_drop_off, "Workers have nowhere to drop logs yet")
	assert_true(town.sites.is_empty())
	assert_eq(town.sim.hub_planks, 0)
	assert_eq(town.sim.hub_slabs, 0)


func test_build_board_lists_the_lumber_yard_and_a_cancel_control() -> void:
	var control: BuildBoardControl = board.control_for(BuildingRecipe.LUMBER_YARD)
	assert_not_null(control)
	assert_not_null(board.cancel_control())
	assert_true(control.can_interact(player))
	assert_eq(control.prompt_text(player), "[Click / E] Plan Lumber yard (10 logs)")
	assert_eq(town.build_status(recipe), Town.BuildStatus.AVAILABLE, "No plank cost to select it")
	assert_lt(board.global_position.distance_to(town.hall.global_position), 6.0, "The board is at the hall")


func test_catalog_hook_adds_a_board_control_without_rewriting_the_board() -> void:
	var original_count: int = board.controls().size()
	town.catalog.register(BuildingRecipe.material_recipe(&"test_building", "Test building", 1, 1))
	var control: BuildBoardControl = board.control_for(&"test_building")
	assert_not_null(control, "A later building registers on the same board")
	assert_eq(control.prompt_text(player), "Test building: not available")
	assert_eq(board.controls().size(), original_count + 1)


func test_selecting_and_cancelling_placement_spends_nothing() -> void:
	town.sim.deposit_planks_at_hub(12)
	var control: BuildBoardControl = board.control_for(BuildingRecipe.LUMBER_YARD)
	control.interact(player)
	assert_true(town.placer.is_active(), "Selecting a recipe enters placement mode")
	player.interactor.current_target = null
	assert_string_contains(player.current_prompt_text(), "Cancel")
	board.cancel_control().interact(player)
	assert_false(town.placer.is_active())
	control.interact(player)
	town.placer.cancel()
	assert_false(town.placer.is_active())
	assert_true(town.sites.is_empty(), "Cancel places no site")
	assert_eq(town.sim.hub_planks, 12, "Cancel spends nothing")
	assert_true(InputMap.has_action("cancel_build"))


func test_player_confirms_a_valid_ghost_with_e_and_rejects_an_invalid_one() -> void:
	town.begin_placement(recipe)
	town.placer.set_pose(Vector3(0.0, 2.2, 30.0), 0.0)
	assert_false(town.placer.is_valid())
	player.interactor.current_target = null
	assert_string_contains(player.current_prompt_text(), "Can't place")
	player.try_interact()
	assert_true(town.placer.is_active(), "A rejected confirm stays in placement mode")
	assert_true(town.sites.is_empty(), "Invalid placement opens no site")

	town.placer.set_pose(YARD_SPOT, 0.0)
	assert_true(town.placer.is_valid(), town.placer.problem)
	player.try_interact()
	assert_false(town.placer.is_active())
	assert_eq(town.sites.size(), 1)
	assert_almost_eq(town.sites[0].global_position.distance_to(YARD_SPOT), 0.0, 0.01)


func test_placement_rejects_outside_walls_hall_gate_lane_trees_rocks_and_overlaps() -> void:
	assert_eq(town.placement_problem(recipe, YARD_SPOT, 0.0), "")
	assert_eq(town.placement_problem(recipe, Vector3(0.0, 2.2, -30.0), 0.0), "Must be inside the walls")
	assert_eq(town.placement_problem(recipe, Vector3(15.5, 2.2, 0.0), 0.0), "Must be inside the walls",
		"A footprint touching the palisade leaves no path round it")
	assert_eq(town.placement_problem(recipe, Vector3(0.0, 2.2, 0.5), 0.0), "Too close to the town hall")
	assert_eq(town.placement_problem(recipe, Vector3(0.0, 2.2, 10.0), 0.0), "Keep the gate lane clear")
	assert_eq(town.placement_problem(recipe, Vector3(5.0, 2.2, -11.0), 0.0), "A tree is in the way")
	assert_eq(town.placement_problem(recipe, Vector3(-10.0, 2.2, -8.5), 0.0), "A rock is in the way")
	assert_eq(town.try_place_building(recipe, Vector3(0.0, 2.2, 10.0), 0.0), Town.PlaceStatus.BLOCKED)
	_place_yard()
	assert_eq(town.placement_problem(recipe, YARD_SPOT + Vector3(1.0, 0.0, 0.0), 0.0),
		"Overlaps a building site")
	assert_eq(town.build_status(recipe), Town.BuildStatus.ALREADY_BUILT, "Only one lumber yard")
	assert_eq(town.try_place_building(recipe, Vector3(-8.0, 2.2, 8.0), 0.0), Town.PlaceStatus.NOT_ALLOWED)
	assert_eq(town.sites.size(), 1, "One site at a time")


func test_first_lumber_yard_takes_hand_delivered_logs_not_hub_wood() -> void:
	town.sim.deposit_planks_at_hub(30)
	var site: ConstructionSite = _place_yard()
	assert_eq(town.sim.hub_planks, 30, "Placing the bootstrap yard spends no hub wood")
	assert_true(site.record.needs_logs())
	assert_false(site.can_interact(player), "Empty hands have nothing to give")

	player.pick_up_stone()
	assert_true(site.can_interact(player), "A stone stays on the site so it is refused, not dropped")
	assert_eq(site.prompt_text(player), "Lumber yard site wants logs (0/10)")
	site.interact(player)
	assert_eq(player.carried_stone, 1, "Stone is rejected")
	assert_eq(site.record.logs_delivered, 0)
	player.drop_stone()

	player.pick_up_log()
	assert_eq(site.prompt_text(player), "[Click / E] Deliver log to Lumber yard (0/10)")
	site.interact(player)
	assert_false(player.is_carrying())
	assert_eq(site.record.logs_delivered, 1)
	_deliver_logs(site, 8)
	assert_eq(site.record.logs_delivered, 9)
	assert_true(site.record.needs_logs(), "Nine logs is short of the cost")
	assert_eq(site.record.add_work(100.0), 0.0, "No hammering before the logs are in")
	assert_eq(town.sim.hub_planks, 30, "Site logs never become hub wood")
	_deliver_logs(site, 1)
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.FOUNDATION)
	player.pick_up_log()
	assert_false(site.can_interact(player), "A paid site takes no extra logs")
	site.interact(player)
	assert_eq(player.carried_wood, 1)


func test_construction_does_not_finish_with_nobody_at_the_site() -> void:
	var site: ConstructionSite = _place_yard()
	_deliver_logs(site, 10)
	var worker: WorkerAgent = _starting_worker()
	worker.position = Vector3(-12.0, 2.2, 10.0)
	for step: int in 600:
		town.sim.advance(0.1)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_SITE, "The idle worker heads for the site")
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.FOUNDATION)
	assert_eq(site.record.stage_work, 0.0, "Time alone builds nothing")
	assert_null(town.lumberhouse())


func test_worker_at_the_site_raises_the_lumber_yard_through_every_stage() -> void:
	var site: ConstructionSite = _place_yard()
	_deliver_logs(site, 10)
	var worker: WorkerAgent = _starting_worker()
	town.sim.advance(0.1)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_SITE)
	var route: Array[Vector3] = worker.remaining_route()
	assert_almost_eq(route[-1].distance_to(site.record.work_position), 0.0, 0.01)
	for waypoint: Vector3 in route:
		worker.position = waypoint
		town.sim.advance(0.05)
	assert_eq(worker.task, WorkerAgent.Task.BUILD)

	var seen: Array[ConstructionSiteRecord.Stage] = []
	var frame: Node3D = site.get_node("Frame") as Node3D
	var foundation: Node3D = site.get_node("Foundation") as Node3D
	var saw_frame: bool = false
	var saw_rising_model: bool = false
	var blows: int = 0
	for step: int in 400:
		town.sim.advance(0.25)
		if site.record.is_complete():
			break
		if not seen.has(site.record.stage):
			seen.append(site.record.stage)
		if site.record.stage == ConstructionSiteRecord.Stage.FRAME:
			saw_frame = frame.visible and foundation.visible
		if site.record.stage == ConstructionSiteRecord.Stage.RISING and site.model != null:
			saw_rising_model = site.model.visible and site.model.position.y < 0.0
		blows = site.hammer_blows
	assert_true(seen.has(ConstructionSiteRecord.Stage.FRAME))
	assert_true(seen.has(ConstructionSiteRecord.Stage.RISING))
	assert_true(saw_frame, "The scaffold stands on the foundation")
	assert_true(saw_rising_model, "The finished model rises out of the ground")
	assert_gt(blows, 5, "Work plays hammer blows")

	var lumberhouse: Lumberhouse = town.get_node_or_null("Lumberhouse") as Lumberhouse
	assert_not_null(lumberhouse, "The finished yard is the existing Lumberhouse")
	assert_eq(town.lumberhouse(), lumberhouse)
	assert_true(town.sites.is_empty())
	assert_true(town.sim.construction_sites.is_empty())
	assert_true(town.sim.has_drop_off)
	assert_almost_eq(town.sim.pile_position.distance_to(lumberhouse.delivery_position()), 0.0, 0.001)
	assert_eq(lumberhouse.collision_layer, CarryItem.WORLD_LAYER, "The finished yard is solid again")
	assert_eq(town.sim.pile_capacity, lumberhouse.capacity)
	town.sim.add_pile_wood(1)
	player.global_position = lumberhouse.delivery_position()
	assert_true(lumberhouse.can_interact(player), "Take/put works on the built yard")
	assert_eq(town.build_status(recipe), Town.BuildStatus.ALREADY_BUILT)
	await wait_process_frames(1)
	assert_false(is_instance_valid(site), "The site is cleared away")


func test_player_hammer_advances_stages_with_dust_and_sound() -> void:
	var site: ConstructionSite = _place_yard()
	_deliver_logs(site, 10)
	assert_true(site.can_interact(player))
	assert_string_contains(site.prompt_text(player), "[Click / E] Hammer Lumber yard (Foundation")
	site.interact(player)
	assert_almost_eq(site.record.stage_work, site.player_hammer_work, 0.001)
	assert_eq(site.hammer_blows, 1)
	assert_true((site.get_node("Dust") as CPUParticles3D).emitting)
	site.interact_held(player, 0.1)
	assert_eq(site.hammer_blows, 1, "Held E waits for the hammer cooldown")
	site.advance(site.hammer_cooldown)
	site.interact_held(player, 0.1)
	assert_eq(site.hammer_blows, 2)
	var strikes: int = ceili(recipe.total_work_seconds() / site.player_hammer_work) + 1
	for index: int in strikes:
		if not is_instance_valid(site) or site.record.is_complete():
			break
		site.interact(player)
	assert_not_null(town.lumberhouse(), "The player alone can finish the yard")


func test_workers_leave_logs_at_the_tree_until_a_lumber_yard_exists() -> void:
	var sim: HubEconomy = HubEconomy.new()
	sim.has_drop_off = false
	sim.set_yard(func(_point: Vector3) -> bool: return true, Vector3.ZERO, Vector3.ZERO)
	var tree: TreeRecord = sim.add_tree(Vector3(4.0, 0.0, 0.0), 3, 600.0)
	var worker: WorkerAgent = WorkerAgent.new(0, Vector3.ZERO)
	assert_true(sim.register_starting_worker(worker))
	sim.advance(0.1)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_TREE, "Workers may still chop")
	worker.position = tree.work_position(worker.position)
	for step: int in 400:
		sim.advance(0.05)
		tree.advance(0.05)
	assert_eq(worker.carried_wood, 0, "Nothing to carry logs to")
	assert_eq(tree.ground_logs, 3, "Logs stay on the ground for the player")
	assert_eq(sim.pile_wood, 0)
	assert_eq(sim.hub_planks, 0)


func test_sites_and_finished_buildings_are_routed_around() -> void:
	var site: ConstructionSite = _place_yard()
	var from: Vector3 = YARD_SPOT + Vector3(0.0, 0.0, -2.0)
	var to: Vector3 = YARD_SPOT + Vector3(0.0, 0.0, 2.5)
	var route: Array[Vector3] = town.sim.plan_route(from, to)
	assert_gt(route.size(), 1, "Routes detour round a site")
	assert_eq(site.get_node("Frame").get_child_count() > 0, true)
	for point: Vector3 in route:
		assert_false(Town.footprint_rect(recipe, YARD_SPOT, 0.0).has_point(Vector2(point.x, point.z)),
			"No waypoint inside the site")


func test_later_recipes_spend_planks_and_slabs_never_raw_wood_or_stone() -> void:
	town.progress.unlock_all()
	var refinery: BuildingRecipe = BuildingRecipe.refinery(LUMBERHOUSE_SCENE)
	refinery.node_name = "TestRefinery"
	town.catalog.register(refinery)
	town.sim.add_pile_wood(40)
	town.sim.add_mason_input(20)
	var spot: Vector3 = Vector3(-10.0, 2.2, 6.5)
	assert_eq(town.placement_problem(refinery, spot, 0.0), "")
	assert_eq(town.build_status(refinery), Town.BuildStatus.CANNOT_AFFORD)
	assert_eq(town.begin_placement(refinery), Town.BuildStatus.CANNOT_AFFORD)
	assert_false(town.placer.is_active())
	assert_eq(town.try_place_building(refinery, spot, 0.0), Town.PlaceStatus.NOT_ALLOWED)
	town.sim.add_planks(12)
	town.sim.add_slabs(7)
	assert_eq(town.try_place_building(refinery, spot, 0.0), Town.PlaceStatus.NOT_ALLOWED,
		"Short on slabs")
	assert_eq(town.sim.hub_planks, 12, "A refused recipe spends nothing")
	assert_eq(town.sim.hub_slabs, 7)
	assert_true(town.sites.is_empty())
	town.sim.add_slabs(1)
	assert_eq(town.try_place_building(refinery, spot, 0.0), Town.PlaceStatus.PLACED)
	assert_eq(town.sim.hub_planks, 0)
	assert_eq(town.sim.hub_slabs, 0)
	assert_eq(town.sim.pile_wood, 40, "Never raw logs")
	assert_eq(town.sim.mason_input, 20, "Never raw stone")
	var site: ConstructionSite = town.sites[0]
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.FOUNDATION, "Paid up front; ready to build")
	assert_null(site.get_node_or_null("Hopper"), "No log hopper on a material site")


func test_suggested_later_recipe_costs() -> void:
	var masonhouse: BuildingRecipe = BuildingRecipe.masonhouse()
	assert_eq(masonhouse.plank_cost, 15)
	assert_eq(masonhouse.slab_cost, 0, "Slabs come from the masonhouse")
	assert_eq(masonhouse.log_cost, 0)
	assert_false(masonhouse.is_available())
	assert_eq(BuildingRecipe.refinery().cost_text(), "12 planks + 8 slabs")
	assert_eq(BuildingRecipe.artisan().slab_cost, 6)
	assert_eq(BuildingRecipe.blacksmith().plank_cost, 12)
	assert_eq(BuildingRecipe.barracks().slab_cost, 15)
	var sim: HubEconomy = HubEconomy.new()
	sim.add_planks(14)
	assert_false(sim.try_pay_for_building(masonhouse))
	assert_eq(sim.hub_planks, 14)

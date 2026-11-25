extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const LUMBER_YARD_POSITION: Vector3 = Vector3(-0.8, 2.2, -14.8)

var main: Node3D
var town: Town
var player: Player
var chute: DepositChute
var button: SpawnWorkerButton
var lever: AutopilotLever
var board: StockBoard
var pot: TaxPot


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	town.progress.unlock_all()
	# #62: the yard starts without a lumberhouse; build the first one where
	# the old pre-placed one stood so these existing cases keep their layout.
	town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, LUMBER_YARD_POSITION)
	player = main.get_node("Player") as Player
	chute = town.hall.get_node("Console/Chute") as DepositChute
	button = town.hall.get_node("Console/SpawnButton") as SpawnWorkerButton
	lever = town.hall.get_node("Console/AutopilotLever") as AutopilotLever
	board = town.hall.get_node("Console/StockBoard") as StockBoard
	pot = town.hall.get_node("Console/TaxPot") as TaxPot
	player.set_physics_process(false)
	town.set_physics_process(false)


func after_each() -> void:
	Engine.time_scale = 1.0


func test_chute_refuses_raw_logs_and_moves_a_rack_plank_to_spendable_planks() -> void:
	assert_false(chute.can_interact(player))
	chute.interact(player)
	assert_eq(town.sim.hub_planks, 0)

	town.sim.add_pile_wood(1)
	var pile: Lumberhouse = town.get_node("Lumberhouse") as Lumberhouse
	player.global_position = pile.delivery_position()
	player.interactor.update_target(player, null)
	assert_eq(player.interactor.current_target, pile)
	assert_eq(player.current_prompt_text(), "[Click / E] Take log")
	player.try_interact()
	assert_eq(town.sim.pile_wood, 0)
	player.global_position = chute.global_position + Vector3(0.0, -1.23, 0.8)
	player.interactor.update_target(player, null)
	assert_eq(player.interactor.current_target, chute, "The chute stays targeted to explain the refusal")
	assert_eq(player.current_prompt_text(), DepositChute.LOG_PROMPT)
	player.try_interact()
	assert_eq(player.carried_wood, 1, "#63: a raw log is not deposited")
	assert_eq(town.sim.hub_planks, 0)
	player.drop_log()

	town.sim.add_yard_planks(1)
	player.global_position = pile.plank_rack.pickup_position()
	player.interactor.update_target(player, null)
	assert_eq(player.interactor.current_target, pile.plank_rack)
	assert_eq(player.current_prompt_text(), "[Click / E] Take plank")
	player.try_interact()
	assert_eq(player.carried_planks, 1)
	assert_eq(town.sim.yard_planks, 0)
	assert_eq(town.sim.hub_planks, 0, "A carried plank is not spendable yet")
	player.global_position = chute.global_position + Vector3(0.0, -1.23, 0.8)
	player.interactor.update_target(player, null)
	assert_eq(player.current_prompt_text(), "[Click / E] Deposit plank")
	player.try_interact()

	assert_false(player.is_carrying())
	assert_eq(town.sim.hub_planks, 1)
	assert_true(town.sim.planks_unlocked)
	assert_eq((main.get_node("Hud/WoodCounter") as Label).text, "Planks: 1")
	assert_eq((board.get_node("Totals") as Label3D).text, "Workers 1/4")
	assert_eq((board.get_node("WoodRacks") as Label3D).text, "Logs 0/40 · Rack 0/40")
	assert_eq((board.get_node("Planks") as Label3D).text, "Planks 1")
	assert_true((chute.get_node("DepositDust") as CPUParticles3D).emitting)
	assert_true((chute.get_node("Thunk") as AudioStreamPlayer3D).playing)


func test_console_controls_are_available_to_the_camera_centre_ray() -> void:
	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	await wait_physics_frames(2)
	for control: Node3D in [chute, button, lever, pot, board]:
		assert_true(control.is_in_group(Interactable.GROUP))
		assert_true(Interactable.supports(control))
		var target: Vector3 = Interactable.position_of(control)
		player.global_position = Vector3(target.x, 2.2, 2.4)
		# Leave the stand point closer to the button while targeting the board.
		if control == board:
			assert_lt(player.global_position.distance_to(Interactable.position_of(button)),
				player.global_position.distance_to(target))
		camera.look_at_from_position(target + Vector3(0.0, 0.65, 3.0), target)
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			camera.global_position, target - camera.global_transform.basis.z * 0.25
		)
		ray.exclude = [player.get_rid()]
		var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(ray)
		assert_same(hit.get("collider"), control, "%s is directly targetable" % control.name)
		if control == chute:
			player.pick_up_log()
		player.interactor.update_target(player, camera)
		assert_eq(player.interactor.current_target, control)
		if control == chute:
			player.drop_log()
	assert_false(main.has_node("Hud/Crosshair"))
	assert_eq(player.current_prompt_text(), "[Click / E] Read stock board")
	player.try_interact()
	assert_eq((board.get_node("Totals") as Label3D).modulate, Color.WHITE)
	assert_eq((board.get_node("Iron") as Label3D).text, "Iron 0")
	assert_eq((board.get_node("Gold") as Label3D).text, "Gold 0")


func test_tax_pot_fills_and_collects_through_player_interaction() -> void:
	var pile: Node3D = pot.get_node("CoinPile") as Node3D
	var gold: Label3D = board.get_node("Gold") as Label3D
	var iron: Label3D = board.get_node("Iron") as Label3D
	var jingle: AudioStreamPlayer3D = pot.get_node("CoinJingle") as AudioStreamPlayer3D
	var pop: CPUParticles3D = pot.get_node("CoinPop") as CPUParticles3D
	assert_eq(pot.collision_mask, 0)
	assert_eq(pot.collision_layer & player.collision_mask, 0)
	var worker: PeasantWorker = town.get_node("Lumberjack") as PeasantWorker
	assert_eq(pot.collision_layer & worker.collision_mask, 0)

	player.interactor.current_target = pot
	assert_eq(player.current_prompt_text(), "Tax pot is empty")
	player.try_interact()
	assert_false(pile.visible)
	assert_false(jingle.playing)
	assert_false(pop.emitting)
	assert_eq(gold.modulate, iron.modulate)

	assert_eq(town.sim.tax_pot_cap, 250)
	town.sim.advance(500.0)
	assert_true(pile.visible)
	assert_eq(town.sim.tax_pot, 125)
	assert_almost_eq(pile.position.y, lerpf(TaxPot.EMPTY_LEVEL, TaxPot.FULL_LEVEL, 0.5), 0.0001)
	town.sim.advance(499.0)
	assert_eq(town.sim.tax_pot, 249)
	town.sim.advance(1.0)
	assert_eq(town.sim.tax_pot, 250, "One worker still fills the pot in 1000 seconds")
	assert_almost_eq(pile.position.y, TaxPot.FULL_LEVEL, 0.0001)
	assert_eq((pot.get_node("Count") as Label3D).text, "Taxes 250")
	assert_eq(gold.text, "Gold 0")
	assert_eq(player.current_prompt_text(), "[Click / E] Collect taxes")

	player.try_interact()
	assert_false(pile.visible)
	assert_true(jingle.playing)
	assert_true(pop.emitting)
	assert_eq(town.sim.hub_gold, 250)
	assert_eq((pot.get_node("Count") as Label3D).text, "Taxes 0")
	assert_eq(gold.text, "Gold 250")
	assert_ne(gold.modulate, iron.modulate)
	assert_eq(iron.modulate, StockBoard.LOCKED_COLOR)


func test_worker_detour_routes_around_bench_while_the_front_approach_stays_clear() -> void:
	var delivery: Vector3 = town.hall.delivery_position()
	assert_true(town.hall.worker_detour(town.hall.worker_spawn.global_position, delivery).is_empty())
	var local_delivery: Vector3 = town.hall.to_local(delivery)
	var behind: Vector3 = town.hall.to_global(Vector3(local_delivery.x, 0.0, -1.0))
	var route: Array[Vector3] = town.hall.worker_detour(behind, delivery)
	assert_eq(route.size(), 2)
	var bench: CollisionShape3D = town.hall.get_node("Console/Collision") as CollisionShape3D
	var bench_left: float = bench.global_position.x - (bench.shape as BoxShape3D).size.x / 2.0
	for waypoint: Vector3 in route:
		assert_lt(waypoint.x, bench_left)


func test_spawn_button_charges_only_success_and_binds_each_paid_worker() -> void:
	var cost: int = HubEconomy.SPAWN_WORKER_PLANK_COST
	var lumberjack: PeasantWorker = town.get_node("Lumberjack") as PeasantWorker
	assert_eq(lumberjack.agent, town.sim.workers[0])
	_assert_job(lumberjack.agent, HubWorkerJob.Zone.INSIDE, HubWorkerJob.Role.CHOPPER)
	assert_true(town.sim.can_haul(lumberjack.agent))
	assert_eq(town.sim.hub_planks, 0)

	player.try_draw_sword()
	for frame: int in 60:
		player.visual.sword.update(1.0 / 60.0)
	assert_true(player.is_sword_drawn)
	town.sim.add_pile_wood(cost)
	button.interact(player)
	assert_eq(town.sim.workers.size(), 1)
	assert_eq(town.sim.hub_planks, 0)
	assert_eq(town.sim.pile_wood, cost)
	assert_false(town.has_node("Worker2"))
	assert_true((button.get_node("RejectSound") as AudioStreamPlayer3D).playing)

	town.sim.deposit_planks_at_hub(cost * 4)
	for slot: int in range(2, 5):
		button.interact(player)
		var worker: PeasantWorker = town.get_node("Worker%d" % slot) as PeasantWorker
		assert_eq(worker.agent, town.sim.workers[slot - 1])
		assert_eq(worker.global_position, town.hall.worker_spawn.global_position)
		assert_true(town.perimeter.is_inside_perimeter(worker.global_position))
		_assert_job(worker.agent,
			HubWorkerJob.Zone.INSIDE if slot == 2 else HubWorkerJob.Zone.OUTSIDE,
			HubWorkerJob.Role.CHOPPER if slot == 3 else HubWorkerJob.Role.CARRIER)
		assert_eq(town.sim.hub_planks, cost * (5 - slot))
		assert_true((button.get_node("PressSound") as AudioStreamPlayer3D).playing)
		assert_eq((board.get_node("Totals") as Label3D).text, "Workers %d/4" % slot)
		assert_eq((board.get_node("WoodRacks") as Label3D).text, "Logs 10/40 · Rack 0/40")
	assert_false(town.sim.can_haul(lumberjack.agent))
	assert_true(player.is_sword_drawn)
	var cap: MeshInstance3D = button.get_node("Cap") as MeshInstance3D
	var raised_z: float = cap.position.z
	await wait_seconds(0.11)
	assert_lt(cap.position.z, raised_z, "A successful press depresses the cap")
	await wait_seconds(0.20)
	assert_almost_eq(cap.position.z, raised_z, 0.001)

	var child_count: int = town.get_child_count()
	button.interact(player)
	assert_eq(town.sim.workers.size(), 4)
	assert_eq(town.get_child_count(), child_count)
	assert_eq(town.sim.hub_planks, cost)
	assert_eq(cap.material_override, button.reject_material, "A failed press flashes red")
	assert_true((button.get_node("RejectSound") as AudioStreamPlayer3D).playing)


func test_autopilot_lever_updates_the_live_destination_and_tracks_external_changes() -> void:
	var worker: WorkerAgent = town.sim.workers[0]
	var pile: Lumberhouse = town.get_node("Lumberhouse") as Lumberhouse
	assert_false(town.sim.autopilot)
	assert_eq(town.sim.carrier_destination(worker), pile.delivery_position())
	assert_eq(lever.prompt_text(player), "[Click / E] Autopilot on")

	player.interactor.current_target = lever
	player.try_interact()
	assert_true(town.sim.autopilot)
	assert_eq(town.sim.carrier_destination(worker), pile.delivery_position(),
		"#63: raw logs go to the yard input even on autopilot")
	worker.carried_planks = 2
	assert_eq(town.sim.carrier_destination(worker), town.hall.delivery_position(), "Planks go to the hall")
	worker.carried_planks = 0
	assert_eq(lever.prompt_text(player), "[Click / E] Autopilot off")
	assert_eq((board.get_node("Autopilot") as Label3D).text, "Autopilot ON")
	await wait_seconds(0.25)
	assert_almost_eq((lever.get_node("Handle") as Node3D).rotation_degrees.z, 35.0, 0.1)

	town.sim.set_autopilot(false)
	assert_eq(town.sim.carrier_destination(worker), pile.delivery_position())
	assert_eq((board.get_node("Autopilot") as Label3D).text, "Autopilot OFF")
	await wait_seconds(0.25)
	assert_almost_eq((lever.get_node("Handle") as Node3D).rotation_degrees.z, -35.0, 0.1)


func test_spawned_carriers_deliver_from_both_zones_in_the_live_scene() -> void:
	Engine.time_scale = 8.0
	town.sim.deposit_planks_at_hub(3 * HubEconomy.SPAWN_WORKER_PLANK_COST)
	for slot: int in range(2, 5):
		button.interact(player)

	var inside: WorkerAgent = town.sim.workers[1]
	var outside: WorkerAgent = town.sim.workers[3]
	var inside_deliveries: Array[int] = []
	var outside_deliveries: Array[int] = []
	inside.deposited.connect(func(amount: int) -> void: inside_deliveries.append(amount))
	outside.deposited.connect(func(amount: int) -> void: outside_deliveries.append(amount))

	town.set_physics_process(true)
	await wait_until(func() -> bool:
		return not inside_deliveries.is_empty() and not outside_deliveries.is_empty(), 95.0)
	assert_false(inside_deliveries.is_empty(), "The inside carrier reached the pile")
	assert_false(outside_deliveries.is_empty(), "The outside carrier reached the pile through the gate")
	assert_gte(town.sim.pile_wood, 2)
	assert_eq(town.sim.hub_planks, 0)

	# #63: a sawyer turns the input into planks; autopilot carries planks to the hall.
	assert_eq(town.sim.try_assign_sawyer(), HubEconomy.AssignStatus.ASSIGNED)
	lever.interact(player)
	await wait_until(func() -> bool: return town.sim.hub_planks >= 2, 95.0)
	assert_gte(town.sim.hub_planks, 2, "Autopilot carriers deliver sawn planks to the hall")


func _assert_job(worker: WorkerAgent, zone: HubWorkerJob.Zone, role: HubWorkerJob.Role) -> void:
	var job: HubWorkerJob = town.sim.worker_job(worker)
	assert_eq(job.zone, zone)
	assert_eq(job.role, role)


func test_hall_building_stands_behind_a_walkable_forecourt() -> void:
	var building: StaticBody3D = town.hall.building
	assert_not_null(building, "The town centre has a real hall building")
	assert_not_null(building.get_node_or_null("Collision"), "The hall is solid")
	assert_eq((building.get_node("Entrance/SignText") as Label3D).text, "TOWN HALL")
	var bench: CollisionShape3D = town.hall.get_node("Console/Collision") as CollisionShape3D
	var bench_back: float = bench.global_position.z - (bench.shape as BoxShape3D).size.z / 2.0
	var hall_front: float = town.hall.building_rect().end.y
	assert_gt(bench_back - hall_front, 2.5, "A forecourt separates the console from the hall")
	var forecourt: Vector3 = Vector3(0.0, 0.0, (bench_back + hall_front) * 0.5)
	assert_true(town.hall.worker_detour(forecourt, town.hall.delivery_position()).size() > 0,
		"Workers can leave the forecourt around the console")


func test_hall_building_sits_inside_the_yard_clear_of_trees() -> void:
	var rect: Rect2 = town.hall.building_rect()
	for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		assert_true(town.sim.is_inside_yard(Vector3(corner.x, 0.0, corner.y)))
	for tree: TreeRecord in town.sim.trees:
		var trunk: Vector2 = Vector2(tree.position.x, tree.position.z)
		assert_false(rect.grow(1.0).has_point(trunk), "No tree grows through the hall")


func test_hall_building_blocks_placement_but_its_sides_stay_buildable() -> void:
	var recipe: BuildingRecipe = null
	for candidate: BuildingRecipe in town.catalog.recipes:
		if candidate.id == BuildingRecipe.ARTISAN:
			recipe = candidate
	var behind_console: Vector3 = town.hall.building.global_position
	assert_eq(town.placement_problem(recipe, behind_console, 0.0), "Too close to the town hall")
	assert_eq(town.placement_problem(recipe, Vector3(-5.7, 2.2, -7.4), 0.0), "Too close to the town hall")
	assert_eq(town.placement_problem(recipe, Vector3(-9.0, 2.2, -6.0), 0.0), "")
	assert_eq(town.placement_problem(recipe, Vector3(10.0, 2.2, -5.5), 0.0), "")


func test_worker_detour_walks_around_the_hall_building() -> void:
	var rect: Rect2 = town.hall.building_rect()
	var behind: Vector3 = Vector3(rect.get_center().x, 0.0, rect.position.y - 1.5)
	var delivery: Vector3 = town.hall.delivery_position()
	var route: Array[Vector3] = town.hall.worker_detour(behind, delivery)
	assert_gt(route.size(), 0)
	var stops: Array[Vector3] = [behind]
	stops.append_array(route)
	stops.append(delivery)
	for index: int in stops.size() - 1:
		var a: Vector2 = Vector2(stops[index].x, stops[index].z)
		var b: Vector2 = Vector2(stops[index + 1].x, stops[index + 1].z)
		for step: int in 21:
			var point: Vector2 = a.lerp(b, step / 20.0)
			assert_false(rect.has_point(point), "Leg %d stays out of the hall at %s" % [index, point])

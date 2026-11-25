extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const ORE_SCENE: PackedScene = preload("res://scenes/props/iron_ore_chunk.tscn")
const PLOT: Vector3 = Vector3(-10.0, 2.2, 6.5)
const YARD: Vector3 = Vector3(-0.8, 2.2, -14.8)

var main: Node3D
var town: Town
var player: Player


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	town.progress.unlock_all()
	player = main.get_node("Player") as Player
	player.set_physics_process(false)
	town.set_physics_process(false)
	town.get_node("Lumberjack").set_physics_process(false)


func _finished_refinery() -> Refinery:
	return town.spawn_finished_building(BuildingRecipe.REFINERY, PLOT) as Refinery


func _load_ore(refinery: Refinery, amount: int) -> void:
	for chunk: int in amount:
		player.pick_up_iron_ore()
		refinery.hopper.interact(player)


func _ground_pickups() -> Array[IronPickup]:
	var pickups: Array[IronPickup] = []
	for child: Node in main.get_children():
		if child is IronPickup and not child.is_queued_for_deletion():
			pickups.append(child as IronPickup)
	return pickups


func test_three_independent_iron_rocks_form_one_cluster_inside_the_walls() -> void:
	town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, YARD)
	var deposits: Array[MineableRock] = []
	var centre: Vector3 = Vector3.ZERO
	for child: Node in main.get_children():
		var rock: MineableRock = child as MineableRock
		if rock == null or rock.yields_stone():
			continue
		assert_true(rock.is_in_group(Interactable.GROUP))
		assert_false(town.sim.rocks.has(rock.record))
		assert_true(town.perimeter.is_inside_perimeter(rock.global_position))
		var ground_position: Vector2 = Vector2(rock.global_position.x, rock.global_position.z)
		var clearance: float = Town.ROCK_CLEARANCE
		assert_false(town.hall.building_rect().grow(clearance).has_point(ground_position), "Hall building")
		assert_false(town.hall.keep_out_rect().grow(clearance).has_point(ground_position), "Hall forecourt")
		assert_false(town._gate_lane_rect().grow(clearance).has_point(ground_position), "Gate lane")
		assert_gt(rock.global_position.distance_to(town.sim.pile_position), clearance + Town.PATH_CLEARANCE)
		for tree: TreeRecord in town.sim.trees:
			assert_gt(rock.global_position.distance_to(tree.position), clearance + Town.TREE_CLEARANCE)
		for other: MineableRock in deposits:
			assert_between(rock.global_position.distance_to(other.global_position), 1.5, 2.5)
			assert_ne(rock.rotation.y, other.rotation.y)
			assert_ne(rock.scale, other.scale)
			assert_ne(rock.record, other.record)
		deposits.append(rock)
		centre += rock.global_position
	assert_eq(deposits.size(), 3)
	if deposits.is_empty():
		return
	centre /= deposits.size()

	var camera: Camera3D = Camera3D.new()
	main.add_child(camera)
	await wait_physics_frames(2)
	for deposit: MineableRock in deposits:
		var outward: Vector3 = (deposit.global_position - centre).normalized()
		player.global_position = deposit.global_position + outward * 1.7
		assert_true(town.perimeter.is_inside_perimeter(player.global_position))
		camera.global_position = player.global_position + Vector3.UP * 2.8
		camera.look_at(deposit.rock_mesh.global_position)
		player.interactor.update_target(player, camera)
		assert_eq(player.interactor.ray_target, deposit, "Each rock can be targeted from outside the cluster")


func _assert_ore_visibility(deposit: MineableRock, expected: bool) -> void:
	var veins: Node3D = deposit.get_node("Rock/OreVeins") as Node3D
	assert_eq(veins.get_child_count(), 18)
	for vein: MeshInstance3D in veins.get_children():
		assert_eq(vein.is_visible_in_tree(), expected, str(vein.name))


func test_ore_uses_shared_click_and_held_mining_then_depletes_and_respawns() -> void:
	var deposit: MineableRock = main.get_node("IronOreDeposit") as MineableRock
	var collision: CollisionShape3D = deposit.get_node("Collision") as CollisionShape3D
	var collision_transform: Transform3D = collision.global_transform
	var deposit_transform: Transform3D = deposit.global_transform
	_assert_ore_visibility(deposit, true)
	assert_eq(deposit.prompt_text(player), "[Click / E] Mine iron ore")
	player.interactor.ray_target = deposit
	player.try_use()
	assert_eq(deposit.strikes_done, 1)
	assert_eq(_ground_pickups().size(), 0)
	deposit.interact_held(player, 0.0)
	assert_eq(deposit.strikes_done, 1, "Held E respects the click strike cooldown")

	for index: int in deposit.strikes_to_crack * deposit.chunk_yield - 1:
		deposit.advance(deposit.strike_cooldown)
		deposit.interact_held(player, 0.0)
		assert_eq(deposit.rock_mesh.scale, Vector3.ONE)
		if deposit.strikes_done == 0 and not deposit.is_depleted:
			_assert_ore_visibility(deposit, true)
	assert_eq(_ground_pickups().size(), deposit.chunk_yield)
	assert_eq(_ground_pickups()[0].kind, IronPickup.Kind.ORE)
	assert_true(deposit.is_depleted)
	assert_false(deposit.can_interact(player))
	_assert_ore_visibility(deposit, false)
	assert_eq(deposit.global_transform, deposit_transform)
	assert_eq(collision.global_transform, collision_transform)
	assert_false(collision.disabled)
	assert_true(deposit.rock_mesh.is_visible_in_tree())
	assert_true((deposit.rock_mesh.get_node("ShoulderLeft") as MeshInstance3D).is_visible_in_tree())
	assert_true((deposit.rock_mesh.get_node("ShoulderRight") as MeshInstance3D).is_visible_in_tree())
	assert_true((deposit.rock_mesh.get_node("ShoulderBack") as MeshInstance3D).is_visible_in_tree())
	assert_true((deposit.rock_mesh.get_node("Crown") as MeshInstance3D).is_visible_in_tree())
	assert_eq(deposit.prompt_text(player), "")
	deposit.interact(player)
	deposit.advance(deposit.strike_cooldown)
	deposit.interact_held(player, 0.0)
	assert_eq(deposit.strikes_done, 0)
	assert_eq(_ground_pickups().size(), deposit.chunk_yield)

	deposit.advance(deposit.respawn_seconds - deposit.strike_cooldown - 0.1)
	assert_true(deposit.is_depleted)
	_assert_ore_visibility(deposit, false)
	deposit.advance(0.2)
	assert_false(deposit.is_depleted)
	assert_eq(deposit.chunks_remaining, deposit.chunk_yield)
	assert_eq(deposit.rock_mesh.scale, Vector3.ONE)
	_assert_ore_visibility(deposit, true)
	for strike: int in deposit.strikes_to_crack:
		deposit.interact(player)
	assert_eq(_ground_pickups().size(), deposit.chunk_yield + 1)
	assert_eq(town.sim.hub_iron, 0)


func test_iron_veins_regrow_when_the_sim_advances_the_record() -> void:
	var deposit: MineableRock = main.get_node("IronOreDeposit") as MineableRock
	var hub: HubEconomy = HubEconomy.new()
	hub.add_rock_record(deposit.record)
	deposit.sim_driven = true
	for strike: int in deposit.strikes_to_crack * deposit.chunk_yield:
		deposit.interact(player)
	_assert_ore_visibility(deposit, false)

	hub.advance(deposit.respawn_seconds - 0.1)
	assert_true(deposit.is_depleted)
	hub.advance(0.2)

	_assert_ore_visibility(deposit, true)
	assert_true(deposit.can_interact(player))
	deposit.interact_held(player, 0.0)
	assert_eq(deposit.strikes_done, 1, "Held mining can resume immediately")
	for strike: int in deposit.strikes_to_crack - 1:
		deposit.advance(deposit.strike_cooldown)
		deposit.interact_held(player, 0.0)
	assert_eq(_ground_pickups().size(), deposit.chunk_yield + 1)


func test_refinery_is_built_from_the_board_and_payment_is_atomic() -> void:
	var board: BuildBoard = town.get_node("BuildBoard") as BuildBoard
	var control: BuildBoardControl = board.control_for(BuildingRecipe.REFINERY)
	var recipe: BuildingRecipe = control.recipe
	assert_null(town.get_node_or_null("Refinery"))
	assert_null(town.sim.refinery)
	assert_eq(recipe.cost_text(), "12 planks + 8 slabs")

	town.sim.deposit_planks_at_hub(12)
	town.sim.deposit_slabs_at_hub(7)
	assert_eq(town.try_place_building(recipe, PLOT, 0.0), Town.PlaceStatus.NOT_ALLOWED)
	assert_eq(town.sim.hub_planks, 12)
	assert_eq(town.sim.hub_slabs, 7)

	town.sim.deposit_slabs_at_hub(1)
	control.interact(player)
	assert_true(town.placer.is_active())
	assert_eq(town.try_place_building(recipe, Vector3(0.0, 2.2, 10.0), 0.0), Town.PlaceStatus.BLOCKED)
	assert_eq(town.sim.hub_planks, 12)
	assert_eq(town.sim.hub_slabs, 8)
	assert_eq(town.try_place_building(recipe, PLOT, 0.0), Town.PlaceStatus.PLACED)
	assert_eq(town.sim.hub_planks, 0)
	assert_eq(town.sim.hub_slabs, 0)

	var site: ConstructionSite = town.sites[0]
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.FOUNDATION)
	site.record.add_work(recipe.foundation_seconds)
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.FRAME)
	site.record.add_work(recipe.frame_seconds)
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.RISING)
	assert_null(town.sim.refinery)
	site.record.add_work(recipe.rise_seconds)
	var refinery: Refinery = town.get_node("Refinery") as Refinery
	assert_true(refinery.lever.can_interact(player))
	assert_true(town.sites.is_empty())
	assert_eq(town.built_count(BuildingRecipe.REFINERY), 1)
	assert_almost_eq(town.sim.refinery.duration, 5.0, 0.001)


func test_manual_smelt_rejects_invalid_starts_and_uses_one_hub_plank_per_ingot() -> void:
	var refinery: Refinery = _finished_refinery()
	var smelter: RefinerySmelter = town.sim.refinery
	town.sim.add_pile_wood(6)
	town.sim.deposit_planks_at_hub(1)
	assert_string_contains(refinery.lever.prompt_text(player), "needs ore")
	refinery.lever.interact(player)
	assert_false(smelter.is_smelting())
	assert_eq(town.sim.hub_planks, 1)

	_load_ore(refinery, 1)
	refinery.lever.interact(player)
	assert_true(smelter.is_smelting())
	assert_eq(town.sim.hub_planks, 0)
	assert_eq(smelter.ore, 0)
	assert_eq(town.sim.pile_wood, 6)
	assert_string_contains(refinery.lever.prompt_text(player), "already smelting")
	refinery.lever.interact(player)
	player.pick_up_iron_ore()
	assert_string_contains(refinery.hopper.prompt_text(player), "closed")
	refinery.hopper.interact(player)
	assert_eq(player.carried, Player.Carried.IRON_ORE)
	assert_eq(smelter.ore, 0)

	smelter.advance(smelter.duration - 0.1)
	assert_eq(refinery.bench_output.get_child_count(), 0)
	smelter.advance(0.2)
	assert_eq(refinery.bench_output.get_child_count(), 1)
	assert_false(smelter.is_smelting())
	assert_eq(town.sim.hub_iron, 0)
	refinery.hopper.interact(player)
	assert_false(player.is_carrying())
	assert_eq(smelter.ore, 1)
	assert_string_contains(refinery.lever.prompt_text(player), "1 plank")
	refinery.lever.interact(player)
	smelter.advance(smelter.duration)
	assert_eq(refinery.bench_output.get_child_count(), 1)
	assert_eq(smelter.ore, 1)
	assert_eq(town.sim.pile_wood, 6)


func test_assigned_worker_walks_to_refinery_then_runs_batches_until_fuel_runs_out() -> void:
	var refinery: Refinery = _finished_refinery()
	var smelter: RefinerySmelter = town.sim.refinery
	town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, YARD)
	assert_eq(town.sim.try_assign_sawyer(), HubEconomy.AssignStatus.ASSIGNED)
	assert_string_contains(refinery.assign_lever.prompt_text(player), "no free worker")
	refinery.assign_lever.interact(player)
	assert_null(smelter.operator)

	town.sim.deposit_planks_at_hub(HubEconomy.SPAWN_WORKER_PLANK_COST + 2)
	var spawn: SpawnWorkerButton = town.hall.get_node("Console/SpawnButton") as SpawnWorkerButton
	spawn.interact(player)
	town.get_node("Worker2").set_physics_process(false)
	var worker: WorkerAgent = town.sim.workers[1]
	refinery.assign_lever.interact(player)
	assert_eq(smelter.operator, worker)
	assert_ne(town.sim.sawyer, worker)
	_load_ore(refinery, 3)
	town.sim.advance(0.1)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_SMELTER)
	assert_eq(town.sim.hub_planks, 2)
	assert_false(smelter.is_smelting())
	for waypoint: Vector3 in worker.remaining_route():
		worker.position = waypoint
		town.sim.advance(0.0)
	assert_eq(worker.task, WorkerAgent.Task.SMELT)
	assert_eq(worker.position, refinery.worker_spot.global_position)
	town.sim.advance(smelter.duration * 2.0)
	assert_eq(refinery.bench_output.get_child_count(), 2)
	assert_eq(town.sim.hub_planks, 0)
	assert_eq(smelter.ore, 1)
	assert_eq(town.sim.hub_iron, 0)
	town.sim.advance(smelter.duration)
	assert_eq(refinery.bench_output.get_child_count(), 2)

	town.sim.deposit_planks_at_hub(1)
	town.sim.advance(0.0)
	assert_true(smelter.is_smelting(), "The worker resumes when the hall has fuel")
	refinery.assign_lever.interact(player)
	assert_null(smelter.operator)
	assert_eq(worker.task, WorkerAgent.Task.IDLE)
	town.sim.advance(smelter.duration)
	assert_eq(refinery.bench_output.get_child_count(), 3, "The lit furnace can finish the paid batch")


func test_ore_and_ingots_share_hands_and_can_be_dropped_at_the_feet() -> void:
	player.global_position = Vector3(8.0, 2.9, 7.0)
	await wait_physics_frames(2)
	var ore: IronPickup = ORE_SCENE.instantiate() as IronPickup
	main.add_child(ore)
	player.carry_capacity = 2
	player.pick_up_log()
	assert_false(ore.can_interact(player), "Even with room for another log, the hands hold one kind")
	ore.interact(player)
	assert_false(ore.is_queued_for_deletion())
	player.drop_log()

	assert_true(player.try_draw_sword())
	ore.interact(player)
	player.visual.apply_look()
	assert_true(player.visual.carried_ore.visible)
	assert_false(player.visual.carried_log.visible)
	assert_eq(player.visual.sword.state, Sword.State.SHEATHED)
	assert_false(player.try_draw_sword())
	player.pick_up_ingot()
	assert_eq(player.carried, Player.Carried.IRON_ORE)

	player.try_interact()
	var dropped: Array[IronPickup] = _ground_pickups()
	assert_eq(dropped.size(), 1)
	assert_eq(dropped[0].kind, IronPickup.Kind.ORE)
	assert_false(player.is_carrying())
	assert_true(dropped[0].can_interact(player))

	player.pick_up_ingot()
	player.visual.apply_look()
	assert_true(player.visual.carried_ingot.visible)
	assert_false(player.try_draw_sword())
	player.try_interact()
	dropped = _ground_pickups()
	assert_eq(dropped.size(), 2)
	assert_eq(dropped[1].kind, IronPickup.Kind.INGOT)
	assert_false(player.is_carrying())
	assert_eq(town.sim.hub_iron, 0)


func test_only_an_ingot_at_the_live_chute_lights_the_iron_slot() -> void:
	var refinery: Refinery = _finished_refinery()
	var chute: DepositChute = town.hall.get_node("Console/Chute") as DepositChute
	var readout: Label3D = town.hall.get_node("Console/StockBoard/Iron") as Label3D
	var lumber: Lumberhouse = town.spawn_finished_building(BuildingRecipe.LUMBER_YARD, YARD) as Lumberhouse
	var masonry: Masonhouse = town.spawn_finished_building(BuildingRecipe.MASONHOUSE,
		Vector3(9.0, 2.2, 6.0)) as Masonhouse

	player.pick_up_iron_ore()
	assert_false(lumber.can_interact(player))
	assert_false(masonry.can_interact(player))
	assert_false(chute.accepts(player))
	chute.interact(player)
	assert_eq(player.carried, Player.Carried.IRON_ORE)
	assert_eq(readout.modulate, StockBoard.LOCKED_COLOR)

	refinery.hopper.interact(player)
	town.sim.deposit_planks_at_hub(1)
	refinery.lever.interact(player)
	town.sim.refinery.advance(refinery.smelt_seconds)
	var ingot: IronPickup = refinery.bench_output.get_child(0) as IronPickup
	assert_eq(ingot.prompt_text(player), "[Click / E] Pick up ingot")
	ingot.interact(player)
	assert_false(lumber.can_interact(player))
	assert_false(masonry.can_interact(player))
	assert_false(town.sim.board_snapshot().iron.unlocked)
	assert_eq(town.sim.hub_iron, 0)

	assert_true(chute.accepts(player))
	chute.interact(player)
	assert_false(player.is_carrying())
	assert_true(town.sim.board_snapshot().iron.unlocked)
	assert_eq(readout.text, "Iron 1")
	assert_eq(readout.modulate, StockBoard.IRON_COLOR)
	assert_eq(town.sim.pile_wood, 0)
	assert_eq(town.sim.mason_input, 0)
	assert_eq(town.sim.hub_planks, 0)
	assert_eq(town.sim.hub_slabs, 0)


func test_refinery_controls_and_bench_are_targetable_by_the_camera_ray() -> void:
	var refinery: Refinery = _finished_refinery()
	var camera: Camera3D = Camera3D.new()
	main.add_child(camera)
	town.sim.deposit_planks_at_hub(1)
	player.pick_up_iron_ore()
	await wait_physics_frames(2)

	var hopper: Node3D = refinery.hopper
	var hopper_rim: Vector3 = hopper.global_position + Vector3(0.0, 1.18, 0.0)
	_aim(camera, hopper_rim, Vector3(0.7, 0.0, 1.4))
	assert_eq(player.interactor.ray_target, hopper)
	player.try_interact()
	assert_eq(town.sim.refinery.ore, 1)

	var lever: SmeltLever = refinery.lever
	_aim(camera, lever.interact_position(), Vector3(0.0, 0.0, 1.35))
	assert_eq(player.interactor.ray_target, lever)
	player.try_use()
	assert_true(town.sim.refinery.is_smelting())
	town.sim.refinery.advance(refinery.smelt_seconds)
	await wait_physics_frames(2)

	var ingot: IronPickup = refinery.bench_output.get_child(0) as IronPickup
	_aim(camera, ingot.global_position + Vector3.UP * 0.075, Vector3(0.0, 0.0, 1.7))
	assert_eq(player.interactor.ray_target, ingot)
	player.try_interact()
	assert_eq(player.carried, Player.Carried.INGOT)


func _aim(camera: Camera3D, at: Vector3, offset: Vector3) -> void:
	player.global_position = Vector3(at.x, PLOT.y, at.z) + offset
	camera.global_position = player.global_position + Vector3(0.0, 2.8, 2.7)
	camera.look_at(at)
	player.interactor.update_target(player, camera)

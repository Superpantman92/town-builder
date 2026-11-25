extends GutTest
## #63: the lumber yard saws raw logs into planks, worker-operated. Only planks
## delivered to the hub are spendable; raw logs always go to the yard's input.

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const LUMBERHOUSE_SCENE: PackedScene = preload("res://scenes/props/lumberhouse.tscn")
const LUMBER_YARD_POSITION: Vector3 = Vector3(-0.8, 2.2, -14.8)

const PILE: Vector3 = Vector3(-3.0, 0.0, 0.0)
const SAW: Vector3 = Vector3(-1.0, 0.0, 0.0)
const OUTPUT: Vector3 = Vector3(0.0, 0.0, 0.0)
const CHUTE: Vector3 = Vector3(4.0, 0.0, 1.0)
const INSIDE_SITE: Vector3 = Vector3(2.0, 0.0, 3.0)

var hub: HubEconomy


func before_each() -> void:
	hub = HubEconomy.new()
	hub.set_yard(func(point: Vector3) -> bool: return point.z < 5.0, Vector3(0, 0, 4), Vector3(0, 0, 6))
	hub.pile_position = PILE
	hub.saw_position = SAW
	hub.output_position = OUTPUT
	hub.hub_position = CHUTE


func after_each() -> void:
	Engine.time_scale = 1.0


func _register_starting_worker() -> WorkerAgent:
	var worker: WorkerAgent = WorkerAgent.new(0, PILE)
	assert_true(hub.register_starting_worker(worker))
	return worker


func _walk_to_end(worker: WorkerAgent) -> void:
	for step: int in 10:
		if not worker.is_walking():
			return
		worker.position = worker.current_waypoint()
		hub.advance(0.0)
	fail_test("The worker did not finish walking")


## Assigns the starting worker and walks them to the saw.
func _seat_sawyer() -> WorkerAgent:
	var worker: WorkerAgent = _register_starting_worker()
	assert_eq(hub.try_assign_sawyer(), HubEconomy.AssignStatus.ASSIGNED)
	hub.advance(0.0)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_STATION)
	assert_eq(worker.remaining_route()[-1], SAW)
	_walk_to_end(worker)
	assert_eq(worker.task, WorkerAgent.Task.SAW)
	return worker


func test_default_saw_turns_one_log_into_two_planks_over_four_seconds() -> void:
	assert_eq(hub.logs_per_batch, 1)
	assert_eq(hub.planks_per_batch, 2)
	assert_almost_eq(hub.saw_seconds, 4.0, 0.001)
	var sawyer: WorkerAgent = _seat_sawyer()
	hub.add_pile_wood(3)
	hub.advance(3.9)
	assert_eq(hub.yard_planks, 0, "Not done before the saw time")
	assert_eq(hub.pile_wood, 3, "The log is used when the batch finishes")
	assert_true(sawyer.is_sawing())
	hub.advance(0.1)
	assert_eq(hub.yard_planks, 2)
	assert_eq(hub.pile_wood, 2)
	hub.advance(8.0)
	assert_eq(hub.yard_planks, 6)
	assert_eq(hub.pile_wood, 0)
	hub.advance(0.0)
	assert_false(sawyer.is_sawing(), "An empty input leaves the sawyer idling at the station")
	assert_eq(sawyer.task, WorkerAgent.Task.SAW)
	assert_eq(hub.hub_planks, 0, "Output planks are not spendable")
	hub.add_pile_wood(1)
	hub.advance(4.0)
	assert_eq(hub.yard_planks, 8, "Work resumes when logs appear")


func test_exported_yard_settings_drive_the_rate() -> void:
	var lumberhouse: Lumberhouse = LUMBERHOUSE_SCENE.instantiate() as Lumberhouse
	lumberhouse.planks_per_batch = 3
	lumberhouse.logs_per_batch = 2
	lumberhouse.saw_seconds = 1.5
	lumberhouse.output_capacity = 12
	add_child_autofree(lumberhouse)
	lumberhouse.bind(hub)
	assert_eq(hub.yard_output_capacity, 12)
	assert_almost_eq(hub.saw_position.distance_to(lumberhouse.station_position()), 0.0, 0.001)
	assert_almost_eq(hub.output_position.distance_to(lumberhouse.plank_rack.pickup_position()), 0.0, 0.001)
	hub.saw_position = SAW
	_seat_sawyer()
	hub.add_pile_wood(5)
	hub.advance(1.5)
	assert_eq(hub.yard_planks, 3)
	assert_eq(hub.pile_wood, 3)
	hub.advance(3.0)
	assert_eq(hub.yard_planks, 6)
	assert_eq(hub.pile_wood, 1, "A partial batch of logs is not sawn")
	hub.advance(10.0)
	assert_eq(hub.yard_planks, 6)


func test_no_production_without_an_assigned_worker_at_the_station() -> void:
	var worker: WorkerAgent = _register_starting_worker()
	hub.add_pile_wood(5)
	for tick: int in 100:
		hub.advance(0.5)
	assert_eq(hub.yard_planks, 0, "Nobody at the saw: nothing is produced")
	assert_eq(hub.pile_wood, 5)
	assert_false(hub.work_saw(10.0), "The saw does not run by itself")
	assert_eq(hub.yard_planks, 0)

	assert_eq(hub.try_assign_sawyer(), HubEconomy.AssignStatus.ASSIGNED)
	hub.advance(0.0)
	hub.advance(10.0)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_STATION)
	assert_eq(hub.yard_planks, 0, "Still walking: no planks yet")


func test_assign_takes_a_roster_worker_and_a_second_press_releases_them() -> void:
	assert_eq(hub.toggle_sawyer(), HubEconomy.AssignStatus.NO_FREE_WORKER, "No roster, nobody to assign")
	assert_null(hub.sawyer)
	hub.add_worker(PILE)
	assert_eq(hub.try_assign_sawyer(), HubEconomy.AssignStatus.NO_FREE_WORKER,
		"An unassigned legacy lumberjack is not on the hub roster")

	var fresh: HubEconomy = HubEconomy.new()
	fresh.has_drop_off = false
	assert_true(fresh.register_starting_worker(WorkerAgent.new()))
	assert_eq(fresh.try_assign_sawyer(), HubEconomy.AssignStatus.NO_YARD)

	hub = HubEconomy.new()
	hub.set_yard(func(point: Vector3) -> bool: return point.z < 5.0, Vector3(0, 0, 4), Vector3(0, 0, 6))
	hub.pile_position = PILE
	hub.saw_position = SAW
	var starting: WorkerAgent = _register_starting_worker()
	var tree: TreeRecord = hub.add_tree(INSIDE_SITE)
	hub.advance(0.0)
	assert_eq(starting.task, WorkerAgent.Task.WALK_TO_TREE)
	watch_signals(hub)
	assert_eq(hub.toggle_sawyer(), HubEconomy.AssignStatus.ASSIGNED, "The starting worker is eligible")
	assert_same(hub.sawyer, starting)
	assert_signal_emitted_with_parameters(hub, "sawyer_changed", [starting])
	assert_true(hub.board_snapshot().sawyer_assigned)
	hub.advance(0.0)
	assert_eq(starting.task, WorkerAgent.Task.WALK_TO_STATION)
	assert_eq(tree.claimed_by, TreeRecord.UNCLAIMED, "The tree is let go")
	assert_false(hub.can_haul(starting), "The sawyer does not haul")
	assert_null(hub.free_sawyer_candidate(), "One station: nobody else is free")

	assert_eq(hub.toggle_sawyer(), HubEconomy.AssignStatus.RELEASED)
	assert_null(hub.sawyer)
	assert_eq(starting.task, WorkerAgent.Task.IDLE)
	hub.advance(0.0)
	assert_eq(starting.task, WorkerAgent.Task.WALK_TO_TREE, "Released back to chopping")
	assert_true(hub.can_haul(starting))


func test_an_idle_spawned_worker_is_preferred_over_a_busy_one() -> void:
	var chopper: WorkerAgent = _register_starting_worker()
	hub.add_tree(INSIDE_SITE)
	hub.deposit_planks_at_hub(HubEconomy.SPAWN_WORKER_PLANK_COST)
	var carrier: WorkerAgent = hub.try_spawn_worker(PILE).worker
	hub.advance(0.0)
	assert_eq(chopper.task, WorkerAgent.Task.WALK_TO_TREE)
	assert_eq(carrier.task, WorkerAgent.Task.IDLE)
	assert_same(hub.free_sawyer_candidate(), carrier)
	hub.try_assign_sawyer()
	assert_same(hub.sawyer, carrier)
	assert_true(hub.can_haul(chopper), "The solo chopper hauls again while its carrier saws")


func test_a_busy_sawyer_finishes_their_delivery_first() -> void:
	var worker: WorkerAgent = _register_starting_worker()
	var tree: TreeRecord = hub.add_tree(INSIDE_SITE)
	hub.advance(0.0)
	_walk_to_end(worker)
	hub.advance(worker.chop_seconds)
	hub.try_assign_sawyer()
	hub.advance(tree.fall_seconds)
	assert_eq(worker.task, WorkerAgent.Task.BUCK, "A falling tree is still bucked")
	hub.advance(worker.buck_seconds)
	assert_eq(worker.task, WorkerAgent.Task.IDLE, "A sawyer does not haul; the logs stay at the tree")
	hub.advance(0.0)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_STATION)


func test_a_sawyer_holding_a_log_at_a_full_input_brings_it_to_the_saw() -> void:
	var worker: WorkerAgent = _register_starting_worker()
	hub.pile_capacity = 1
	hub.add_pile_wood(1)
	worker.carried_wood = 1
	worker._start_route(hub, PILE, hub.drop_off_reach)
	worker._set_task(WorkerAgent.Task.WALK_TO_DROP_OFF)
	_walk_to_end(worker)
	hub.advance(worker.deposit_seconds)
	assert_eq(worker.task, WorkerAgent.Task.DEPOSIT, "Waiting at the full input pile")
	hub.try_assign_sawyer()
	hub.advance(0.0)
	assert_eq(worker.task, WorkerAgent.Task.WALK_TO_STATION)
	_walk_to_end(worker)
	hub.advance(hub.saw_seconds)
	assert_eq(hub.yard_planks, 2)
	assert_eq(worker.carried_wood, 0, "The held log goes into the freed input slot")
	assert_eq(hub.pile_wood, 1)


func test_plank_deposit_unlocks_and_increments_only_planks() -> void:
	assert_false(hub.planks_unlocked)
	assert_false(hub.board_snapshot().planks.unlocked)
	watch_signals(hub)
	assert_eq(hub.deposit_planks_at_hub(0), 0)
	assert_false(hub.planks_unlocked)
	assert_eq(hub.deposit_planks_at_hub(3), 3)
	assert_eq(hub.hub_planks, 3)
	assert_true(hub.planks_unlocked)
	assert_signal_emitted_with_parameters(hub, "hub_planks_changed", [3])
	assert_eq(hub.hub_stone, 0)
	assert_eq(hub.hub_slabs, 0)
	assert_eq(hub.pile_wood, 0)
	assert_eq(hub.yard_planks, 0)
	var snapshot: HubStockSnapshot = hub.board_snapshot()
	assert_eq(snapshot.planks.value, 3)
	assert_true(snapshot.planks.unlocked)
	assert_false(snapshot.iron.unlocked)
	assert_false(snapshot.gold.unlocked)

	assert_eq(hub.try_spawn_worker(PILE).status, HubEconomy.SpawnStatus.NOT_ENOUGH_PLANKS)
	hub.deposit_planks_at_hub(7)
	assert_eq(hub.try_spawn_worker(PILE).status, HubEconomy.SpawnStatus.SUCCESS)
	assert_eq(hub.hub_planks, 0)
	assert_true(hub.board_snapshot().planks.unlocked, "The slot stays unlocked once spent")


func test_raw_logs_never_pay_for_a_worker() -> void:
	hub.add_pile_wood(40)
	hub.add_yard_planks(40)
	hub.stock.add_wood(40)
	var result: HubEconomy.SpawnResult = hub.try_spawn_worker(PILE)
	assert_eq(result.status, HubEconomy.SpawnStatus.NOT_ENOUGH_PLANKS,
		"Input logs, output planks, and legacy wood are not spendable")
	assert_eq(hub.pile_wood, 40)
	assert_eq(hub.yard_planks, 40)
	assert_false(hub.has_method("deposit_at_hub"), "No raw-wood deposit path remains")


func test_carriers_deliver_raw_logs_to_the_input_even_on_autopilot() -> void:
	var worker: WorkerAgent = _register_starting_worker()
	var tree: TreeRecord = hub.add_tree(INSIDE_SITE)
	hub.set_autopilot(true)
	hub.advance(0.0)
	_walk_to_end(worker)
	hub.advance(worker.chop_seconds)
	hub.advance(tree.fall_seconds)
	hub.advance(worker.buck_seconds)
	hub.advance(worker.pickup_seconds)
	assert_eq(worker.carried_wood, 1)
	assert_eq(hub.carrier_destination(worker), PILE)
	_walk_to_end(worker)
	hub.advance(worker.deposit_seconds)
	assert_eq(hub.pile_wood, 1)
	assert_eq(hub.hub_planks, 0)


func test_autopilot_off_leaves_output_planks_and_on_fetches_them_to_the_hub() -> void:
	var worker: WorkerAgent = _register_starting_worker()
	hub.add_yard_planks(4)
	hub.add_pile_wood(5)
	for tick: int in 20:
		hub.advance(0.5)
	assert_eq(worker.task, WorkerAgent.Task.IDLE)
	assert_eq(hub.yard_planks, 4)
	assert_eq(hub.hub_planks, 0, "Autopilot off: planks stay on the output rack")

	hub.set_autopilot(true)
	hub.advance(0.0)
	assert_eq(worker.task, WorkerAgent.Task.FETCH_PLANKS)
	assert_eq(worker.remaining_route()[-1], OUTPUT)
	_walk_to_end(worker)
	assert_eq(worker.carried_planks, HubEconomy.PLANKS_PER_CARRIER_TRIP)
	assert_eq(worker.carried_wood, 0)
	_walk_to_end(worker)
	hub.advance(worker.deposit_seconds)
	assert_eq(hub.hub_planks, 2)
	assert_eq(hub.pile_wood, 5, "Input logs are never fetched to the hall")


func test_full_input_pauses_choppers_and_full_output_pauses_the_saw() -> void:
	var sawyer: WorkerAgent = _seat_sawyer()
	hub.deposit_planks_at_hub(HubEconomy.SPAWN_WORKER_PLANK_COST * 2)
	hub.try_spawn_worker(PILE)
	var chopper: WorkerAgent = hub.try_spawn_worker(Vector3(0, 0, 8)).worker
	var tree: TreeRecord = hub.add_tree(Vector3(2, 0, 8))
	hub.pile_capacity = 2
	hub.add_pile_wood(2)
	hub.yard_output_capacity = 4
	assert_true(hub.pile_full)
	hub.advance(0.0)
	assert_eq(chopper.task, WorkerAgent.Task.IDLE, "A full input stops new trees")
	assert_eq(tree.claimed_by, TreeRecord.UNCLAIMED)
	assert_true(hub.board_snapshot().pile_full)

	hub.advance(hub.saw_seconds)
	assert_false(hub.pile_full)
	hub.advance(0.0)
	assert_eq(chopper.task, WorkerAgent.Task.WALK_TO_TREE, "Room in the input resumes chopping")

	hub.advance(hub.saw_seconds)
	assert_eq(hub.yard_planks, 4)
	assert_true(hub.output_full)
	assert_true(hub.board_snapshot().output_full)
	hub.add_pile_wood(1)
	hub.advance(hub.saw_seconds * 3)
	assert_eq(hub.yard_planks, 4, "A full output rack stops the saw")
	assert_eq(hub.pile_wood, 1)
	assert_false(sawyer.is_sawing())
	hub.try_take_yard_planks(2)
	hub.advance(hub.saw_seconds)
	assert_eq(hub.yard_planks, 4, "Taking planks frees the saw")
	assert_eq(hub.pile_wood, 0)


func test_yard_scene_shows_planks_and_full_on_the_output_rack() -> void:
	var lumberhouse: Lumberhouse = LUMBERHOUSE_SCENE.instantiate() as Lumberhouse
	add_child_autofree(lumberhouse)
	assert_eq(lumberhouse.plank_rack.collision_layer, 0, "Unbound yard controls are inert")
	assert_eq(lumberhouse.sawyer_lever.collision_layer, 0)
	lumberhouse.bind(hub)
	assert_eq(lumberhouse.plank_rack.collision_layer, CarryItem.WORLD_LAYER)
	var rack: PlankRack = lumberhouse.plank_rack
	for total: int in range(2, hub.yard_output_capacity + 1, 2):
		hub.add_yard_planks(2)
		assert_eq(rack.stack.get_child_count(), total)
		assert_eq(rack.full_sign.visible, total == hub.yard_output_capacity)
	assert_false(lumberhouse.full_sign.visible, "The input FULL is separate")
	assert_true(rack.stack.get_child(0) is MeshInstance3D, "Planks are flat boards, not log scenes")
	var board: BoxMesh = (rack.stack.get_child(0) as MeshInstance3D).mesh as BoxMesh
	assert_lt(board.size.y, board.size.x, "A plank is thinner than it is wide")


func test_yard_lever_assigns_releases_and_rejects_with_feedback() -> void:
	var lumberhouse: Lumberhouse = LUMBERHOUSE_SCENE.instantiate() as Lumberhouse
	add_child_autofree(lumberhouse)
	lumberhouse.bind(hub)
	var lever: SawyerLever = lumberhouse.sawyer_lever
	var player: Player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)
	assert_true(lever.can_interact(player))
	assert_eq(lever.prompt_text(player), "[Click / E] Assign sawyer (no free worker)")
	lever.interact(player)
	assert_null(hub.sawyer)
	assert_true((lever.get_node("RejectSound") as AudioStreamPlayer3D).playing)
	assert_eq((lever.get_node("Handle/Grip") as MeshInstance3D).material_override, lever.reject_material)

	var worker: WorkerAgent = _register_starting_worker()
	assert_eq(lever.prompt_text(player), "[Click / E] Assign sawyer")
	lever.interact(player)
	assert_same(hub.sawyer, worker)
	assert_eq(lever.prompt_text(player), "[Click / E] Release sawyer (Worker 1)")
	assert_true((lever.get_node("Click") as AudioStreamPlayer3D).playing)
	await wait_seconds(0.25)
	assert_almost_eq((lever.get_node("Handle") as Node3D).rotation_degrees.z, SawyerLever.ON_ANGLE, 0.1)
	lever.interact(player)
	assert_null(hub.sawyer)


func test_player_carries_planks_one_at_a_time_and_cannot_mix_loads() -> void:
	var lumberhouse: Lumberhouse = LUMBERHOUSE_SCENE.instantiate() as Lumberhouse
	add_child_autofree(lumberhouse)
	lumberhouse.bind(hub)
	var rack: PlankRack = lumberhouse.plank_rack
	var player: Player = (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)
	assert_false(rack.can_interact(player), "Nothing to take yet")
	hub.add_yard_planks(2)
	rack.interact(player)
	assert_eq(player.carried, Player.Carried.PLANK)
	assert_eq(player.carried_planks, 1)
	assert_eq(hub.yard_planks, 1)
	assert_true(player.visual.carrying_plank, "The leader holds a plank, not a log")
	assert_false(player.visual.carrying_stone)
	assert_false(player.can_carry_more())
	assert_false(lumberhouse.can_interact(player), "The log rack does not take planks")
	assert_eq(player.drop_log(), 0)
	assert_eq(rack.prompt_text(player), "[Click / E] Put plank back")
	rack.interact(player)
	assert_eq(hub.yard_planks, 2)
	assert_false(player.is_carrying())
	assert_eq(hub.hub_planks, 0)


func test_live_chute_refuses_logs_and_stone_and_accepts_planks() -> void:
	var main: Node3D = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	var town: Town = main.get_node("Town") as Town
	var player: Player = main.get_node("Player") as Player
	player.set_physics_process(false)
	town.set_physics_process(false)
	var chute: DepositChute = town.hall.get_node("Console/Chute") as DepositChute
	assert_eq(town.hall.get_node("Console/SpawnButton").call("prompt_text", player),
		"[Click / E] Spawn worker (10 planks)")

	player.pick_up_log()
	assert_true(chute.can_interact(player))
	assert_string_contains(chute.prompt_text(player), "lumber yard")
	chute.interact(player)
	assert_eq(player.carried_wood, 1)
	assert_eq(town.sim.hub_planks, 0)
	player.drop_log()

	player.pick_up_stone()
	assert_string_contains(chute.prompt_text(player), "stone")
	chute.interact(player)
	assert_eq(player.carried_stone, 1)
	assert_eq(town.sim.hub_stone, 0, "Raw stone is not a spendable path")
	player.drop_stone()

	player.pick_up_plank()
	assert_eq(chute.prompt_text(player), "[Click / E] Deposit plank")
	chute.interact(player)
	assert_false(player.is_carrying())
	assert_eq(town.sim.hub_planks, 1)
	assert_true(town.sim.planks_unlocked)


func test_live_sawyer_walks_to_the_station_and_saws_planks() -> void:
	var main: Node3D = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	var town: Town = main.get_node("Town") as Town
	(main.get_node("Player") as Player).set_physics_process(false)
	var lumberhouse: Lumberhouse = town.spawn_finished_building(
		BuildingRecipe.LUMBER_YARD, LUMBER_YARD_POSITION) as Lumberhouse
	assert_not_null(lumberhouse)
	assert_true(town.sim.has_drop_off)
	town.sim.add_pile_wood(2)
	assert_eq(town.sim.try_assign_sawyer(), HubEconomy.AssignStatus.ASSIGNED)
	Engine.time_scale = 8.0
	await wait_until(func() -> bool: return town.sim.yard_planks >= 2, 90.0)
	assert_eq(town.sim.yard_planks, 2, "The starting lumberjack reached the saw and sawed a log")
	var lumberjack: PeasantWorker = town.get_node("Lumberjack") as PeasantWorker
	assert_lt(lumberjack.global_position.distance_to(lumberhouse.station_position()), 0.6)
	assert_eq(town.sim.hub_planks, 0)

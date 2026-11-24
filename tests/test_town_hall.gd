extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")

var main: Node3D
var town: Town
var player: Player
var chute: DepositChute
var button: SpawnWorkerButton
var lever: AutopilotLever
var board: StockBoard


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	town = main.get_node("Town") as Town
	player = main.get_node("Player") as Player
	chute = town.hall.get_node("Console/Chute") as DepositChute
	button = town.hall.get_node("Console/SpawnButton") as SpawnWorkerButton
	lever = town.hall.get_node("Console/AutopilotLever") as AutopilotLever
	board = town.hall.get_node("Console/StockBoard") as StockBoard
	player.set_physics_process(false)
	town.set_physics_process(false)


func after_each() -> void:
	Engine.time_scale = 1.0


func test_chute_moves_a_pile_log_to_spendable_wood_through_player_interaction() -> void:
	assert_false(chute.can_interact(player))
	chute.interact(player)
	assert_eq(town.sim.hub_wood, 0)

	town.sim.add_pile_wood(1)
	var pile: DropOff = town.get_node("DropOff") as DropOff
	pile.interact(player)
	assert_eq(town.sim.pile_wood, 0)
	assert_eq(town.sim.hub_wood, 0)
	player.global_position = chute.global_position + Vector3(0.0, -1.23, 0.8)
	player.interactor.update_target(player, null)
	assert_eq(player.interactor.current_target, chute)
	assert_eq(player.current_prompt_text(), "[E] Deposit logs")
	player.try_interact()

	assert_false(player.is_carrying())
	assert_eq(town.sim.hub_wood, 1)
	assert_eq(town.sim.pile_wood, 0)
	assert_eq(pile.stack.get_child_count(), 0)
	assert_eq((main.get_node("Hud/WoodCounter") as Label).text, "Wood: 1")
	assert_eq((board.get_node("Totals") as Label3D).text, "Wood 1    Workers 1/4")
	assert_true((chute.get_node("DepositDust") as CPUParticles3D).emitting)
	assert_true((chute.get_node("Thunk") as AudioStreamPlayer3D).playing)


func test_console_controls_are_available_to_the_camera_centre_ray() -> void:
	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	await wait_physics_frames(2)
	for control: Node3D in [chute, button, lever, board]:
		assert_true(control.is_in_group(Interactable.GROUP))
		assert_true(Interactable.supports(control))
		var target: Vector3 = Interactable.position_of(control)
		player.global_position = Vector3(target.x, 2.2, 2.4)
		# Leave the stand point closer to the button while targeting the board.
		if control == board:
			assert_lt(player.global_position.distance_to(Interactable.position_of(button)),
				player.global_position.distance_to(target))
		camera.look_at_from_position(target + Vector3(0.0, 0.0, 3.0), target)
		if control == chute:
			player.pick_up_log()
		player.interactor.update_target(player, camera)
		assert_eq(player.interactor.current_target, control)
		if control == chute:
			player.drop_log()
	assert_false(main.has_node("Hud/Crosshair"))
	player.try_interact()
	assert_eq((board.get_node("Totals") as Label3D).modulate, Color.WHITE)
	assert_eq((board.get_node("Locked") as Label3D).text, "Iron 0   Gold 0   Food 0  ·  Locked")


func test_spawn_button_charges_only_success_and_binds_each_paid_worker() -> void:
	var cost: int = HubEconomy.SPAWN_WORKER_WOOD_COST
	var lumberjack: PeasantWorker = town.get_node("Lumberjack") as PeasantWorker
	assert_eq(lumberjack.agent, town.sim.workers[0])
	_assert_job(lumberjack.agent, HubWorkerJob.Zone.INSIDE, HubWorkerJob.Role.CHOPPER)
	assert_true(town.sim.can_haul(lumberjack.agent))
	assert_eq(town.sim.hub_wood, 0)

	player.try_draw_sword()
	for frame: int in 60:
		player.visual.sword.update(1.0 / 60.0)
	assert_true(player.is_sword_drawn)
	town.sim.add_pile_wood(cost)
	button.interact(player)
	assert_eq(town.sim.workers.size(), 1)
	assert_eq(town.sim.hub_wood, 0)
	assert_eq(town.sim.pile_wood, cost)
	assert_false(town.has_node("Worker2"))
	assert_true((button.get_node("RejectSound") as AudioStreamPlayer3D).playing)

	town.sim.deposit_at_hub(cost * 4)
	for slot: int in range(2, 5):
		button.interact(player)
		var worker: PeasantWorker = town.get_node("Worker%d" % slot) as PeasantWorker
		assert_eq(worker.agent, town.sim.workers[slot - 1])
		assert_eq(worker.global_position, town.hall.worker_spawn.global_position)
		assert_true(town.perimeter.is_inside_perimeter(worker.global_position))
		_assert_job(worker.agent,
			HubWorkerJob.Zone.INSIDE if slot == 2 else HubWorkerJob.Zone.OUTSIDE,
			HubWorkerJob.Role.CHOPPER if slot == 3 else HubWorkerJob.Role.CARRIER)
		assert_eq(town.sim.hub_wood, cost * (5 - slot))
		assert_true((button.get_node("PressSound") as AudioStreamPlayer3D).playing)
		assert_eq((board.get_node("Totals") as Label3D).text,
			"Wood %d    Workers %d/4" % [town.sim.hub_wood, slot])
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
	assert_eq(town.sim.hub_wood, cost)
	assert_eq(cap.material_override, button.reject_material, "A failed press flashes red")
	assert_true((button.get_node("RejectSound") as AudioStreamPlayer3D).playing)


func test_autopilot_lever_updates_the_live_destination_and_tracks_external_changes() -> void:
	var worker: WorkerAgent = town.sim.workers[0]
	var pile: DropOff = town.get_node("DropOff") as DropOff
	assert_false(town.sim.autopilot)
	assert_eq(town.sim.carrier_destination(worker), pile.global_position)
	assert_eq(lever.prompt_text(player), "[E] Autopilot on")

	player.interactor.current_target = lever
	player.try_interact()
	assert_true(town.sim.autopilot)
	assert_eq(town.sim.carrier_destination(worker), town.hall.delivery_position())
	assert_eq(lever.prompt_text(player), "[E] Autopilot off")
	assert_eq((board.get_node("Autopilot") as Label3D).text, "Autopilot ON")
	await wait_seconds(0.25)
	assert_almost_eq((lever.get_node("Handle") as Node3D).rotation_degrees.z, 35.0, 0.1)

	town.sim.set_autopilot(false)
	assert_eq(town.sim.carrier_destination(worker), pile.global_position)
	assert_eq((board.get_node("Autopilot") as Label3D).text, "Autopilot OFF")
	await wait_seconds(0.25)
	assert_almost_eq((lever.get_node("Handle") as Node3D).rotation_degrees.z, -35.0, 0.1)


func test_spawned_carriers_deliver_from_both_zones_in_the_live_scene() -> void:
	Engine.time_scale = 8.0
	town.sim.deposit_at_hub(3 * HubEconomy.SPAWN_WORKER_WOOD_COST)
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
	assert_eq(town.sim.hub_wood, 0)

	lever.interact(player)
	var pile_before: int = town.sim.pile_wood
	var inside_before: int = inside_deliveries.size()
	var outside_before: int = outside_deliveries.size()
	await wait_until(func() -> bool:
		return inside_deliveries.size() > inside_before and outside_deliveries.size() > outside_before, 95.0)
	assert_gt(inside_deliveries.size(), inside_before, "The inside carrier reached the chute")
	assert_gt(outside_deliveries.size(), outside_before, "The outside carrier reached the chute")
	assert_eq(town.sim.pile_wood, pile_before)
	assert_gte(town.sim.hub_wood, 2)


func _assert_job(worker: WorkerAgent, zone: HubWorkerJob.Zone, role: HubWorkerJob.Role) -> void:
	var job: HubWorkerJob = town.sim.worker_job(worker)
	assert_eq(job.zone, zone)
	assert_eq(job.role, role)

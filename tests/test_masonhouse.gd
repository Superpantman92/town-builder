extends GutTest
## #49: the masonhouse cuts raw stone into slabs, worker-operated. Stonemasons
## are their own trade (cap 2), mine inside rocks into the input pile, and only
## slabs delivered to the hub are spendable.

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const MASONHOUSE_SCENE: PackedScene = preload("res://scenes/props/masonhouse.tscn")
## A valid inside spot near the inside rock at (11, -10), clear of trees, hall, and gate lane.
const MASONHOUSE_SPOT: Vector3 = Vector3(10.0, 2.2, -5.0)

const INPUT: Vector3 = Vector3(-3.0, 0.0, 0.0)
const BENCH: Vector3 = Vector3(-1.0, 0.0, 0.0)
const OUTPUT: Vector3 = Vector3(0.0, 0.0, 0.0)
const CHUTE: Vector3 = Vector3(4.0, 0.0, 1.0)
const INSIDE_ROCK: Vector3 = Vector3(-6.0, 0.0, -2.0)
const OUTSIDE_ROCK: Vector3 = Vector3(-1.0, 0.0, 9.0)

var hub: HubEconomy


func before_each() -> void:
	hub = HubEconomy.new()
	hub.set_yard(func(point: Vector3) -> bool: return point.z < 5.0, Vector3(0, 0, 4), Vector3(0, 0, 6))
	hub.has_masonhouse = true
	hub.mason_input_position = INPUT
	hub.mason_cut_position = BENCH
	hub.mason_output_position = OUTPUT
	hub.hub_position = CHUTE


func after_each() -> void:
	Engine.time_scale = 1.0


func _hire_mason(at: Vector3 = INPUT) -> WorkerAgent:
	hub.deposit_planks_at_hub(hub.spawn_mason_plank_cost)
	var result: HubEconomy.SpawnResult = hub.try_spawn_mason(at)
	assert_eq(result.status, HubEconomy.SpawnStatus.SUCCESS)
	return result.worker


## Teleports walking workers to their next waypoint, then ticks the sim.
func _run(seconds: float, step: float = 0.25) -> void:
	var elapsed: float = 0.0
	while elapsed < seconds:
		for mason: WorkerAgent in hub.masons:
			if mason.is_walking():
				mason.position = mason.current_waypoint()
		hub.advance(step)
		elapsed += step


func _walk_to_end(worker: WorkerAgent) -> void:
	for step: int in 10:
		if not worker.is_walking():
			return
		worker.position = worker.current_waypoint()
		hub.advance(0.0)
	fail_test("The worker did not finish walking")


func _seat_cutter(mason: WorkerAgent) -> void:
	assert_eq(hub.try_assign_cutter(), HubEconomy.AssignStatus.ASSIGNED)
	hub.advance(0.0)
	assert_eq(mason.task, WorkerAgent.Task.WALK_TO_STATION)
	assert_eq(mason.remaining_route()[-1], BENCH)
	_walk_to_end(mason)
	assert_eq(mason.task, WorkerAgent.Task.SAW)


# --- Construction -----------------------------------------------------------

func test_masonhouse_is_built_on_the_board_for_planks_only_and_rejected_when_short() -> void:
	var main: Node3D = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	var town: Town = main.get_node("Town") as Town
	town.progress.unlock_all()
	(main.get_node("Player") as Player).set_physics_process(false)
	town.set_physics_process(false)
	var recipe: BuildingRecipe = town.catalog.find(BuildingRecipe.MASONHOUSE)
	assert_not_null(recipe, "The hall build board offers a masonhouse")
	assert_true(recipe.is_available())
	assert_eq(recipe.plank_cost, 15)
	assert_eq(recipe.slab_cost, 0, "Slabs come from this building")
	assert_null(town.masonhouse(), "Not pre-placed")
	assert_eq(town.placement_problem(recipe, MASONHOUSE_SPOT, 0.0), "")

	town.sim.deposit_planks_at_hub(14)
	assert_eq(town.build_status(recipe), Town.BuildStatus.CANNOT_AFFORD)
	assert_eq(town.try_place_building(recipe, MASONHOUSE_SPOT, 0.0), Town.PlaceStatus.NOT_ALLOWED)
	assert_eq(town.sim.hub_planks, 14, "Nothing spent when the player cannot pay")
	assert_true(town.sites.is_empty())

	town.sim.deposit_planks_at_hub(1)
	assert_eq(town.try_place_building(recipe, MASONHOUSE_SPOT, 0.0), Town.PlaceStatus.PLACED)
	assert_eq(town.sim.hub_planks, 0)
	var site: ConstructionSite = town.sites[0]
	assert_eq(site.record.stage, ConstructionSiteRecord.Stage.FOUNDATION)
	for step: int in 100:
		if town.masonhouse() != null:
			break
		site.record.add_work(1.0)
	var masonhouse: Masonhouse = town.masonhouse()
	assert_not_null(masonhouse, "The shared construction stages finish as the masonhouse")
	assert_eq(masonhouse.name, "Masonhouse")
	assert_true(town.sim.has_masonhouse)
	assert_true(town.sim.is_inside_yard(masonhouse.global_position))
	assert_eq(town.sim.mason_input_position, masonhouse.delivery_position())
	assert_eq(town.build_status(recipe), Town.BuildStatus.ALREADY_BUILT)
	var detour: Array[Vector3] = masonhouse.worker_detour(
		masonhouse.to_global(Vector3(0, 0, -3)), masonhouse.to_global(Vector3(0, 0, 3)))
	assert_false(detour.is_empty(), "Workers path around the solid footprint")


func test_masonhouse_scene_reads_as_a_gatehouse_with_bench_pile_and_rack() -> void:
	var masonhouse: Masonhouse = MASONHOUSE_SCENE.instantiate() as Masonhouse
	add_child_autofree(masonhouse)
	var gatehouse: Node3D = masonhouse.get_node("Gatehouse")
	for part: String in ["PierLeft", "PierRight", "Arch", "MerlonFront0", "Tower", "TowerRoof"]:
		assert_not_null(gatehouse.get_node_or_null(part), "Gatehouse has %s" % part)
	assert_not_null(masonhouse.get_node_or_null("CuttingBench/StationPoint"))
	assert_eq(masonhouse.capacity, 30)
	assert_eq(masonhouse.output_capacity, 30)
	assert_eq(masonhouse.cut_seconds, 4.0)

	var economy: HubEconomy = HubEconomy.new()
	masonhouse.bind(economy)
	assert_true(economy.has_masonhouse)
	economy.add_mason_input(30)
	assert_true(masonhouse.full_sign.visible, "FULL on the stone pile at cap")
	assert_gt(masonhouse.stack.get_child_count(), 0)
	economy.add_mason_output(30)
	assert_true(masonhouse.slab_rack.full_sign.visible, "FULL on the slab rack at cap")
	assert_gt(masonhouse.slab_rack.stack.get_child_count(), 0)
	economy.try_take_mason_output(30)
	assert_false(masonhouse.slab_rack.full_sign.visible)
	assert_eq(masonhouse.slab_rack.stack.get_child_count(), 0)


# --- Staffing ---------------------------------------------------------------

func test_spawn_mason_costs_planks_and_has_its_own_cap_of_two() -> void:
	assert_eq(hub.spawn_mason_plank_cost, 10)
	assert_eq(hub.try_spawn_mason(INPUT).status, HubEconomy.SpawnStatus.NOT_ENOUGH_PLANKS)
	hub.add_mason_input(20)
	hub.deposit_slabs_at_hub(20)
	assert_eq(hub.try_spawn_mason(INPUT).status, HubEconomy.SpawnStatus.NOT_ENOUGH_PLANKS,
		"Raw stone and slabs never pay for a mason")
	assert_true(hub.masons.is_empty())

	hub.deposit_planks_at_hub(35)
	var first: HubEconomy.SpawnResult = hub.try_spawn_mason(INPUT)
	var second: HubEconomy.SpawnResult = hub.try_spawn_mason(INPUT)
	assert_eq(first.status, HubEconomy.SpawnStatus.SUCCESS)
	assert_eq(second.status, HubEconomy.SpawnStatus.SUCCESS)
	assert_eq(hub.hub_planks, 15)
	assert_eq(hub.try_spawn_mason(INPUT).status, HubEconomy.SpawnStatus.AT_CAP)
	assert_eq(hub.hub_planks, 15, "A rejected hire spends nothing")
	assert_eq(hub.masons.size(), HubEconomy.MAX_MASONS)
	assert_true(first.worker.is_mason())
	assert_ne(first.worker.id, second.worker.id)
	assert_true(hub.workers.is_empty(), "Masons never take a lumber slot")
	assert_eq(hub.board_snapshot().worker_display, "0/4")
	assert_eq(hub.board_snapshot().mason_display, "2/2")

	hub.deposit_planks_at_hub(40)
	for slot: int in TownSim.MAX_WORKERS:
		assert_eq(hub.try_spawn_worker(INPUT).status, HubEconomy.SpawnStatus.SUCCESS)
	assert_eq(hub.try_spawn_worker(INPUT).status, HubEconomy.SpawnStatus.AT_CAP,
		"Lumber keeps its own cap of 4")


func test_custom_mason_cost_is_used() -> void:
	hub.spawn_mason_plank_cost = 3
	hub.deposit_planks_at_hub(3)
	assert_eq(hub.try_spawn_mason(INPUT).status, HubEconomy.SpawnStatus.SUCCESS)
	assert_eq(hub.hub_planks, 0)


func test_masons_accrue_tax_like_workers() -> void:
	hub.tax_rate = 1.0
	_hire_mason()
	hub.advance(2.0)
	assert_eq(hub.tax_pot, 2)


# --- Cutting ----------------------------------------------------------------

func test_no_slabs_without_an_assigned_mason_at_the_bench() -> void:
	hub.add_mason_input(3)
	assert_false(hub.work_cutter(10.0))
	hub.advance(10.0)
	assert_eq(hub.mason_output, 0)
	assert_eq(hub.try_assign_cutter(), HubEconomy.AssignStatus.NO_FREE_WORKER,
		"Assigning rejects with no mason")
	hub.has_masonhouse = false
	assert_eq(hub.try_assign_cutter(), HubEconomy.AssignStatus.NO_YARD)


func test_assigned_mason_cuts_one_chunk_into_one_slab_over_four_seconds() -> void:
	var mason: WorkerAgent = _hire_mason(BENCH + Vector3(0, 0, 3))
	hub.add_mason_input(3)
	_seat_cutter(mason)
	assert_eq(hub.mason_output, 0, "Nothing is cut while walking to the bench")
	hub.advance(3.9)
	assert_eq(hub.mason_output, 0)
	hub.advance(0.1)
	assert_eq(hub.mason_output, 1)
	assert_eq(hub.mason_input, 2)
	assert_true(mason.is_sawing())
	hub.advance(4.0)
	assert_eq(hub.mason_output, 2)
	assert_eq(hub.hub_slabs, 0, "Slabs on the rack are not spendable")

	assert_eq(hub.toggle_cutter(), HubEconomy.AssignStatus.RELEASED)
	assert_null(hub.cutter)
	assert_ne(mason.task, WorkerAgent.Task.SAW)
	hub.advance(4.0)
	assert_eq(hub.mason_output, 2, "Unassigning stops the bench")


func test_exported_rate_drives_the_bench() -> void:
	hub.masonhouse.inputs_per_batch = 2
	hub.masonhouse.outputs_per_batch = 3
	hub.masonhouse.batch_seconds = 1.0
	var mason: WorkerAgent = _hire_mason(BENCH + Vector3(0, 0, 3))
	hub.add_mason_input(4)
	_seat_cutter(mason)
	hub.advance(1.0)
	assert_eq(hub.mason_input, 2)
	assert_eq(hub.mason_output, 3)


func test_full_output_pauses_the_bench_and_full_input_pauses_miners() -> void:
	hub.masonhouse.output_capacity = 1
	var mason: WorkerAgent = _hire_mason(BENCH + Vector3(0, 0, 3))
	var second: WorkerAgent = _hire_mason(INSIDE_ROCK + Vector3(0, 0, 2))
	hub.add_rock(INSIDE_ROCK)
	hub.add_mason_input(hub.masonhouse.input_capacity)
	assert_true(hub.mason_input_full)
	assert_eq(hub.try_assign_cutter(), HubEconomy.AssignStatus.ASSIGNED)
	assert_eq(hub.cutter, mason, "The idle first mason takes the bench")
	_walk_to_end(mason)
	hub.advance(0.0)
	_walk_to_end(mason)
	assert_null(hub.claim_nearest_rock(second), "No new rock while the input pile is full")
	assert_eq(second.task, WorkerAgent.Task.IDLE)
	hub.advance(4.0)
	assert_eq(hub.mason_output, 1)
	assert_true(hub.mason_output_full)
	var progress: float = hub.masonhouse.progress
	hub.advance(8.0)
	assert_eq(hub.mason_output, 1, "A full slab rack pauses the bench")
	assert_eq(hub.masonhouse.progress, progress)
	assert_false(mason.is_sawing())
	assert_eq(mason.task, WorkerAgent.Task.SAW, "A dedicated cutter waits at the bench")


func test_empty_input_pauses_the_bench() -> void:
	var mason: WorkerAgent = _hire_mason(BENCH + Vector3(0, 0, 3))
	var second: WorkerAgent = _hire_mason(BENCH + Vector3(0, 0, 3))
	assert_eq(hub.try_assign_cutter(), HubEconomy.AssignStatus.ASSIGNED)
	hub.advance(0.0)
	_walk_to_end(hub.cutter)
	assert_eq(hub.cutter.task, WorkerAgent.Task.SAW)
	hub.advance(10.0)
	assert_eq(hub.mason_output, 0)
	assert_eq(hub.masonhouse.progress, 0.0)
	assert_true(mason == hub.cutter or second == hub.cutter)


# --- Mining and routing -----------------------------------------------------

func test_masons_mine_inside_rocks_only_and_deliver_chunks_to_the_input() -> void:
	var outside: RockRecord = hub.add_rock(OUTSIDE_ROCK)
	var mason: WorkerAgent = _hire_mason(Vector3(-1.0, 0.0, 3.0))
	hub.advance(0.5)
	assert_eq(mason.task, WorkerAgent.Task.IDLE, "Outside rocks are never claimed")
	assert_eq(outside.claimed_by, RockRecord.UNCLAIMED)

	var inside: RockRecord = hub.add_rock(INSIDE_ROCK)
	hub.autopilot = true
	hub.advance(0.0)
	assert_eq(mason.task, WorkerAgent.Task.WALK_TO_ROCK)
	assert_eq(mason.target_rock, inside)
	for point: Vector3 in mason.remaining_route():
		assert_true(hub.is_inside_yard(point), "Masons stay inside the walls")
	_walk_to_end(mason)
	assert_eq(mason.task, WorkerAgent.Task.MINE)
	assert_true(mason.is_mining())
	hub.advance(mason.mine_seconds)
	assert_eq(inside.chunks_remaining, inside.chunk_yield - 1, "A strike cycle cracks a chunk off")
	assert_eq(mason.carried_stone, 1)
	assert_eq(mason.task, WorkerAgent.Task.WALK_TO_DROP_OFF)
	assert_eq(mason.remaining_route()[-1], INPUT, "Chunks go to the input even with autopilot on")
	_walk_to_end(mason)
	hub.advance(mason.deposit_seconds)
	assert_eq(hub.mason_input, 1)
	assert_eq(mason.carried_stone, 0)
	assert_eq(hub.hub_stone, 0)
	assert_eq(hub.hub_slabs, 0)


func test_mined_rocks_deplete_and_respawn() -> void:
	var rock: RockRecord = hub.add_rock(INSIDE_ROCK, 2, 60.0)
	_hire_mason(INSIDE_ROCK + Vector3(0, 0, 2))
	_run(30.0)
	assert_eq(hub.mason_input, 2, "Both chunks reached the pile")
	assert_true(rock.is_depleted)
	hub.advance(rock.respawn_seconds)
	assert_false(rock.is_depleted, "The rock respawns after its timer")
	assert_eq(rock.chunks_remaining, 2)


func test_a_solo_mason_both_gathers_and_cuts() -> void:
	hub.add_rock(INSIDE_ROCK, 12, 5.0)
	_hire_mason(INSIDE_ROCK + Vector3(0, 0, 2))
	assert_eq(hub.try_assign_cutter(), HubEconomy.AssignStatus.ASSIGNED)
	_run(120.0)
	assert_gt(hub.mason_output, 1, "The only mason mined chunks and cut them into slabs")
	assert_eq(hub.hub_slabs, 0, "Autopilot off: slabs stay on the rack")


func test_two_masons_split_the_bench_and_the_rock() -> void:
	hub.add_rock(INSIDE_ROCK, 12, 5.0)
	var first: WorkerAgent = _hire_mason(BENCH + Vector3(0, 0, 2))
	var second: WorkerAgent = _hire_mason(INSIDE_ROCK + Vector3(0, 0, 2))
	assert_eq(hub.try_assign_cutter(), HubEconomy.AssignStatus.ASSIGNED)
	assert_eq(hub.cutter, first)
	_run(60.0)
	assert_eq(first.task, WorkerAgent.Task.SAW, "The cutter stays at the bench")
	assert_eq(first.carried_stone, 0, "The cutter never mines while a partner gathers")
	assert_gt(hub.mason_output, 1)
	assert_ne(second.task, WorkerAgent.Task.SAW)


# --- Output handling --------------------------------------------------------

func test_autopilot_off_leaves_slabs_on_the_rack_and_on_hauls_them_to_the_hall() -> void:
	var mason: WorkerAgent = _hire_mason(OUTPUT)
	hub.add_mason_output(3)
	hub.advance(1.0)
	assert_eq(hub.mason_output, 3, "Autopilot off: nobody hauls slabs")
	assert_eq(hub.hub_slabs, 0)
	assert_false(hub.slabs_unlocked)

	hub.autopilot = true
	hub.advance(0.0)
	assert_eq(mason.task, WorkerAgent.Task.FETCH_SLABS)
	mason.position = mason.current_waypoint()
	hub.advance(0.0)
	assert_eq(mason.carried_slabs, HubEconomy.SLABS_PER_CARRIER_TRIP)
	assert_eq(mason.remaining_route()[-1], CHUTE)
	_walk_to_end(mason)
	hub.advance(mason.deposit_seconds)
	assert_eq(hub.hub_slabs, 2, "Only hub-delivered slabs are spendable")
	assert_true(hub.slabs_unlocked)
	assert_true(hub.board_snapshot().slabs.unlocked)
	assert_eq(hub.mason_output, 1)


func test_board_reports_masons_slabs_and_masonhouse_stocks() -> void:
	watch_signals(hub)
	_hire_mason()
	assert_signal_emitted(hub, "board_changed")
	assert_signal_emitted_with_parameters(hub, "masons_changed", [1])
	hub.add_mason_input(4)
	hub.add_mason_output(2)
	hub.deposit_slabs_at_hub(5)
	var snapshot: HubStockSnapshot = hub.board_snapshot()
	assert_eq(snapshot.mason_display, "1/2")
	assert_eq(snapshot.worker_display, "0/4")
	assert_eq(snapshot.slabs.value, 5)
	assert_eq(StockBoard.masonry_text(snapshot), "Slabs 5\nMasons 1/2")
	assert_eq(snapshot.mason_input, 4)
	assert_eq(snapshot.mason_output, 2)


# --- Live scene -------------------------------------------------------------

func test_live_masonhouse_spawn_button_lever_chute_and_player_flow() -> void:
	var main: Node3D = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	var town: Town = main.get_node("Town") as Town
	town.progress.unlock_all()
	var player: Player = main.get_node("Player") as Player
	player.set_physics_process(false)
	town.set_physics_process(false)
	assert_eq(town.sim.rocks.size(), 5, "Main hands every mineable rock to the sim")
	var masonhouse: Masonhouse = town.spawn_finished_building(
		BuildingRecipe.MASONHOUSE, MASONHOUSE_SPOT) as Masonhouse
	assert_not_null(masonhouse)
	var button: SpawnWorkerButton = masonhouse.spawn_button
	assert_eq(button.prompt_text(player), "[Click / E] Spawn mason (10 planks)")
	assert_eq(masonhouse.cutter_lever.prompt_text(player), "[Click / E] Assign cutter (no mason - hire one)")
	masonhouse.cutter_lever.interact(player)
	assert_null(town.sim.cutter, "The lever rejects with no mason")

	button.interact(player)
	assert_true(town.sim.masons.is_empty(), "Rejected: not enough planks")
	town.sim.deposit_planks_at_hub(10)
	button.interact(player)
	assert_eq(town.sim.masons.size(), 1)
	assert_eq(town.sim.workers.size(), 1, "The starting lumberjack keeps the only lumber slot")
	var mason_view: PeasantWorker = town.get_node_or_null("Mason1") as PeasantWorker
	assert_not_null(mason_view)
	assert_true(mason_view.agent.is_mason())
	assert_lt(mason_view.global_position.distance_to(masonhouse.spawn_position()), 0.1)

	masonhouse.cutter_lever.interact(player)
	assert_eq(town.sim.cutter, mason_view.agent)

	# The player delivers raw stone to the input; the chute refuses it.
	var chute: DepositChute = town.hall.get_node("Console/Chute") as DepositChute
	player.pick_up_stone()
	chute.interact(player)
	assert_eq(player.carried_stone, 1, "The chute rejects raw stone")
	assert_string_contains(chute.prompt_text(player), "masonhouse")
	assert_true(masonhouse.can_interact(player))
	masonhouse.interact(player)
	assert_eq(town.sim.mason_input, 1)
	assert_false(player.is_carrying())

	# A slab from the rack is spendable only once it reaches the chute.
	town.sim.add_mason_output(1)
	masonhouse.slab_rack.interact(player)
	assert_eq(player.carried_slabs, 1)
	assert_eq(town.sim.hub_slabs, 0)
	assert_eq(chute.prompt_text(player), "[Click / E] Deposit slab")
	chute.interact(player)
	assert_false(player.is_carrying())
	assert_eq(town.sim.hub_slabs, 1)
	assert_true(town.sim.slabs_unlocked)
	var board: Label3D = town.hall.get_node("Console/StockBoard/Masonry") as Label3D
	assert_string_contains(board.text, "Slabs 1")
	assert_string_contains(board.text, "Masons 1/2")


func test_mason_mining_cracks_and_depletes_the_live_rock() -> void:
	var main: Node3D = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	var town: Town = main.get_node("Town") as Town
	var rock: MineableRock = null
	for child: Node in main.get_children():
		if child is MineableRock and town.sim.is_inside_yard((child as Node3D).global_position):
			rock = child as MineableRock
			break
	assert_not_null(rock, "There is an inside mineable rock")
	assert_true(rock.sim_driven)
	for chunk: int in rock.chunk_yield:
		rock.record.take_chunk()
	assert_true(rock.is_depleted)
	assert_false(rock.can_interact(main.get_node("Player")))
	assert_almost_eq(rock.rock_mesh.scale.x, MineableRock.DEPLETED_SCALE, 0.001)
	town.sim.advance(rock.respawn_seconds)
	assert_false(rock.is_depleted, "The hub sim drives the respawn")
	assert_almost_eq(rock.rock_mesh.scale.x, 1.0, 0.001)


func test_live_mason_walks_mines_and_cuts_inside_the_walls() -> void:
	var main: Node3D = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	var town: Town = main.get_node("Town") as Town
	town.progress.unlock_all()
	(main.get_node("Player") as Player).set_physics_process(false)
	town.spawn_finished_building(BuildingRecipe.MASONHOUSE, MASONHOUSE_SPOT)
	town.sim.deposit_planks_at_hub(10)
	assert_eq(town._try_spawn_mason(), HubEconomy.SpawnStatus.SUCCESS)
	var mason: WorkerAgent = town.sim.masons[0]
	Engine.time_scale = 8.0
	await wait_until(func() -> bool: return town.sim.mason_input >= 1, 90.0)
	assert_eq(town.sim.mason_input, 1, "The mason mined an inside rock and stocked the pile")
	assert_true(town.sim.is_inside_yard(mason.position))
	assert_eq(town.sim.try_assign_cutter(), HubEconomy.AssignStatus.ASSIGNED)
	await wait_until(func() -> bool: return town.sim.mason_output >= 1, 90.0)
	assert_gt(town.sim.mason_output, 0, "The solo mason cut a slab at the bench")

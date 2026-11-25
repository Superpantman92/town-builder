class_name HubWorkerJob
extends RefCounted
## Applies a hub worker's role and zone using the existing agent tasks and routes.
##
## This base job is the lumber trade. Other trades (`MasonWorkerJob`, #49)
## extend it and override `advance()`, reusing the shared construction,
## delivery, and finish helpers so every worker shares one agent class.

enum Zone { INSIDE, OUTSIDE }
enum Role { CHOPPER, CARRIER }

const KNOCKDOWN_SECONDS: float = 20.0

var zone: Zone
var role: Role
var trade: WorkerAgent.Trade = WorkerAgent.Trade.LUMBER
var _delivery_position: Vector3
var _site: ConstructionSiteRecord


func _init(work_zone: Zone, work_role: Role) -> void:
	zone = work_zone
	role = work_role


func claim_nearest_tree(sim: TownSim, worker: WorkerAgent) -> TreeRecord:
	if role != Role.CHOPPER:
		return null
	var nearest: TreeRecord = null
	var nearest_distance: float = INF
	var available: int = 0
	var recovering_or_claimed: bool = false
	for tree: TreeRecord in sim.trees:
		if not _in_zone(sim, tree):
			continue
		if not tree.is_available():
			recovering_or_claimed = true
			continue
		available += 1
		var distance: float = worker.position.distance_squared_to(tree.position)
		if distance < nearest_distance:
			nearest = tree
			nearest_distance = distance
	# Keep the last available inside tree until the yard supply recovers.
	if zone == Zone.INSIDE and recovering_or_claimed and available <= 1:
		return null
	if nearest != null:
		nearest.claimed_by = worker.id
	return nearest


func advance(sim: HubEconomy, worker: WorkerAgent, delta: float) -> void:
	if zone == Zone.OUTSIDE and _advance_raid_response(sim, worker, delta):
		return
	if worker == sim.sawyer and _can_leave_for_station(sim, worker):
		_advance_sawing(sim, worker, delta)
		return
	if sim.refinery != null and worker == sim.refinery.operator and _can_leave_for_station(sim, worker):
		_advance_smelting(sim, worker)
		return
	if worker.task == WorkerAgent.Task.WALK_TO_STATION or worker.task == WorkerAgent.Task.SAW:
		worker.saw_active = false
		worker._set_task(WorkerAgent.Task.IDLE)
	var can_haul: bool = sim.can_haul(worker)
	# Raw logs only ever go to the input pile, so a full pile blocks log hauling.
	var storage_blocks_hauling: bool = sim.pile_full and worker.carried_planks == 0
	match worker.task:
		WorkerAgent.Task.WALK_TO_SITE, WorkerAgent.Task.BUILD:
			_advance_building(sim, worker, delta)
			return
		WorkerAgent.Task.IDLE:
			# A load left in hand (for example after leaving the saw) is delivered first.
			if worker.carried_wood > 0 or worker.carried_planks > 0:
				_start_delivery(sim, worker, sim.carrier_destination(worker))
				return
			# A paid site outranks chopping and hauling: idle hands go and build.
			if _start_building(sim, worker):
				return
			if can_haul and sim.autopilot and sim.yard_planks > 0:
				worker._start_route(sim, sim.output_position, sim.drop_off_reach)
				worker._set_task(WorkerAgent.Task.FETCH_PLANKS)
				return
			if can_haul and not sim.pile_full and _find_ground_logs(sim, worker):
				return
			if role == Role.CARRIER:
				return
		WorkerAgent.Task.FETCH_PLANKS:
			if not can_haul or not sim.autopilot or sim.yard_planks == 0:
				_finish_work(worker)
			elif worker._follow_route():
				worker.carried_planks = sim.try_take_yard_planks(HubEconomy.PLANKS_PER_CARRIER_TRIP)
				_start_delivery(sim, worker, sim.hub_position)
			return
		WorkerAgent.Task.WALK_TO_TREE:
			if sim.pile_full:
				_finish_work(worker)
				return
		WorkerAgent.Task.BUCK:
			if (not can_haul or storage_blocks_hauling) and worker.task_time + delta >= worker.buck_seconds:
				worker.target_tree.buck()
				_finish_work(worker)
				return
		WorkerAgent.Task.RETURN_FOR_LOGS:
			if not can_haul or storage_blocks_hauling:
				_finish_work(worker)
				return
		WorkerAgent.Task.PICK_UP_LOGS:
			if not can_haul or storage_blocks_hauling:
				_finish_work(worker)
			else:
				worker.task_time += delta
				if worker.task_time >= worker.pickup_seconds:
					_pick_up_logs(sim, worker)
			return
		WorkerAgent.Task.WALK_TO_DROP_OFF, WorkerAgent.Task.DEPOSIT:
			if not can_haul:
				worker._release_tree()
			var destination: Vector3 = sim.carrier_destination(worker)
			if destination != _delivery_position:
				_start_delivery(sim, worker, destination)
				return
			if worker.task == WorkerAgent.Task.DEPOSIT:
				if storage_blocks_hauling:
					worker._release_tree()
					return
				worker.task_time += delta
				if worker.task_time >= worker.deposit_seconds:
					_deposit(sim, worker)
				return
	worker.advance(sim, delta)


func _advance_raid_response(sim: HubEconomy, worker: WorkerAgent, delta: float) -> bool:
	match worker.task:
		WorkerAgent.Task.KNOCKED_DOWN:
			_site = null
			worker.task_time += delta
			if worker.task_time + 0.0000001 >= KNOCKDOWN_SECONDS:
				_return_to_hall(sim, worker)
			return true
		WorkerAgent.Task.RETURN_TO_HALL:
			if worker._follow_route():
				worker.health.restore_full()
				worker._set_task(WorkerAgent.Task.SHELTER if sim.recall_outside_workers else WorkerAgent.Task.IDLE)
			return true
		WorkerAgent.Task.SHELTER:
			if sim.recall_outside_workers:
				return true
			worker._set_task(WorkerAgent.Task.IDLE)
	if sim.recall_outside_workers:
		_return_to_hall(sim, worker)
		return true
	return false


func _return_to_hall(sim: HubEconomy, worker: WorkerAgent) -> void:
	_site = null
	worker._release_tree()
	worker.saw_active = false
	worker._start_route(sim, sim.hub_position, WorkerAgent.WAYPOINT_REACH)
	worker._set_task(WorkerAgent.Task.RETURN_TO_HALL)


func building_site() -> ConstructionSiteRecord:
	return _site


## An operator finishes a chop or a delivery in progress before changing jobs.
## If the yard is full, they keep the undelivered log in hand.
func _can_leave_for_station(sim: HubEconomy, worker: WorkerAgent) -> bool:
	if worker.carried_planks > 0:
		return false
	match worker.task:
		WorkerAgent.Task.CHOP, WorkerAgent.Task.FALL, WorkerAgent.Task.BUCK, \
				WorkerAgent.Task.PICK_UP_LOGS, WorkerAgent.Task.WALK_TO_DROP_OFF:
			return false
		WorkerAgent.Task.DEPOSIT:
			return sim.pile_full
	return true


func _advance_sawing(sim: HubEconomy, worker: WorkerAgent, delta: float) -> void:
	if worker.task != WorkerAgent.Task.WALK_TO_STATION and worker.task != WorkerAgent.Task.SAW:
		worker._release_tree()
		_site = null
		worker._start_route(sim, sim.saw_position, WorkerAgent.WAYPOINT_REACH)
		worker._set_task(WorkerAgent.Task.WALK_TO_STATION)
	if worker.task == WorkerAgent.Task.WALK_TO_STATION:
		if worker._follow_route():
			worker._set_task(WorkerAgent.Task.SAW)
		return
	worker.task_time += delta
	worker.saw_active = sim.work_saw(delta)
	# The station is beside the input rack: a log in hand goes in once there is room.
	if worker.carried_wood > 0 and not sim.pile_full:
		worker.carried_wood -= sim.add_pile_wood(worker.carried_wood)


func _advance_smelting(sim: HubEconomy, worker: WorkerAgent) -> void:
	if worker.task == WorkerAgent.Task.SMELT:
		return
	if worker.task != WorkerAgent.Task.WALK_TO_SMELTER:
		worker._release_tree()
		_site = null
		worker._start_route(sim, sim.refinery.work_position, WorkerAgent.WAYPOINT_REACH)
		worker._set_task(WorkerAgent.Task.WALK_TO_SMELTER)
	if worker._follow_route():
		worker._set_task(WorkerAgent.Task.SMELT)


func _start_building(sim: HubEconomy, worker: WorkerAgent) -> bool:
	var site: ConstructionSiteRecord = sim.site_needing_builders()
	if site == null:
		return false
	_site = site
	worker._start_route(sim, site.work_position, WorkerAgent.WAYPOINT_REACH)
	worker._set_task(WorkerAgent.Task.WALK_TO_SITE)
	return true


## Workers only add work while they stand at the site.
func _advance_building(sim: HubEconomy, worker: WorkerAgent, delta: float) -> void:
	if _site == null or not _site.accepts_work() or not sim.construction_sites.has(_site):
		_site = null
		_finish_work(worker)
		return
	worker.task_time += delta
	if worker.task == WorkerAgent.Task.WALK_TO_SITE:
		if worker._follow_route():
			worker._set_task(WorkerAgent.Task.BUILD)
		return
	_site.add_work(delta * sim.worker_build_rate)
	if not _site.accepts_work():
		_site = null
		_finish_work(worker)


func _find_ground_logs(sim: TownSim, worker: WorkerAgent) -> bool:
	var nearest: TreeRecord = null
	var nearest_distance: float = INF
	for tree: TreeRecord in sim.trees:
		if tree.ground_logs <= 0 or tree.claimed_by != TreeRecord.UNCLAIMED or not _in_zone(sim, tree):
			continue
		var distance: float = worker.position.distance_squared_to(tree.position)
		if distance < nearest_distance:
			nearest = tree
			nearest_distance = distance
	if nearest == null:
		return false
	nearest.claimed_by = worker.id
	worker.target_tree = nearest
	worker._route_to_work_site(sim)
	worker._set_task(WorkerAgent.Task.RETURN_FOR_LOGS)
	return true


func _pick_up_logs(sim: HubEconomy, worker: WorkerAgent) -> void:
	worker.carried_wood = worker.target_tree.take_logs(maxi(worker.carry_bundle_size, 1))
	if worker.carried_wood == 0:
		_finish_work(worker)
		return
	_start_delivery(sim, worker, sim.carrier_destination(worker))


func _start_delivery(sim: TownSim, worker: WorkerAgent, destination: Vector3, reach: float = -1.0) -> void:
	_delivery_position = destination
	worker._start_route(sim, destination, sim.drop_off_reach if reach < 0.0 else reach)
	worker._set_task(WorkerAgent.Task.WALK_TO_DROP_OFF)


func _deposit(sim: HubEconomy, worker: WorkerAgent) -> void:
	if worker.carried_planks > 0:
		var delivered: int = sim.deposit_planks_at_hub(worker.carried_planks)
		worker.carried_planks = 0
		worker.deposited.emit(delivered)
		_finish_work(worker)
		return
	var deposited: int = sim.apply_carrier_deposit(worker.carried_wood)
	worker.carried_wood -= deposited
	if deposited > 0:
		worker.deposited.emit(deposited)
	if worker.carried_wood > 0:
		worker._release_tree()
		return
	if not sim.pile_full and sim.can_haul(worker) \
			and worker.target_tree != null and worker.target_tree.ground_logs > 0:
		worker._route_to_work_site(sim)
		worker._set_task(WorkerAgent.Task.RETURN_FOR_LOGS)
	else:
		_finish_work(worker)


func _finish_work(worker: WorkerAgent) -> void:
	worker._release_tree()
	worker._release_rock()
	worker._set_task(WorkerAgent.Task.IDLE)


func _in_zone(sim: TownSim, tree: TreeRecord) -> bool:
	return sim.is_inside_yard(tree.position) == (zone == Zone.INSIDE)

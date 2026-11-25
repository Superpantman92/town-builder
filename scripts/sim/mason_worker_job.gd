class_name MasonWorkerJob
extends HubWorkerJob
## The stonemason trade (#49), behind the same job interface as lumber.
##
## Masons only work inside the walls. They mine inside `RockRecord`s, carry
## raw chunks to the masonhouse input pile (never the hall), cut slabs at the
## bench when assigned, and with autopilot on haul finished slabs to the hall.
##
## Roles follow the #63 sawyer pattern: the assigned cutter stays at the bench
## while another mason gathers. A cutter who is the only mason does both: it
## cuts while there is stone to cut and room for slabs, otherwise it hauls or
## mines, finishing the current cut or carry before switching.


func _init() -> void:
	super._init(Zone.INSIDE, Role.CHOPPER)
	trade = WorkerAgent.Trade.MASON


## Masons never chop trees.
func claim_nearest_tree(_sim: TownSim, _worker: WorkerAgent) -> TreeRecord:
	return null


## The nearest available inside rock, claimed for `worker`. Never an outside rock.
func claim_nearest_rock(sim: HubEconomy, worker: WorkerAgent) -> RockRecord:
	var nearest: RockRecord = null
	var nearest_distance: float = INF
	for rock: RockRecord in sim.rocks:
		if not rock.is_available() or not sim.is_inside_yard(rock.position):
			continue
		var distance: float = worker.position.distance_squared_to(rock.position)
		if distance < nearest_distance:
			nearest = rock
			nearest_distance = distance
	if nearest != null:
		nearest.claimed_by = worker.id
	return nearest


func advance(sim: HubEconomy, worker: WorkerAgent, delta: float) -> void:
	var is_cutter: bool = worker == sim.cutter
	match worker.task:
		WorkerAgent.Task.WALK_TO_SITE, WorkerAgent.Task.BUILD:
			_advance_building(sim, worker, delta)
		WorkerAgent.Task.WALK_TO_STATION, WorkerAgent.Task.SAW:
			if not is_cutter or not sim.has_masonhouse:
				worker.saw_active = false
				_finish_work(worker)
			else:
				_advance_cutting(sim, worker, delta)
		WorkerAgent.Task.WALK_TO_ROCK:
			if not _rock_is_workable(sim, worker):
				_finish_work(worker)
			elif worker._follow_route():
				worker._set_task(WorkerAgent.Task.MINE)
		WorkerAgent.Task.MINE:
			_advance_mining(sim, worker, delta)
		WorkerAgent.Task.WALK_TO_DROP_OFF:
			if worker._follow_route():
				worker._set_task(WorkerAgent.Task.DEPOSIT)
		WorkerAgent.Task.DEPOSIT:
			_advance_deposit(sim, worker, delta)
		WorkerAgent.Task.FETCH_SLABS:
			if not sim.autopilot or sim.mason_output == 0:
				_finish_work(worker)
			elif worker._follow_route():
				worker.carried_slabs = sim.try_take_mason_output(HubEconomy.SLABS_PER_CARRIER_TRIP)
				if worker.carried_slabs > 0:
					_start_delivery(sim, worker, sim.hub_position)
				else:
					_finish_work(worker)
		WorkerAgent.Task.IDLE:
			worker.task_time += delta
			_choose_work(sim, worker, is_cutter)
		_:
			# Lumber-only tasks never apply to a mason.
			_finish_work(worker)


## True when this cutter is the town's only mason and so gathers as well.
static func is_solo_cutter(sim: HubEconomy, worker: WorkerAgent) -> bool:
	return worker == sim.cutter and sim.masons.size() == 1


func _choose_work(sim: HubEconomy, worker: WorkerAgent, is_cutter: bool) -> void:
	# Whatever is in hand is delivered first: chunks to the input, slabs to the hall.
	if worker.carried_stone > 0:
		_start_delivery(sim, worker, sim.mason_input_position, sim.mason_reach)
		return
	if worker.carried_slabs > 0:
		_start_delivery(sim, worker, sim.hub_position)
		return
	var solo: bool = is_solo_cutter(sim, worker)
	if is_cutter and sim.has_masonhouse and (not solo or sim.can_cut()):
		worker._start_route(sim, sim.mason_cut_position, WorkerAgent.WAYPOINT_REACH)
		worker._set_task(WorkerAgent.Task.WALK_TO_STATION)
		return
	if _start_building(sim, worker):
		return
	if not sim.has_masonhouse:
		return
	if sim.autopilot and sim.mason_output > 0:
		worker._start_route(sim, sim.mason_output_position, sim.mason_reach)
		worker._set_task(WorkerAgent.Task.FETCH_SLABS)
		return
	var rock: RockRecord = sim.claim_nearest_rock(worker)
	if rock == null:
		return
	worker.target_rock = rock
	worker._start_route(sim, rock.work_position(worker.position), WorkerAgent.WORK_SITE_REACH)
	worker._set_task(WorkerAgent.Task.WALK_TO_ROCK)


func _rock_is_workable(sim: HubEconomy, worker: WorkerAgent) -> bool:
	var rock: RockRecord = worker.target_rock
	return rock != null and not rock.is_depleted and rock.claimed_by == worker.id \
			and sim.is_inside_yard(rock.position)


## Strikes for `mine_seconds`, then a chunk breaks off into the mason's hands.
func _advance_mining(sim: HubEconomy, worker: WorkerAgent, delta: float) -> void:
	if not _rock_is_workable(sim, worker):
		_finish_work(worker)
		return
	worker.task_time += delta * sim.worker_strike_speed()
	if worker.task_time < worker.mine_seconds:
		return
	worker.carried_stone = worker.target_rock.take_chunk()
	worker._release_rock()
	if worker.carried_stone > 0:
		_start_delivery(sim, worker, sim.mason_input_position, sim.mason_reach)
	else:
		_finish_work(worker)


## Chunks go on the input pile (waiting while it is full); slabs become spendable at the hall.
func _advance_deposit(sim: HubEconomy, worker: WorkerAgent, delta: float) -> void:
	if worker.carried_slabs > 0:
		worker.task_time += delta
		if worker.task_time >= worker.deposit_seconds:
			var delivered: int = sim.deposit_slabs_at_hub(worker.carried_slabs)
			worker.carried_slabs = 0
			worker.deposited.emit(delivered)
			_finish_work(worker)
		return
	if worker.carried_stone <= 0:
		_finish_work(worker)
		return
	if sim.mason_input_full:
		return
	worker.task_time += delta
	if worker.task_time >= worker.deposit_seconds:
		var added: int = sim.add_mason_input(worker.carried_stone)
		worker.carried_stone -= added
		if added > 0:
			worker.deposited.emit(added)
		if worker.carried_stone == 0:
			_finish_work(worker)


func _advance_cutting(sim: HubEconomy, worker: WorkerAgent, delta: float) -> void:
	if worker.task == WorkerAgent.Task.WALK_TO_STATION:
		if worker._follow_route():
			worker._set_task(WorkerAgent.Task.SAW)
		return
	worker.task_time += delta
	worker.saw_active = sim.work_cutter(delta)
	# A solo mason leaves the bench to gather or haul once nothing can be cut.
	if not worker.saw_active and is_solo_cutter(sim, worker):
		_finish_work(worker)

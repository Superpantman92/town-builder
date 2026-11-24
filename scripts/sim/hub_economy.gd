class_name HubEconomy
extends TownSim
## Town simulation for the hub controls and assigned workers.
## Inherited stock.wood remains the legacy total for unassigned lumberjacks.
## Hub controls spend hub_wood. The lumberhouse stages wood in pile_wood.

signal pile_wood_changed(total: int)
signal hub_wood_changed(total: int)
signal hub_stone_changed(total: int)
signal autopilot_changed(enabled: bool)
signal board_changed(snapshot: HubStockSnapshot)

const SPAWN_WORKER_WOOD_COST: int = 10
const DEFAULT_PILE_CAPACITY: int = 40
const DEFAULT_TAX_POT_CAP: int = 50
const DEFAULT_TAX_RATE: float = 1.0 / 20.0

enum SpawnStatus { SUCCESS, NOT_ENOUGH_WOOD, AT_CAP }

class SpawnResult:
	extends RefCounted

	var status: SpawnStatus
	var worker: WorkerAgent

	func _init(result_status: SpawnStatus, new_worker: WorkerAgent = null) -> void:
		status = result_status
		worker = new_worker


var hub_position: Vector3 = Vector3.ZERO
var pile_position: Vector3:
	get:
		return drop_off_position
	set(value):
		drop_off_position = value
var hub_wood: int:
	get:
		return _hub_stock.wood
var hub_stone: int:
	get:
		return _hub_stock.stone
## The hub stock holds collected gold alongside its spendable wood.
var hub_gold: int:
	get:
		return _hub_stock.gold
var pile_wood: int:
	get:
		return _pile_stock.wood
var pile_capacity: int = DEFAULT_PILE_CAPACITY:
	set(value):
		# Capacity changes preserve wood already stored.
		var capacity: int = maxi(value, maxi(pile_wood, 1))
		if capacity != pile_capacity:
			pile_capacity = capacity
			_emit_board_changed()
var pile_full: bool:
	get:
		return pile_wood >= pile_capacity
var autopilot: bool:
	get:
		return _autopilot
	set(value):
		set_autopilot(value)

## Configured by Town before the first tick. The rate is coins per worker per second.
var tax_rate: float = DEFAULT_TAX_RATE
var tax_pot_cap: int = DEFAULT_TAX_POT_CAP
var tax_pot: int:
	get:
		return _tax_pot

var _hub_stock: TownStock = TownStock.new()
var _pile_stock: TownStock = TownStock.new()
var _autopilot: bool = false
var _jobs: Dictionary[WorkerAgent, HubWorkerJob] = {}
var _tax_pot: int = 0
var _tax_remainder: float = 0.0


func _init() -> void:
	_hub_stock.wood_changed.connect(_on_hub_wood_changed)
	_hub_stock.stone_changed.connect(_on_hub_stone_changed)
	_pile_stock.wood_changed.connect(_on_pile_wood_changed)


func deposit_at_hub(amount: int) -> int:
	var added: int = maxi(amount, 0)
	_hub_stock.add_wood(added)
	return added


## Stone's sibling of `deposit_at_hub`: increases spendable stone only. There
## is no stone pile yet, so a carried chunk deposits directly.
func deposit_stone_at_hub(amount: int) -> int:
	var added: int = maxi(amount, 0)
	_hub_stock.add_stone(added)
	return added


func collect_taxes() -> int:
	var collected: int = _tax_pot
	if collected > 0:
		_tax_pot = 0
		_hub_stock.add_gold(collected)
		_emit_board_changed()
	return collected


func add_pile_wood(amount: int) -> int:
	var added: int = clampi(amount, 0, pile_capacity - pile_wood)
	_pile_stock.add_wood(added)
	return added


func try_take_pile_wood(amount: int) -> int:
	return _pile_stock.try_take_wood(amount)


func set_autopilot(enabled: bool) -> void:
	if enabled == _autopilot:
		return
	_autopilot = enabled
	autopilot_changed.emit(enabled)
	_emit_board_changed()


func apply_carrier_deposit(amount: int) -> int:
	if autopilot:
		return deposit_at_hub(amount)
	return add_pile_wood(amount)


## A solo chopper can finish a trip it started before the inside carrier arrived.
func carrier_destination(worker: WorkerAgent) -> Vector3:
	var delivering: bool = _jobs.has(worker) and worker.carried_wood > 0
	if autopilot and (can_haul(worker) or delivering):
		return hub_position
	return pile_position


func board_snapshot() -> HubStockSnapshot:
	return HubStockSnapshot.new(
		hub_wood, hub_stone, workers.size(), MAX_WORKERS, autopilot,
		hub_gold, tax_pot, pile_wood, pile_capacity
	)


## Keeps the usual unassigned lumberjack behaviour.
func add_worker(position: Vector3) -> WorkerAgent:
	var worker: WorkerAgent = super.add_worker(position)
	if worker != null:
		_emit_board_changed()
	return worker


## Call during scene setup for Town/Lumberjack, either before adding it to the
## roster or after add_worker() has made it the first idle worker.
func register_starting_worker(worker: WorkerAgent) -> bool:
	if worker == null:
		return false
	if not workers.is_empty() and workers[0] != worker:
		return false
	if _jobs.has(worker):
		return true
	if worker.task != WorkerAgent.Task.IDLE:
		return false
	var joining: bool = workers.is_empty()
	if joining:
		worker.id = 0
		workers.append(worker)
	_jobs[worker] = HubWorkerJob.new(HubWorkerJob.Zone.INSIDE, HubWorkerJob.Role.CHOPPER)
	if joining:
		_emit_board_changed()
	return true


func try_spawn_worker(position: Vector3) -> SpawnResult:
	var slot: int = workers.size() + 1
	if slot > MAX_WORKERS:
		return SpawnResult.new(SpawnStatus.AT_CAP)
	if hub_wood < SPAWN_WORKER_WOOD_COST:
		return SpawnResult.new(SpawnStatus.NOT_ENOUGH_WOOD)

	var worker: WorkerAgent = super.add_worker(position)
	var zone: HubWorkerJob.Zone = HubWorkerJob.Zone.INSIDE if slot <= 2 else HubWorkerJob.Zone.OUTSIDE
	var role: HubWorkerJob.Role = HubWorkerJob.Role.CHOPPER if slot % 2 == 1 else HubWorkerJob.Role.CARRIER
	_jobs[worker] = HubWorkerJob.new(zone, role)
	# Spending emits the board update once both the roster and stock are ready.
	_hub_stock.try_take_wood(SPAWN_WORKER_WOOD_COST)
	return SpawnResult.new(SpawnStatus.SUCCESS, worker)


## Returns null for an unassigned lumberjack.
func worker_job(worker: WorkerAgent) -> HubWorkerJob:
	return _jobs.get(worker)


func can_haul(worker: WorkerAgent) -> bool:
	var job: HubWorkerJob = worker_job(worker)
	if job == null:
		return false
	if job.role == HubWorkerJob.Role.CARRIER:
		return true
	if worker != workers[0]:
		return false
	for assigned_job: HubWorkerJob in _jobs.values():
		if assigned_job.zone == HubWorkerJob.Zone.INSIDE and assigned_job.role == HubWorkerJob.Role.CARRIER:
			return false
	return true


func claim_nearest_tree(worker: WorkerAgent) -> TreeRecord:
	var job: HubWorkerJob = worker_job(worker)
	if job == null:
		return super.claim_nearest_tree(worker)
	if pile_full:
		return null
	return job.claim_nearest_tree(self, worker)


func advance(delta: float) -> void:
	for tree: TreeRecord in trees:
		tree.advance(delta)
	for worker: WorkerAgent in workers:
		var job: HubWorkerJob = worker_job(worker)
		if job == null:
			worker.advance(self, delta)
		else:
			job.advance(self, worker, delta)
	_accrue_taxes(delta)


func _accrue_taxes(delta: float) -> void:
	var space: int = tax_pot_cap - _tax_pot
	if space <= 0 or delta <= 0.0:
		return
	# Every worker on this hub's roster contributes, including any unassigned
	# add_worker() callers. A plain TownSim has no tax system.
	var earned: float = minf(_tax_remainder + delta * workers.size() * tax_rate, float(space))
	# Allow for accumulated rounding at an exact coin boundary.
	var coins: int = floori(earned + 1e-9)
	_tax_remainder = maxf(0.0, earned - coins)
	if coins > 0:
		_tax_pot += coins
		_emit_board_changed()


func _on_hub_wood_changed(total: int) -> void:
	hub_wood_changed.emit(total)
	_emit_board_changed()


func _on_hub_stone_changed(total: int) -> void:
	hub_stone_changed.emit(total)
	_emit_board_changed()


func _on_pile_wood_changed(total: int) -> void:
	pile_wood_changed.emit(total)
	_emit_board_changed()


func _emit_board_changed() -> void:
	board_changed.emit(board_snapshot())

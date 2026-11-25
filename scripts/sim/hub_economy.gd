class_name HubEconomy
extends TownSim
## Town simulation for the hub controls and assigned workers.
## Inherited stock.wood remains the legacy total for unassigned lumberjacks.
##
## #63: raw logs are never spendable. Every log goes to the lumber yard's input
## pile (`pile_wood`). An assigned sawyer turns logs into planks on the yard's
## output rack (`yard_planks`). Only planks that reach the hub (`hub_planks`,
## through the chute or an autopilot carrier) are spendable.
##
## #49: stonemasons are a second trade with their own roster (`masons`, cap
## `MAX_MASONS`) that never uses a lumber slot. They mine inside rocks into the
## masonhouse's input pile; an assigned cutter turns stone into slabs on its
## output rack (`masonhouse`, a `ProcessingStation`). Raw stone is never
## spendable; only slabs delivered to the hub are.

signal pile_wood_changed(total: int)
signal hub_planks_changed(total: int)
signal yard_planks_changed(total: int)
signal sawyer_changed(worker: WorkerAgent)
signal hub_stone_changed(total: int)
signal autopilot_changed(enabled: bool)
signal board_changed(snapshot: HubStockSnapshot)
signal materials_changed()
signal masons_changed(count: int)
signal cutter_changed(worker: WorkerAgent)
signal mason_output_changed(total: int)
signal hub_slabs_changed(total: int)
signal hub_iron_changed(total: int)

const SPAWN_WORKER_PLANK_COST: int = 10
const DEFAULT_PILE_CAPACITY: int = 40
const DEFAULT_OUTPUT_CAPACITY: int = 40
const DEFAULT_LOGS_PER_BATCH: int = 1
const DEFAULT_PLANKS_PER_BATCH: int = 2
const DEFAULT_SAW_SECONDS: float = 4.0
## Planks an autopilot carrier lifts off the output rack per trip to the hall.
const PLANKS_PER_CARRIER_TRIP: int = 2
const DEFAULT_TAX_POT_CAP: int = 250
const OUTSIDE_WORKER_HP: int = 15
const DEFAULT_TOOLS_ISSUE_COST: int = 2
const ISSUED_WORKER_STRIKE_SPEED: float = 1.25
const DEFAULT_TAX_RATE: float = 0.25
## Stonemasons have their own cap; they never count against `MAX_WORKERS`.
const MAX_MASONS: int = 2
const DEFAULT_SPAWN_MASON_PLANK_COST: int = 10
## Mason agent ids start here so they never collide with lumber worker ids.
const MASON_ID_BASE: int = 100
const DEFAULT_MASON_CAPACITY: int = 30
const DEFAULT_STONE_PER_BATCH: int = 1
const DEFAULT_SLABS_PER_BATCH: int = 1
const DEFAULT_CUT_SECONDS: float = 4.0
## Slabs an autopilot mason lifts off the output rack per trip to the hall.
const SLABS_PER_CARRIER_TRIP: int = 2

enum SpawnStatus { SUCCESS, NOT_ENOUGH_PLANKS, AT_CAP }
enum ToolsIssueStatus { ISSUED, NOT_ENOUGH_TOOLS, ALREADY_ISSUED }
enum AssignStatus { ASSIGNED, RELEASED, NO_FREE_WORKER, NO_YARD }

class SpawnResult:
	extends RefCounted

	var status: SpawnStatus
	var worker: WorkerAgent

	func _init(result_status: SpawnStatus, new_worker: WorkerAgent = null) -> void:
		status = result_status
		worker = new_worker


var hub_position: Vector3 = Vector3.ZERO
var recall_outside_workers: bool = false
var pile_position: Vector3:
	get:
		return drop_off_position
	set(value):
		drop_off_position = value
var hub_stone: int:
	get:
		return _hub_stock.stone
## Collected taxes and trade proceeds share the town treasury.
var hub_gold: int:
	get:
		return _hub_stock.gold
## Spendable planks: only those deposited at the hub count.
var hub_planks: int:
	get:
		return _hub_stock.planks
## True after the first plank reaches the hub. Stays true when spent back to 0.
var planks_unlocked: bool:
	get:
		return _planks_unlocked
var hub_slabs: int:
	get:
		return _hub_stock.slabs
## True after the first slab reaches the hub. Stays true when spent back to 0.
var slabs_unlocked: bool:
	get:
		return _slabs_unlocked
var hub_iron: int:
	get:
		return _hub_stock.iron
var slabs_delivered: int:
	get: return _slabs_delivered
var ingots_delivered: int:
	get: return _ingots_delivered
var hub_tools: int:
	get:
		return _hub_stock.tools
var tools_issued: bool:
	get:
		return _tools_issued
## Opened when the finished refinery is adopted by Town.
var refinery: RefinerySmelter

## Stonemasons (#49). Separate from the lumber `workers` roster.
var masons: Array[WorkerAgent] = []
## Mineable rocks masons may claim (only the inside ones are ever used).
var rocks: Array[RockRecord] = []
## Planks paid from spendable hub stock per hired mason. Town sets its export here.
var spawn_mason_plank_cost: int = DEFAULT_SPAWN_MASON_PLANK_COST
## The masonhouse's stone input, cutting bench, and slab output.
var masonhouse: ProcessingStation = ProcessingStation.new()
## False until a masonhouse is finished; masons then have nowhere to take stone.
var has_masonhouse: bool = false:
	set(value):
		if value != has_masonhouse:
			has_masonhouse = value
			_emit_board_changed()
var mason_input_position: Vector3 = Vector3.ZERO
var mason_cut_position: Vector3 = Vector3.ZERO
var mason_output_position: Vector3 = Vector3.ZERO
## How close a mason must stand to the masonhouse's input or output to use it.
var mason_reach: float = 0.9
var mason_input: int:
	get:
		return masonhouse.input
var mason_output: int:
	get:
		return masonhouse.output
var mason_input_full: bool:
	get:
		return masonhouse.input_full
var mason_output_full: bool:
	get:
		return masonhouse.output_full
## The mason assigned to the cutting bench, or null.
var cutter: WorkerAgent:
	get:
		return masonhouse.operator
## False until the town has a lumber yard: workers then leave logs at the tree.
## A bare HubEconomy (as in sim tests) keeps its drop-off; Town clears this
## when no lumberhouse has been built yet.
var has_drop_off: bool = true:
	set(value):
		if value != has_drop_off:
			has_drop_off = value
			_emit_board_changed()
## Work seconds a worker adds to a construction site per second spent there.
var worker_build_rate: float = 1.0
var construction_sites: Array[ConstructionSiteRecord] = []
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

## The yard's output rack. Planks here are not spendable until carried to the hub.
var yard_planks: int:
	get:
		return _yard_planks
var yard_output_capacity: int = DEFAULT_OUTPUT_CAPACITY:
	set(value):
		var capacity: int = maxi(value, maxi(_yard_planks, 1))
		if capacity != yard_output_capacity:
			yard_output_capacity = capacity
			_emit_board_changed()
## The saw stops once the rack cannot take another whole batch.
var output_full: bool:
	get:
		return yard_output_capacity - _yard_planks < planks_per_batch
## Where hauling workers pick planks off the output rack. Falls back to the pile.
var output_position: Vector3:
	get:
		return _output_position if _has_output_position else pile_position
	set(value):
		_output_position = value
		_has_output_position = true
## Where the sawyer stands to work. Falls back to the pile.
var saw_position: Vector3:
	get:
		return _saw_position if _has_saw_position else pile_position
	set(value):
		_saw_position = value
		_has_saw_position = true
var logs_per_batch: int = DEFAULT_LOGS_PER_BATCH:
	set(value):
		logs_per_batch = maxi(value, 1)
var planks_per_batch: int = DEFAULT_PLANKS_PER_BATCH:
	set(value):
		planks_per_batch = maxi(value, 1)
var saw_seconds: float = DEFAULT_SAW_SECONDS:
	set(value):
		saw_seconds = maxf(value, 0.01)
## Seconds of sawing banked toward the current batch. Kept while paused.
var saw_progress: float = 0.0
## The worker assigned to the saw station, or null. Nothing is sawn without one.
var sawyer: WorkerAgent:
	get:
		return _sawyer
var autopilot: bool:
	get:
		return _autopilot
	set(value):
		set_autopilot(value)

## Configured by Town before the first tick. The rate is coins per worker per second.
var tax_rate: float = DEFAULT_TAX_RATE
var taxes_enabled: bool = true
var tax_pot_cap: int = DEFAULT_TAX_POT_CAP
var tax_pot: int:
	get:
		return _tax_pot

var _hub_stock: TownStock = TownStock.new()
var _gold_unlocked: bool = false
var _planks_unlocked: bool = false
var _slabs_unlocked: bool = false
var _iron_unlocked: bool = false
var _tools_unlocked: bool = false
var _weapons_unlocked: bool = false
var _tools_issued: bool = false
var _last_hub_slabs: int = 0
var _slabs_delivered: int = 0
var _ingots_delivered: int = 0
var _yard_planks: int = 0
var _sawyer: WorkerAgent = null
var _output_position: Vector3 = Vector3.ZERO
var _has_output_position: bool = false
var _saw_position: Vector3 = Vector3.ZERO
var _has_saw_position: bool = false
var _pile_stock: TownStock = TownStock.new()
var _autopilot: bool = false
var _jobs: Dictionary[WorkerAgent, HubWorkerJob] = {}
var _tax_pot: int = 0
var _tax_remainder: float = 0.0


func _init() -> void:
	_hub_stock.stone_changed.connect(_on_hub_stone_changed)
	_hub_stock.iron_changed.connect(_on_hub_iron_changed)
	_pile_stock.wood_changed.connect(_on_pile_wood_changed)
	_hub_stock.materials_changed.connect(_on_hub_materials_changed)
	masonhouse.input_capacity = DEFAULT_MASON_CAPACITY
	masonhouse.output_capacity = DEFAULT_MASON_CAPACITY
	masonhouse.inputs_per_batch = DEFAULT_STONE_PER_BATCH
	masonhouse.outputs_per_batch = DEFAULT_SLABS_PER_BATCH
	masonhouse.batch_seconds = DEFAULT_CUT_SECONDS
	masonhouse.changed.connect(_emit_board_changed)
	masonhouse.output_changed.connect(mason_output_changed.emit)
	masonhouse.operator_changed.connect(cutter_changed.emit)


## The only way planks become spendable: delivered to the hub by the chute or
## an autopilot carrier. The first delivery unlocks the board's planks slot.
func deposit_planks_at_hub(amount: int) -> int:
	var added: int = maxi(amount, 0)
	if added > 0:
		_planks_unlocked = true
		_hub_stock.add_planks(added)
	return added


## The only way slabs become spendable: delivered to the hub by the chute or
## an autopilot mason. The first delivery unlocks the board's slabs slot.
## (#49 removed `deposit_stone_at_hub`: raw stone is never spendable.)
func deposit_slabs_at_hub(amount: int) -> int:
	var added: int = maxi(amount, 0)
	if added > 0:
		_slabs_unlocked = true
		_slabs_delivered += added
		_hub_stock.add_slabs(added)
	return added


## Ingot deliveries at the chute are the source of spendable iron.
func deposit_iron_at_hub(amount: int) -> int:
	var added: int = maxi(amount, 0)
	if added > 0:
		_iron_unlocked = true
		_ingots_delivered += added
		_hub_stock.add_iron(added)
	return added


## Withdraw one processed item for a physical recipe.
func try_withdraw_plank() -> bool:
	return _hub_stock.try_take_planks(1) == 1


func try_withdraw_ingot() -> bool:
	return _hub_stock.try_take_iron(1) == 1


func trade_stock(good: StringName) -> int:
	match good:
		BankMarket.PLANKS:
			return hub_planks
		BankMarket.SLABS:
			return hub_slabs
		BankMarket.INGOTS:
			return hub_iron
	return 0


## Loads only from spendable hub stock. A short load leaves stock untouched.
func try_load_caravan(good: StringName, amount: int) -> bool:
	if amount <= 0 or amount > trade_stock(good):
		return false
	match good:
		BankMarket.PLANKS:
			return _hub_stock.try_spend_materials(amount, 0)
		BankMarket.SLABS:
			return _hub_stock.try_spend_materials(0, amount)
		BankMarket.INGOTS:
			return _hub_stock.try_take_iron(amount) == amount
	return false


func return_caravan_goods(good: StringName, amount: int) -> void:
	match good:
		BankMarket.PLANKS:
			deposit_planks_at_hub(amount)
		BankMarket.SLABS:
			deposit_slabs_at_hub(amount)
		BankMarket.INGOTS:
			deposit_iron_at_hub(amount)


func deposit_tools_at_hub(amount: int) -> int:
	var added: int = maxi(amount, 0)
	if added > 0:
		_tools_unlocked = true
		_hub_stock.tools += added
		_emit_board_changed()
	return added


## Only weapon crates delivered to the hall chute contribute to spendable stock.
func deposit_weapons_at_hub(kind: WeaponType.Kind, amount: int = 1) -> int:
	if amount <= 0 or not _hub_stock.weapons.has(kind):
		return 0
	_hub_stock.weapons[kind] += amount
	_weapons_unlocked = true
	_emit_board_changed()
	return amount


func weapon_count(kind: WeaponType.Kind) -> int:
	return _hub_stock.weapons.get(kind, 0)


## Spends the full quantity of the requested kind, or leaves stock intact.
func try_spend_weapons(kind: WeaponType.Kind, amount: int = 1) -> bool:
	if not _hub_stock.try_take_weapons(kind, amount):
		return false
	_emit_board_changed()
	return true


## Reports the first missing spendable resource. A weapon quantity of zero
## allows material-only recruitment recipes.
func recruitment_shortage(gold: int, kind: WeaponType.Kind, weapons: int, planks: int, iron: int) -> String:
	if hub_gold < gold:
		return "Need %d more treasury gold" % (gold - hub_gold)
	if weapon_count(kind) < weapons:
		return "Need %d more %s in hub stock" % [weapons - weapon_count(kind), WeaponType.label(kind)]
	if hub_planks < planks:
		return "Need %d more planks in hub stock" % (planks - hub_planks)
	if hub_iron < iron:
		return "Need %d more iron in hub stock" % (iron - hub_iron)
	return ""


## All debits are complete before observers see the new stock.
func try_pay_for_recruitment(gold: int, kind: WeaponType.Kind, weapons: int, planks: int, iron: int) -> bool:
	if mini(mini(gold, weapons), mini(planks, iron)) < 0:
		return false
	if not recruitment_shortage(gold, kind, weapons, planks, iron).is_empty():
		return false
	if gold > 0:
		_hub_stock.try_take_gold(gold)
	if weapons > 0:
		_hub_stock.try_take_weapons(kind, weapons)
	_hub_stock.iron -= iron
	_hub_stock.planks -= planks
	if planks > 0:
		_on_hub_materials_changed()
	else:
		_emit_board_changed()
	return true


func try_issue_tools(cost: int = DEFAULT_TOOLS_ISSUE_COST) -> ToolsIssueStatus:
	if _tools_issued:
		return ToolsIssueStatus.ALREADY_ISSUED
	cost = maxi(cost, 1)
	if hub_tools < cost:
		return ToolsIssueStatus.NOT_ENOUGH_TOOLS
	_hub_stock.tools -= cost
	_tools_issued = true
	_emit_board_changed()
	return ToolsIssueStatus.ISSUED


func worker_strike_speed() -> float:
	return ISSUED_WORKER_STRIKE_SPEED if _tools_issued else 1.0


func open_refinery(position: Vector3, duration: float) -> RefinerySmelter:
	if refinery == null:
		refinery = RefinerySmelter.new(_hub_stock, position, duration)
	return refinery


## Alias of `deposit_planks_at_hub` for construction code and tests.
func add_planks(amount: int) -> int:
	return deposit_planks_at_hub(amount)


## Alias of `deposit_slabs_at_hub` for construction code and tests.
func add_slabs(amount: int) -> void:
	deposit_slabs_at_hub(amount)


func add_rock(
	position: Vector3, chunk_yield: int = RockRecord.DEFAULT_CHUNK_YIELD,
	respawn_seconds: float = RockRecord.DEFAULT_RESPAWN_SECONDS
) -> RockRecord:
	var rock: RockRecord = RockRecord.new(position, chunk_yield, respawn_seconds)
	rocks.append(rock)
	return rock


## Registers a rock record owned by a `MineableRock` scene.
func add_rock_record(rock: RockRecord) -> void:
	if rock != null and not rocks.has(rock):
		rocks.append(rock)


## Raw stone from the player or a mason goes on the masonhouse input pile only.
func add_mason_input(amount: int) -> int:
	return masonhouse.add_input(amount)


func add_mason_output(amount: int) -> int:
	return masonhouse.add_output(amount)


func try_take_mason_output(amount: int) -> int:
	return masonhouse.try_take_output(amount)


func can_cut() -> bool:
	return has_masonhouse and masonhouse.can_process()


## Called by the cutter's job while they stand at the bench.
func work_cutter(delta: float) -> bool:
	return has_masonhouse and masonhouse.work(delta)


## Hires a stonemason for `spawn_mason_plank_cost` spendable planks. Masons
## have their own cap and never take a lumber slot.
func try_spawn_mason(position: Vector3) -> SpawnResult:
	if masons.size() >= MAX_MASONS:
		return SpawnResult.new(SpawnStatus.AT_CAP)
	if hub_planks < spawn_mason_plank_cost:
		return SpawnResult.new(SpawnStatus.NOT_ENOUGH_PLANKS)
	var mason: WorkerAgent = WorkerAgent.new(MASON_ID_BASE + masons.size(), position)
	mason.trade = WorkerAgent.Trade.MASON
	masons.append(mason)
	_jobs[mason] = MasonWorkerJob.new()
	masons_changed.emit(masons.size())
	# Spending emits the board update once both the roster and stock are ready.
	if _hub_stock.try_take_planks(spawn_mason_plank_cost) == 0:
		_emit_board_changed()
	return SpawnResult.new(SpawnStatus.SUCCESS, mason)


## Masons only ever claim inside rocks, and stop starting new ones while the
## masonhouse input is full.
func claim_nearest_rock(worker: WorkerAgent) -> RockRecord:
	var job: MasonWorkerJob = worker_job(worker) as MasonWorkerJob
	if job == null or mason_input_full:
		return null
	return job.claim_nearest_rock(self, worker)


## The mason the assign control would take: an idle empty-handed one first.
func free_cutter_candidate() -> WorkerAgent:
	var candidate: WorkerAgent = null
	for mason: WorkerAgent in masons:
		if mason == cutter:
			continue
		if mason.task == WorkerAgent.Task.IDLE and not mason.is_carrying():
			return mason
		if candidate == null:
			candidate = mason
	return candidate


## Stations a mason at the cutting bench. One mid-mine or mid-carry finishes first.
func try_assign_cutter() -> AssignStatus:
	if not has_masonhouse:
		return AssignStatus.NO_YARD
	if cutter != null:
		return AssignStatus.ASSIGNED
	var mason: WorkerAgent = free_cutter_candidate()
	if mason == null:
		return AssignStatus.NO_FREE_WORKER
	masonhouse.operator = mason
	return AssignStatus.ASSIGNED


## Sends the cutter back to mining and carrying.
func release_cutter() -> bool:
	var mason: WorkerAgent = cutter
	if mason == null:
		return false
	masonhouse.operator = null
	mason.saw_active = false
	if mason.task == WorkerAgent.Task.WALK_TO_STATION or mason.task == WorkerAgent.Task.SAW:
		mason._set_task(WorkerAgent.Task.IDLE)
	return true


## The masonhouse's single assign / release control.
func toggle_cutter() -> AssignStatus:
	if cutter != null:
		release_cutter()
		return AssignStatus.RELEASED
	return try_assign_cutter()


## Log-paid recipes are paid by delivering logs to the site, so placing one is free.
func can_afford_building(recipe: BuildingRecipe) -> bool:
	if recipe == null:
		return false
	return recipe.pays_with_logs() or _hub_stock.has_materials(recipe.plank_cost, recipe.slab_cost)


## Spends a material recipe's planks / slabs all-or-nothing. Never spends hub
## wood or stone. Log-paid recipes cost nothing here.
func try_pay_for_building(recipe: BuildingRecipe) -> bool:
	if not can_afford_building(recipe):
		return false
	if recipe.pays_with_logs():
		return true
	return _hub_stock.try_spend_materials(recipe.plank_cost, recipe.slab_cost)


func add_construction_site(site: ConstructionSiteRecord) -> void:
	if site != null and not construction_sites.has(site):
		construction_sites.append(site)


func remove_construction_site(site: ConstructionSiteRecord) -> void:
	construction_sites.erase(site)


## The first site that is ready for hammering, or null.
func site_needing_builders() -> ConstructionSiteRecord:
	for site: ConstructionSiteRecord in construction_sites:
		if site.accepts_work():
			return site
	return null


func collect_taxes() -> int:
	var collected: int = _tax_pot
	if collected > 0:
		_tax_pot = 0
		add_gold(collected)
	return collected


func add_gold(amount: int) -> void:
	if amount <= 0:
		return
	_hub_stock.add_gold(amount)
	_gold_unlocked = true
	_emit_board_changed()


func try_take_gold(amount: int) -> bool:
	if not _hub_stock.try_take_gold(amount):
		return false
	_emit_board_changed()
	return true


func add_pile_wood(amount: int) -> int:
	var added: int = clampi(amount, 0, pile_capacity - pile_wood)
	_pile_stock.add_wood(added)
	return added


func try_take_pile_wood(amount: int) -> int:
	return _pile_stock.try_take_wood(amount)


## Adds planks to the output rack, clamped to its free space.
func add_yard_planks(amount: int) -> int:
	var added: int = clampi(amount, 0, yard_output_capacity - _yard_planks)
	if added > 0:
		_yard_planks += added
		yard_planks_changed.emit(_yard_planks)
		_emit_board_changed()
	return added


func try_take_yard_planks(amount: int) -> int:
	var taken: int = clampi(amount, 0, _yard_planks)
	if taken > 0:
		_yard_planks -= taken
		yard_planks_changed.emit(_yard_planks)
		_emit_board_changed()
	return taken


## True when the saw has a whole batch of logs and room for its planks.
func can_saw() -> bool:
	return pile_wood >= logs_per_batch and not output_full


## Called by the sawyer's job while they stand at the station. Banks time and
## turns `logs_per_batch` logs into `planks_per_batch` planks every
## `saw_seconds`. Returns true while the saw is actually working.
func work_saw(delta: float) -> bool:
	if _sawyer == null or not can_saw():
		return false
	saw_progress += maxf(delta, 0.0)
	while saw_progress >= saw_seconds and can_saw():
		saw_progress -= saw_seconds
		_pile_stock.try_take_wood(logs_per_batch)
		add_yard_planks(planks_per_batch)
	return true


## The yard and refinery prefer an idle roster worker who has no station.
func free_processing_worker() -> WorkerAgent:
	var candidate: WorkerAgent = null
	for worker: WorkerAgent in workers:
		if worker == _sawyer or (refinery != null and worker == refinery.operator) or not _jobs.has(worker):
			continue
		if worker.task == WorkerAgent.Task.IDLE and not worker.is_carrying():
			return worker
		if candidate == null:
			candidate = worker
	return candidate


func free_sawyer_candidate() -> WorkerAgent:
	return free_processing_worker()


## Assigns a worker to the saw. A worker in the middle of a chop or a delivery
## finishes it first, then walks to the station.
func try_assign_sawyer() -> AssignStatus:
	if not has_drop_off:
		return AssignStatus.NO_YARD
	if _sawyer != null:
		return AssignStatus.ASSIGNED
	var worker: WorkerAgent = free_sawyer_candidate()
	if worker == null:
		return AssignStatus.NO_FREE_WORKER
	_sawyer = worker
	sawyer_changed.emit(worker)
	_emit_board_changed()
	return AssignStatus.ASSIGNED


## Sends the sawyer back to their usual chop / carry job.
func release_sawyer() -> bool:
	if _sawyer == null:
		return false
	var worker: WorkerAgent = _sawyer
	_sawyer = null
	worker.saw_active = false
	if worker.task == WorkerAgent.Task.WALK_TO_STATION or worker.task == WorkerAgent.Task.SAW:
		worker._set_task(WorkerAgent.Task.IDLE)
	sawyer_changed.emit(null)
	_emit_board_changed()
	return true


## The yard's single assign / release control.
func toggle_sawyer() -> AssignStatus:
	if _sawyer != null:
		release_sawyer()
		return AssignStatus.RELEASED
	return try_assign_sawyer()


func toggle_smelter() -> AssignStatus:
	if refinery == null:
		return AssignStatus.NO_YARD
	if refinery.operator != null:
		var worker: WorkerAgent = refinery.operator
		if worker.task in [WorkerAgent.Task.WALK_TO_SMELTER, WorkerAgent.Task.SMELT]:
			worker._set_task(WorkerAgent.Task.IDLE)
		refinery.set_operator(null)
		return AssignStatus.RELEASED
	var candidate: WorkerAgent = free_processing_worker()
	if candidate == null:
		return AssignStatus.NO_FREE_WORKER
	refinery.set_operator(candidate)
	return AssignStatus.ASSIGNED


func set_autopilot(enabled: bool) -> void:
	if enabled == _autopilot:
		return
	_autopilot = enabled
	autopilot_changed.emit(enabled)
	_emit_board_changed()


## Raw logs always go to the yard's input pile, whatever the autopilot lever says.
func apply_carrier_deposit(amount: int) -> int:
	return add_pile_wood(amount)


## Planks go to the hall; raw logs always go to the yard's input pile.
func carrier_destination(worker: WorkerAgent) -> Vector3:
	if worker != null and worker.carried_planks > 0:
		return hub_position
	return pile_position


func board_snapshot() -> HubStockSnapshot:
	var snapshot: HubStockSnapshot = HubStockSnapshot.new(
		hub_planks, hub_stone, workers.size(), MAX_WORKERS, autopilot,
		hub_gold, tax_pot, pile_wood, pile_capacity
	)
	snapshot.gold.unlocked = _gold_unlocked
	snapshot.planks.unlocked = _planks_unlocked
	snapshot.yard_planks = _yard_planks
	snapshot.yard_output_capacity = yard_output_capacity
	snapshot.output_full = output_full
	snapshot.has_yard = has_drop_off
	snapshot.sawyer_assigned = _sawyer != null
	snapshot.mason_count = masons.size()
	snapshot.mason_cap = MAX_MASONS
	snapshot.slabs.value = hub_slabs
	snapshot.slabs.unlocked = _slabs_unlocked
	snapshot.iron.value = hub_iron
	snapshot.iron.unlocked = _iron_unlocked
	snapshot.tools.value = hub_tools
	snapshot.tools.unlocked = _tools_unlocked
	snapshot.weapons.swords = weapon_count(WeaponType.Kind.SWORD)
	snapshot.weapons.bows = weapon_count(WeaponType.Kind.BOW)
	snapshot.weapons.unlocked = _weapons_unlocked
	snapshot.has_masonhouse = has_masonhouse
	snapshot.mason_input = masonhouse.input
	snapshot.mason_input_capacity = masonhouse.input_capacity
	snapshot.mason_input_full = masonhouse.input_full
	snapshot.mason_output = masonhouse.output
	snapshot.mason_output_capacity = masonhouse.output_capacity
	snapshot.mason_output_full = masonhouse.output_full
	snapshot.cutter_assigned = cutter != null
	return snapshot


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
	if hub_planks < SPAWN_WORKER_PLANK_COST:
		return SpawnResult.new(SpawnStatus.NOT_ENOUGH_PLANKS)

	var worker: WorkerAgent = super.add_worker(position)
	var zone: HubWorkerJob.Zone = HubWorkerJob.Zone.INSIDE if slot <= 2 else HubWorkerJob.Zone.OUTSIDE
	var role: HubWorkerJob.Role = HubWorkerJob.Role.CHOPPER if slot % 2 == 1 else HubWorkerJob.Role.CARRIER
	_jobs[worker] = HubWorkerJob.new(zone, role)
	if zone == HubWorkerJob.Zone.OUTSIDE:
		worker.enable_raid_hits(OUTSIDE_WORKER_HP)
	# Spending emits the board update once both the roster and stock are ready.
	_hub_stock.try_take_planks(SPAWN_WORKER_PLANK_COST)
	return SpawnResult.new(SpawnStatus.SUCCESS, worker)


## Returns null for an unassigned lumberjack.
func worker_job(worker: WorkerAgent) -> HubWorkerJob:
	return _jobs.get(worker)


func can_haul(worker: WorkerAgent) -> bool:
	var job: HubWorkerJob = worker_job(worker)
	if job == null or not has_drop_off or worker == _sawyer or _at_refinery_job(worker):
		return false
	if job.role == HubWorkerJob.Role.CARRIER:
		return true
	if worker != workers[0]:
		return false
	# The solo inside chopper hauls until an inside carrier is free to.
	for other: WorkerAgent in _jobs:
		var other_job: HubWorkerJob = _jobs[other]
		if other != _sawyer and other_job.zone == HubWorkerJob.Zone.INSIDE \
				and other_job.role == HubWorkerJob.Role.CARRIER and not _at_refinery_job(other):
			return false
	return true


func _at_refinery_job(worker: WorkerAgent) -> bool:
	return worker.task in [WorkerAgent.Task.WALK_TO_SMELTER, WorkerAgent.Task.SMELT]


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
	for rock: RockRecord in rocks:
		rock.advance(delta)
	for mason: WorkerAgent in masons:
		_jobs[mason].advance(self, mason, delta)
	if refinery != null:
		refinery.advance(delta)
	_accrue_taxes(delta)


func _accrue_taxes(delta: float) -> void:
	var space: int = tax_pot_cap - _tax_pot
	if not taxes_enabled or space <= 0 or delta <= 0.0:
		return
	# Every worker on this hub's roster contributes, including any unassigned
	# add_worker() callers, and stonemasons. A plain TownSim has no tax system.
	var taxed_workers: int = workers.size() + masons.size()
	var earned: float = minf(_tax_remainder + delta * taxed_workers * tax_rate, float(space))
	# Allow for accumulated rounding at an exact coin boundary.
	var coins: int = floori(earned + 1e-9)
	_tax_remainder = maxf(0.0, earned - coins)
	if coins > 0:
		_tax_pot += coins
		_emit_board_changed()


func _on_hub_materials_changed() -> void:
	materials_changed.emit()
	hub_planks_changed.emit(hub_planks)
	if hub_slabs != _last_hub_slabs:
		_last_hub_slabs = hub_slabs
		hub_slabs_changed.emit(hub_slabs)
	_emit_board_changed()


func _on_hub_stone_changed(total: int) -> void:
	hub_stone_changed.emit(total)
	_emit_board_changed()


func _on_hub_iron_changed(total: int) -> void:
	hub_iron_changed.emit(total)
	_emit_board_changed()


func _on_pile_wood_changed(total: int) -> void:
	pile_wood_changed.emit(total)
	_emit_board_changed()


func _emit_board_changed() -> void:
	board_changed.emit(board_snapshot())

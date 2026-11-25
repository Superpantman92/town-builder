class_name RaidController
extends Node3D
## Puts scheduled raids into the town's shared combat simulation.

signal changed()
signal warning_started()
const GOLD_POUCH: PackedScene = preload("res://scenes/props/gold_pouch.tscn")

const RETREAT_SECONDS: float = 60.0
const GATE_STOP_DISTANCE: float = 2.4
const FORMATION_SPACING: float = 0.8

@export var spawn_points: Array[Vector3] = []
@export_range(2, 12, 1) var raid_size_cap: int = RaidDirector.DEFAULT_SIZE_CAP

var director: RaidDirector = RaidDirector.new(false)
var warning_active: bool = false
var repelled: bool = false
var remaining: int:
	get: return _raiders.size()

var _town: Town
var _caravan: CaravanRoute
var _routes: RaidRoutes
var _raiders: Dictionary[Bandit, Vector3] = {}
var _elapsed: float = 0.0
var _initial_size: int = 0


func bind(town: Town, caravan: CaravanRoute, island: MeshInstance3D, forest: ScatteredProps,
		site_obstacles: Array[Rect2]) -> void:
	_town = town
	_caravan = caravan
	var obstacles: Array[Rect2] = town.army_obstacles()
	obstacles.append_array(forest.walk_obstacles)
	obstacles.append_array(site_obstacles)
	var radius: float = (island.mesh as CylinderMesh).top_radius
	var walls: PerimeterWalls = town.perimeter
	var blocked_radius: float = walls.inner_radius + PerimeterWalls.STAKE_RADIUS + RaidRoutes.BODY_RADIUS
	_routes = RaidRoutes.new(island.global_position, radius, walls.global_position, blocked_radius, obstacles)
	director.size_cap = raid_size_cap
	director.warning_started.connect(_warn)
	director.raid_started.connect(_spawn_raid)


func enable_scheduling(clock: DayClock) -> void:
	director.enable(clock.current_day, clock.day_time * clock.day_length, clock.day_length)


func advance(delta: float, clock: DayClock) -> void:
	if remaining > 0:
		_elapsed += delta
		if _elapsed + CombatSim.TIME_EPSILON >= RETREAT_SECONDS or _has_reached_gate():
			_begin_retreat()
	director.advance(clock.current_day, clock.day_time * clock.day_length, clock.day_length)

	if warning_active:
		_town.sim.recall_outside_workers = _town.barracks != null \
			and _town.barracks.orders.order == ArmyOrders.Order.DEFEND_PERIMETER
	if _town.barracks != null:
		_town.barracks.orders.set_raid_alert(warning_active or remaining > 0)


func _warn(_day: int) -> void:
	warning_active = true
	repelled = false
	warning_started.emit()
	changed.emit()


func _spawn_raid(_day: int, size: int, spawn_index: int) -> void:
	if remaining > 0:
		_begin_retreat()
	warning_active = false
	repelled = false
	_elapsed = 0.0
	_initial_size = size
	var marker: Vector3 = to_global(spawn_points[spawn_index])
	var inward: Vector3 = _town.perimeter.global_position - marker
	inward.y = 0.0
	var flank: Vector3 = inward.normalized().cross(Vector3.UP)
	var gate: Vector3 = _town.perimeter.gate_point(GATE_STOP_DISTANCE)
	var reserved: Array[Vector3] = []
	for slot: int in size:
		var offset: float = (slot - (size - 1) * 0.5) * FORMATION_SPACING
		var origin: Vector3 = _routes.reserve_spawn(marker + flank * offset, reserved)
		var bandit: Bandit = _town.spawn_bandit(origin)
		_raiders[bandit] = origin
		bandit.combatant.select_target = select_target
		bandit.combatant.plan_pursuit = _routes.plan
		bandit.combatant.idle_destination = gate + _town.perimeter.global_basis.x * offset
		bandit.killed.connect(_on_bandit_killed.bind(bandit))
	changed.emit()


func select_target(raider: Combatant) -> Combatant:
	var nearest: Combatant
	var best_distance: float = INF
	for worker: WorkerAgent in _town.sim.workers:
		var target: Combatant = worker.raid_target
		if target == null or target.health.is_dead() or not _is_outside(worker.position):
			continue
		var distance: float = raider.position.distance_squared_to(worker.position)
		if distance < best_distance:
			nearest = target
			nearest.position = worker.position
			best_distance = distance
	if nearest != null:
		return nearest
	if _caravan.run.caravan_vulnerable and _is_outside(_caravan.raid_target.position):
		return _caravan.raid_target
	return _town.combat.nearest_enemy(raider, INF, _is_outside)


func _is_outside(point: Vector3) -> bool:
	return not _town.sim.is_inside_yard(point)


func _has_reached_gate() -> bool:
	for bandit: Bandit in _raiders:
		var unit: Combatant = bandit.combatant
		if unit.engaged or not unit.position.is_equal_approx(unit.idle_destination):
			return false
	return true


func _on_bandit_killed(point: Vector3, bandit: Bandit) -> void:
	var pouch: GoldPouch = GOLD_POUCH.instantiate() as GoldPouch
	pouch.position = to_local(point)
	add_child(pouch)
	if not _raiders.erase(bandit):
		return
	if remaining * 2 <= _initial_size:
		_begin_retreat()
	else:
		changed.emit()


func _begin_retreat() -> void:
	for bandit: Bandit in _raiders:
		var origin: Vector3 = _raiders[bandit]
		bandit.begin_retreat(_routes.plan(bandit.combatant.position, origin))
	_raiders.clear()
	repelled = true
	if not warning_active:
		_town.sim.recall_outside_workers = false
	changed.emit()

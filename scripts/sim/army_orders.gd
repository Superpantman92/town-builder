class_name ArmyOrders
extends RefCounted
## One command for the mobile roster, with a round trip for the attack drill.

signal changed()

enum Order { RALLY, DEFEND_CENTRE, DEFEND_PERIMETER, ATTACK }
enum AttackPhase { MARCHING, AT_FLAG, RETURNING }

var order: Order = Order.RALLY
var attack_phase: AttackPhase = AttackPhase.MARCHING
var raid_guard_point: Vector3 = Vector3.INF

var _routes: ArmyYardRoutes
var _soldiers: Dictionary[int, SoldierAgent] = {}
var _capacity: int
var _rally: Vector3
var _hall: Vector3
var _perimeter: Transform3D
var _guard_radius: float
var _flag: Vector3
var _wait_remaining: float = 0.0
var _raid_alert: bool = false
var _attack_wait: float


func _init(routes: ArmyYardRoutes, capacity: int, rally: Vector3, hall: Vector3,
		perimeter: Transform3D, guard_radius: float, flag: Vector3, attack_wait: float) -> void:
	_routes = routes
	_capacity = capacity
	_rally = rally
	_hall = hall
	_perimeter = perimeter
	_guard_radius = guard_radius
	_flag = flag
	_attack_wait = maxf(attack_wait, 0.0)


func add_soldier(slot: int, soldier: SoldierAgent) -> void:
	_soldiers[slot] = soldier
	soldier.disengaged.connect(_resume_order.bind(slot))
	soldier.march_to(rally_position(slot), _routes)
	if order == Order.DEFEND_PERIMETER:
		_dispatch()


func remove_soldier(slot: int) -> void:
	var soldier: SoldierAgent = _soldiers.get(slot)
	if soldier == null:
		return
	soldier.disengaged.disconnect(_resume_order.bind(slot))
	_soldiers.erase(slot)
	if order == Order.DEFEND_PERIMETER:
		_dispatch()


func rally_position(slot: int) -> Vector3:
	return _rally + _formation_offset(slot, 2.6, 2.6)


func issue(next_order: Order) -> void:
	if order == next_order:
		return
	order = next_order
	if order == Order.ATTACK:
		attack_phase = AttackPhase.MARCHING
	_dispatch()
	changed.emit()


func advance(delta: float) -> void:
	for slot: int in _soldiers:
		var soldier: SoldierAgent = _soldiers[slot]
		soldier.advance(delta)
		if soldier.mustering and soldier.has_arrived():
			soldier.mustering = false
			soldier.march_to(_target_for(slot), _routes)

	if order != Order.ATTACK:
		return
	if _soldiers.is_empty():
		issue(Order.RALLY)
		return
	match attack_phase:
		AttackPhase.MARCHING:
			if _all_arrived():
				attack_phase = AttackPhase.AT_FLAG
				_wait_remaining = _attack_wait
				changed.emit()
		AttackPhase.AT_FLAG:
			if not _all_arrived():
				return
			_wait_remaining -= delta
			if _wait_remaining <= 0.0:
				attack_phase = AttackPhase.RETURNING
				_dispatch()
				changed.emit()
		AttackPhase.RETURNING:
			if _all_arrived():
				issue(Order.RALLY)


func set_raid_alert(active: bool) -> void:
	if _raid_alert == active:
		return
	_raid_alert = active
	if order == Order.DEFEND_PERIMETER:
		_dispatch()


func replan() -> void:
	for slot: int in _soldiers:
		if not _soldiers[slot].engaged:
			_resume_order(slot)


## Reserved for a future Follow order.
func follow_leader(_leader_position: Vector3) -> void:
	pass


func _all_arrived() -> bool:
	for soldier: SoldierAgent in _soldiers.values():
		if soldier.mustering or not soldier.has_arrived():
			return false
	return true


func _dispatch() -> void:
	for slot: int in _soldiers:
		var soldier: SoldierAgent = _soldiers[slot]
		if not soldier.mustering and not soldier.engaged:
			_resume_order(slot)


func _resume_order(slot: int) -> void:
	var soldier: SoldierAgent = _soldiers[slot]
	var target: Vector3 = rally_position(slot) if soldier.mustering else _target_for(slot)
	soldier.march_to(target, _routes)


func _target_for(slot: int) -> Vector3:
	match order:
		Order.DEFEND_CENTRE:
			# Form up in the forecourt between the console and the hall building,
			# clear of the front work stations.
			return _hall + Vector3(0.0, 0.0, -1.47) + _formation_offset(slot, 3.3, 1.76)
		Order.DEFEND_PERIMETER:
			if _raid_alert and raid_guard_point.is_finite():
				return raid_guard_point + _perimeter.basis * _formation_offset(slot, 2.6, 2.6)
			return _guard_post(slot)
		Order.ATTACK:
			if attack_phase != AttackPhase.RETURNING:
				return _flag + Vector3(0.0, 0.0, 2.0) + _formation_offset(slot, 2.6, 2.6)
	return rally_position(slot)


func _guard_post(slot: int) -> Vector3:
	# Give every slot its own arc away from the gate. Use room within that arc
	# to avoid rocks and buildings near the inner palisade.
	const GATE_CLEAR_ANGLE: float = 0.28
	var arc: float = (TAU - 2.0 * GATE_CLEAR_ANGLE) / _soldiers.size()
	var index: int = _soldiers.keys().find(slot)
	var angle: float = GATE_CLEAR_ANGLE + (index + 0.5) * arc
	for radius: float in [_guard_radius, _guard_radius + 0.24]:
		for offset: float in [0.0, -0.15, 0.15, -0.3, 0.3, -0.42, 0.42]:
			var on_ring: Vector3 = Vector3.BACK.rotated(Vector3.UP, angle + arc * offset) * radius
			var point: Vector3 = _perimeter * on_ring
			if _routes.is_walkable(point):
				return point
	return rally_position(slot)


func _formation_offset(slot: int, width: float, depth: float) -> Vector3:
	var columns: int = 4 if _capacity <= ArmyRoster.DEFAULT_CAP else 5
	var rows: int = ceili(float(_capacity) / columns)
	var column: int = slot % columns
	@warning_ignore("integer_division")
	var row: int = slot / columns
	var x_step: float = minf(0.86, width / (columns - 1))
	var z_step: float = minf(0.88, depth / maxi(1, rows - 1))
	return Vector3((column - (columns - 1) * 0.5) * x_step, 0.0, (row - (rows - 1) * 0.5) * z_step)

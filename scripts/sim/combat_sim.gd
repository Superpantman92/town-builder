class_name CombatSim
extends RefCounted
## Advances automatic attacks in fixed steps. The caller may supply world
## routing and strike visibility. On its own it fights on open ground.

const STEP: float = 1.0 / 60.0
const TIME_EPSILON: float = 0.0000001
const REPATH_SECONDS: float = 0.25
const REPATH_DISTANCE_SQUARED: float = 0.25 * 0.25

## (from: Vector3, to: Vector3) -> Array[Vector3]
var plan_route: Callable
## (from: Vector3, to: Vector3) -> bool
var can_strike: Callable

var _combatants: Dictionary[Combatant, bool] = {}
var _unspent_time: float = 0.0


func add_combatant(unit: Combatant) -> void:
	_combatants[unit] = true


func remove_combatant(unit: Combatant) -> void:
	_combatants.erase(unit)


func advance(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	_unspent_time += delta
	while _unspent_time + TIME_EPSILON >= STEP:
		_unspent_time -= STEP
		# A death listener can remove a combatant during an attack.
		for unit: Combatant in _combatants.keys():
			if _combatants.has(unit) and unit.attack != null and not unit.health.is_dead():
				_advance_attacker(unit)


func _advance_attacker(unit: Combatant) -> void:
	unit._cooldown_left = maxf(0.0, unit._cooldown_left - STEP)
	var target: Combatant
	if unit.select_target.is_valid():
		target = unit.select_target.call(unit)
	else:
		target = nearest_enemy(unit, unit.attack.aggro_radius)
	if target == null:
		if unit.engaged:
			unit._target_id = 0
			unit._pursuit.clear()
			unit._repath_left = 0.0
			unit.speed = 0.0
			unit.disengaged.emit()
		if unit.idle_destination.is_finite():
			_pursue(unit, unit.idle_destination)
		return

	if unit._target_id != target.get_instance_id():
		unit._target_id = target.get_instance_id()
		unit._pursuit.clear()
		unit._repath_left = 0.0
	if unit.position.distance_squared_to(target.position) <= unit.attack.reach ** 2.0 \
			and (not can_strike.is_valid() or can_strike.call(unit.position, target.position)):
		unit.speed = 0.0
		unit.face(target.position)
		unit._repath_left = 0.0
		if unit._cooldown_left <= TIME_EPSILON:
			unit._cooldown_left = maxf(unit.attack.cooldown, STEP)
			target.health.take_damage(unit.attack.damage)
			unit.attacked.emit(target.position)
	elif unit.move_speed > 0.0:
		_pursue(unit, target.position)


func nearest_enemy(unit: Combatant, radius: float, eligible: Callable = Callable()) -> Combatant:
	var nearest: Combatant
	var best_distance: float = radius ** 2.0
	for candidate: Combatant in _combatants:
		if candidate.faction == unit.faction or candidate.health.is_dead():
			continue
		if eligible.is_valid() and not eligible.call(candidate.position):
			continue
		var distance: float = unit.position.distance_squared_to(candidate.position)
		if distance <= best_distance and (nearest == null or distance < best_distance):
			nearest = candidate
			best_distance = distance
	return nearest


func _pursue(unit: Combatant, target: Vector3) -> void:
	# Ground troops pursue the target's ground position, even during a jump.
	var goal: Vector3 = Vector3(target.x, unit.position.y, target.z)
	unit._repath_left -= STEP
	if unit._repath_left <= TIME_EPSILON and (unit._pursuit.is_empty()
			or unit._pursuit_goal.distance_squared_to(goal) >= REPATH_DISTANCE_SQUARED):
		unit._pursuit_goal = goal
		if unit.plan_pursuit.is_valid():
			unit._pursuit = unit.plan_pursuit.call(unit.position, goal)
		elif plan_route.is_valid():
			unit._pursuit = plan_route.call(unit.position, goal)
		else:
			unit._pursuit = [goal]
		unit._repath_left = REPATH_SECONDS
	unit.move_along(unit._pursuit, STEP)

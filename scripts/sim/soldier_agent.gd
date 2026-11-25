class_name SoldierAgent
extends Combatant
## Route and locomotion state for a foot or ranged soldier.

const WALK_SPEED: float = 4.0

var mustering: bool = true
var destination: Vector3
var _route: Array[Vector3] = []


func _init(spawn: Vector3, max_hp: int, profile: CombatAttack) -> void:
	super(spawn, Faction.TOWN, max_hp, profile, WALK_SPEED)
	destination = spawn


func march_to(target: Vector3, routes: ArmyYardRoutes) -> void:
	destination = target
	if position.is_equal_approx(target):
		_route.clear()
	else:
		_route = routes.plan(position, target)


func remaining_route() -> Array[Vector3]:
	return _route.duplicate()


func has_arrived() -> bool:
	return not engaged and _route.is_empty() and position.is_equal_approx(destination)


func advance(delta: float) -> void:
	if not engaged:
		move_along(_route, delta)

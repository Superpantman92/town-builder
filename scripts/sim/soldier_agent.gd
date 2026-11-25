class_name SoldierAgent
extends RefCounted
## Route and locomotion state for a foot or ranged soldier.

const WALK_SPEED: float = 4.0

var position: Vector3
var facing: float = 0.0
var speed: float = 0.0
var mustering: bool = true
var destination: Vector3
var _route: Array[Vector3] = []


func _init(spawn: Vector3) -> void:
	position = spawn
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
	return _route.is_empty() and position.is_equal_approx(destination)


func advance(delta: float) -> void:
	var distance_left: float = WALK_SPEED * delta
	speed = 0.0
	while distance_left > 0.0 and not _route.is_empty():
		var next: Vector3 = _route[0]
		var direction: Vector3 = next - position
		var distance: float = direction.length()
		if distance > 0.001:
			facing = atan2(direction.x, direction.z)
		if distance > distance_left:
			position += direction * (distance_left / distance)
			distance_left = 0.0
		else:
			position = next
			distance_left -= distance
			_route.pop_front()
	if delta > 0.0:
		speed = (WALK_SPEED * delta - distance_left) / delta

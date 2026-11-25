class_name Combatant
extends RefCounted
## Scene-free health and movement state for someone who can join combat.

signal attacked(target_position: Vector3)
signal disengaged()

enum Faction { TOWN, HOSTILE }

var faction: Faction
var health: Health
## Null for units whose attacks are driven outside the sim, such as the leader.
var attack: CombatAttack
var move_speed: float
## Optional encounter rules. Defaults use the shared combat routing and aggro.
var select_target: Callable
var plan_pursuit: Callable
var idle_destination: Vector3 = Vector3.INF

var position: Vector3
var facing: float = 0.0
var speed: float = 0.0
var engaged: bool:
	get: return _target_id != 0

var _target_id: int = 0
var _cooldown_left: float = 0.0
var _pursuit: Array[Vector3] = []
var _pursuit_goal: Vector3
var _repath_left: float = 0.0


func _init(start: Vector3, side: Faction, max_hp: int, profile: CombatAttack = null,
		walk_speed: float = 0.0) -> void:
	position = start
	faction = side
	health = Health.new(max_hp)
	attack = profile
	move_speed = walk_speed


func face(point: Vector3) -> void:
	var direction: Vector3 = point - position
	if Vector2(direction.x, direction.z).length_squared() > 0.000001:
		facing = atan2(direction.x, direction.z)


func move_along(route: Array[Vector3], delta: float) -> void:
	var budget: float = move_speed * delta
	var remaining: float = budget
	while remaining > 0.0 and not route.is_empty():
		var next: Vector3 = route[0]
		var distance: float = position.distance_to(next)
		face(next)
		if distance > remaining:
			position = position.move_toward(next, remaining)
			remaining = 0.0
		else:
			position = route.pop_front()
			remaining -= distance
	speed = (budget - remaining) / delta if delta > 0.0 else 0.0

class_name PeasantWorker
extends CharacterBody3D
## Presentation for one `WorkerAgent`: walks the body, swings the axe, carries a log.
##
## The agent owns the rules. This node only steers toward the agent's current
## waypoint with real collision and reports where the body ended up.

@export var walk_speed: float = 2.4
@export var turn_speed: float = 8.0
@export var gravity: float = 18.0
@export var chop_swings_per_second: float = 2.5

@onready var visual: Node3D = $Visual
@onready var axe_arm: Node3D = $Visual/AxeArm
@onready var carried_log: Node3D = $Visual/CarriedLog

var agent: WorkerAgent


func bind(worker_agent: WorkerAgent) -> void:
	agent = worker_agent
	agent.position = global_position


func _physics_process(delta: float) -> void:
	if agent == null:
		return
	var direction: Vector3 = Vector3.ZERO
	if agent.is_walking():
		var to_target: Vector3 = agent.current_waypoint() - global_position
		to_target.y = 0.0
		if to_target.length() > 0.05:
			direction = to_target.normalized()
	velocity.x = direction.x * walk_speed
	velocity.z = direction.z * walk_speed
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta
	move_and_slide()
	agent.position = global_position
	_update_visual(direction, delta)


func _update_visual(direction: Vector3, delta: float) -> void:
	var facing: Vector3 = direction
	if agent.task == WorkerAgent.Task.CHOP and agent.target_tree != null:
		facing = agent.target_tree.position - global_position
	facing.y = 0.0
	if facing.length() > 0.01:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(facing.x, facing.z), delta * turn_speed)
	carried_log.visible = agent.carried_wood > 0
	if agent.task == WorkerAgent.Task.CHOP:
		var swing: float = absf(sin(agent.task_time * PI * chop_swings_per_second))
		axe_arm.rotation.x = lerpf(-2.4, -0.7, swing)
	else:
		axe_arm.rotation.x = lerp_angle(axe_arm.rotation.x, 0.0, delta * turn_speed)

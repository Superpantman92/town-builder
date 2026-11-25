class_name PeasantWorker
extends CharacterBody3D
## Presentation for one `WorkerAgent`: walks the body, swings the axe, carries a log.
##
## The agent owns the rules. This node only steers toward the agent's current
## waypoint with real collision and reports where the body ended up.

@export var walk_speed: float = 2.4
@export var turn_speed: float = 8.0
@export var gravity: float = 18.0
@export_range(0.1, 30.0, 0.1, "or_greater", "suffix:s")
var chop_seconds: float = WorkerAgent.DEFAULT_CHOP_SECONDS
@export_range(0.1, 30.0, 0.1, "or_greater", "suffix:s")
var buck_seconds: float = WorkerAgent.DEFAULT_BUCK_SECONDS
@export_range(1, 12) var carry_bundle_size: int = WorkerAgent.DEFAULT_CARRY_BUNDLE_SIZE
@export var chop_swings_per_second: float = 2.5

@onready var visual: CharacterVisual = $Visual

var agent: WorkerAgent

const MASON_SHIRT: Color = Color(0.43, 0.46, 0.5)
const MASON_HAT: Color = Color(0.78, 0.76, 0.7)


func bind(worker_agent: WorkerAgent) -> void:
	agent = worker_agent
	agent.position = global_position
	agent.chop_seconds = chop_seconds
	agent.buck_seconds = buck_seconds
	agent.carry_bundle_size = carry_bundle_size
	if agent.is_mason():
		# Stonemasons: same body, a slate smock and a dusty cap (#49).
		visual.shirt_color = MASON_SHIRT
		visual.hat_color = MASON_HAT
		visual.apply_look()


func _physics_process(delta: float) -> void:
	if agent == null:
		return
	var direction: Vector3 = Vector3.ZERO
	var speed: float = 0.0
	if agent.is_walking():
		var to_target: Vector3 = agent.current_waypoint() - global_position
		to_target.y = 0.0
		direction = to_target.normalized()
		speed = minf(walk_speed, to_target.length() / delta)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta
	move_and_slide()
	agent.position = global_position
	_update_visual(direction, delta)


func _update_visual(direction: Vector3, delta: float) -> void:
	var facing: Vector3 = direction
	if agent.is_mining() and agent.target_rock != null:
		facing = agent.target_rock.position - global_position
	elif agent.is_chopping() and agent.target_tree != null:
		if agent.task == WorkerAgent.Task.BUCK:
			facing = agent.target_tree.buck_target() - global_position
		else:
			facing = agent.target_tree.position + agent.target_tree.trunk_center_offset - global_position
	facing.y = 0.0
	if facing.length() > 0.01:
		var turn_weight: float = minf(delta * turn_speed, 1.0)
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(facing.x, facing.z), turn_weight)
	visual.carrying = agent.is_carrying()
	visual.carrying_stone = agent.carried_stone > 0 or agent.carried_slabs > 0
	visual.carrying_plank = agent.carried_planks > 0
	visual.chopping = agent.is_chopping() or agent.is_building() or agent.is_sawing() or agent.is_mining()
	if visual.chopping:
		visual.chop_swing = absf(sin(agent.task_time * PI * chop_swings_per_second))
	visual.update_motion(Vector2(velocity.x, velocity.z).length(), delta)
	var tilt: float = PI * 0.5 if agent.task == WorkerAgent.Task.KNOCKED_DOWN else 0.0
	visual.rig.rotation.z = move_toward(visual.rig.rotation.z, tilt, 9.0 * delta)

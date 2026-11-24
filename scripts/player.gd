class_name Player
extends CharacterBody3D
## Third-person town leader movement: simple and readable.
##
## Movement is relative to the camera rig, which the mouse orbits around the
## player. The visual body turns to face the direction the player is moving and
## plays a walk or run cycle from the horizontal speed.

@export var walk_speed: float = 4.5
@export var sprint_speed: float = 7.5
@export var turn_speed: float = 10.0
@export var gravity: float = 18.0
@export var mouse_sensitivity: float = 0.0025
@export var min_pitch_degrees: float = -40.0
@export var max_pitch_degrees: float = 70.0
@export var fall_reset_y: float = -15.0

@onready var camera_rig: Node3D = $CameraRig
@onready var camera_pitch: Node3D = $CameraRig/CameraPitch
@onready var visual: CharacterVisual = $Visual

var spawn_position: Vector3


func _ready() -> void:
	spawn_position = global_position
	visual.run_threshold = (walk_speed + sprint_speed) * 0.5


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		camera_rig.rotate_y(-motion.relative.x * mouse_sensitivity)
		var pitch_min := deg_to_rad(min_pitch_degrees)
		var pitch_max := deg_to_rad(max_pitch_degrees)
		camera_pitch.rotation.x = clampf(
			camera_pitch.rotation.x - motion.relative.y * mouse_sensitivity, pitch_min, pitch_max
		)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func movement_direction() -> Vector3:
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis := camera_rig.global_transform.basis
	var forward := Vector3(basis.z.x, 0.0, basis.z.z).normalized()
	var right := Vector3(basis.x.x, 0.0, basis.x.z).normalized()
	var direction := right * input_vector.x + forward * input_vector.y
	if direction.length() > 1.0:
		direction = direction.normalized()
	return direction


func _physics_process(delta: float) -> void:
	var direction := movement_direction()
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed

	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta

	move_and_slide()

	if direction.length() > 0.01:
		var target_angle := atan2(direction.x, direction.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_angle, delta * turn_speed)
	visual.update_motion(horizontal_speed(), delta)

	reset_if_fallen()


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func reset_if_fallen() -> void:
	if global_position.y < fall_reset_y:
		global_position = spawn_position
		velocity = Vector3.ZERO

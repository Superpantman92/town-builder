class_name Player
extends CharacterBody3D
## Third-person town leader movement: simple and readable.
##
## Movement is relative to the camera rig, which the mouse orbits around the
## player. The visual body turns to face the direction the player is moving and
## plays a walk or run cycle from the horizontal speed.

const DROPPED_LOG_SCENE: PackedScene = preload("res://scenes/props/dropped_log.tscn")
const DROPPED_STONE_SCENE: PackedScene = preload("res://scenes/props/stone_chunk.tscn")
## How long the mining strike swing holds the chopping pose after each hit.
const MINING_SWING_SECONDS: float = 0.22

@export var walk_speed: float = 4.5
@export var sprint_speed: float = 7.5
@export var turn_speed: float = 10.0
@export var gravity: float = 18.0
@export_range(0.6, 0.8, 0.01, "suffix:m") var jump_height: float = 0.7
@export var mouse_sensitivity: float = 0.0025
@export var min_pitch_degrees: float = -40.0
@export var max_pitch_degrees: float = 70.0
@export var fall_reset_y: float = -15.0
## How many logs the player can carry at once.
@export var carry_capacity: int = 1

@onready var camera_rig: Node3D = $CameraRig
@onready var camera_pitch: Node3D = $CameraRig/CameraPitch
@onready var visual: CharacterVisual = $Visual
@onready var pickup_sound: AudioStreamPlayer3D = $PickupSound
@onready var place_sound: AudioStreamPlayer3D = $PlaceSound

## True only once the sword has fully finished drawing. Fires `sword_drawn_changed`.
var is_sword_drawn: bool:
	get: return visual.is_sword_drawn

signal sword_drawn_changed(is_drawn: bool)

var spawn_position: Vector3
var carried_wood: int = 0
var carried_stone: int = 0
var interactor: Interactor = Interactor.new()
## Negative while idle; counts up through `MINING_SWING_SECONDS` after a strike.
var _mining_swing_time: float = -1.0


func _ready() -> void:
	spawn_position = global_position
	visual.run_threshold = (walk_speed + sprint_speed) * 0.5
	visual.sword_drawn_changed.connect(func(is_drawn: bool) -> void: sword_drawn_changed.emit(is_drawn))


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
	elif event.is_action_pressed("draw_sword") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		try_draw_sword()
	elif event.is_action_pressed("sheathe_sword") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		visual.try_sheathe_sword()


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
		if Input.is_action_just_pressed("jump"):
			# move_and_slide uses this velocity for the entire first step.
			velocity.y = sqrt(2.0 * gravity * jump_height) - gravity * delta * 0.5
		else:
			velocity.y = 0.0
	else:
		velocity.y -= gravity * delta

	move_and_slide()

	if direction.length() > 0.01:
		var target_angle := atan2(direction.x, direction.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_angle, delta * turn_speed)
	_update_mining_swing(delta)
	visual.update_motion(horizontal_speed(), delta, not is_on_floor())

	reset_if_fallen()

	interactor.update_target(self, get_viewport().get_camera_3d())
	if Input.is_action_just_pressed("interact"):
		try_interact()
	elif Input.is_action_pressed("interact"):
		_try_interact_held(delta)


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func reset_if_fallen() -> void:
	if global_position.y < fall_reset_y:
		global_position = spawn_position
		velocity = Vector3.ZERO


func is_carrying() -> bool:
	return carried_wood > 0 or carried_stone > 0


func can_carry_more() -> bool:
	return carried_wood + carried_stone < carry_capacity


## Carrying wood or stone takes both hands, so drawing is blocked while
## carrying and the wheel input is simply ignored (nothing is dropped for this).
func try_draw_sword() -> bool:
	if is_carrying():
		return false
	return visual.try_draw_sword()


## Called by an `Interactable` ground log or pile when the player takes one.
func pick_up_log() -> void:
	carried_wood += 1
	visual.carrying = is_carrying()
	visual.carrying_stone = false
	visual.force_sheathe_sword()
	pickup_sound.play()


## Called by an `Interactable` pile (or the player's own drop) to let go of
## one log. Returns how many were actually dropped (0 with empty hands).
func drop_log() -> int:
	if carried_wood <= 0:
		return 0
	carried_wood -= 1
	visual.carrying = is_carrying()
	place_sound.play()
	return 1


## Called by a `MineableRock`'s chunk, or a ground chunk, when the player
## takes one. Reuses the log carry pose with a stone mesh.
func pick_up_stone() -> void:
	carried_stone += 1
	visual.carrying = is_carrying()
	visual.carrying_stone = true
	visual.force_sheathe_sword()
	pickup_sound.play()


## Returns how many chunks were actually dropped (0 with empty hands).
func drop_stone() -> int:
	if carried_stone <= 0:
		return 0
	carried_stone -= 1
	visual.carrying = is_carrying()
	visual.carrying_stone = carried_stone > 0
	place_sound.play()
	return 1


## Called by a `MineableRock` on every landed strike; mining takes both hands
## just like picking up wood, so it auto-sheathes the sword too.
func play_mining_strike() -> void:
	visual.force_sheathe_sword()
	_mining_swing_time = 0.0


func _update_mining_swing(delta: float) -> void:
	if _mining_swing_time < 0.0:
		return
	_mining_swing_time += delta
	visual.chopping = true
	visual.chop_swing = clampf(_mining_swing_time / MINING_SWING_SECONDS, 0.0, 1.0)
	if _mining_swing_time >= MINING_SWING_SECONDS:
		_mining_swing_time = -1.0
		visual.chopping = false


## The HUD prompt for whatever `E` would currently do, or "" when there is
## nothing to do.
func current_prompt_text() -> String:
	var target: Node = interactor.current_target
	if target != null:
		return target.call("prompt_text", self) as String
	if carried_stone > 0:
		return "[E] Drop stone"
	return "[E] Drop log" if is_carrying() else ""


func try_interact() -> void:
	var target: Node = interactor.current_target
	if target != null:
		target.call("interact", self)
		return
	if is_carrying():
		_drop_at_feet()


## While `E` is held, a target that supports continuous strikes (a
## `MineableRock`) keeps hitting at its own cooldown; tap-to-pick-up targets
## do not define this method, so holding `E` over them is a no-op.
func _try_interact_held(delta: float) -> void:
	var target: Node = interactor.current_target
	if target != null and target.has_method("interact_held"):
		target.call("interact_held", self, delta)


func _drop_at_feet() -> void:
	var ground: Dictionary = CarryItem.ground_below(self, fall_reset_y)
	if ground.is_empty():
		return
	if carried_stone > 0:
		if drop_stone() <= 0:
			return
		var dropped_stone: Node3D = DROPPED_STONE_SCENE.instantiate() as Node3D
		get_parent().add_child(dropped_stone)
		dropped_stone.global_position = ground["position"]
		return
	if drop_log() <= 0:
		return
	var dropped: Node3D = DROPPED_LOG_SCENE.instantiate() as Node3D
	get_parent().add_child(dropped)
	dropped.global_position = ground["position"]

class_name Sword
extends Node3D
## Placeholder leader sword: a box blade, crossguard, and grip that travels
## between a hip scabbard and the right hand on a short draw/sheathe lerp.
##
## The owner (`CharacterVisual`) calls `update(delta)` every physics frame.
## `is_sword_drawn` is true only once the draw has fully finished; combat can
## connect to `drawn_state_changed` later without touching this state machine.

signal drawn_state_changed(is_drawn: bool)

enum State { SHEATHED, DRAWING, DRAWN, SHEATHING }

@export var draw_seconds: float = 0.35
@export var sheathe_seconds: float = 0.35

@onready var hip_socket: Node3D = $"../HipSocket"
@onready var hand_socket: Node3D = $"../ArmRight/Hand"
@onready var draw_sound: AudioStreamPlayer3D = $DrawSound
@onready var sheathe_sound: AudioStreamPlayer3D = $SheatheSound

var state: State = State.SHEATHED
var _progress: float = 0.0

var is_sword_drawn: bool:
	get: return state == State.DRAWN


func _ready() -> void:
	_apply_transform()


## Starts the draw animation. No-op (returns false) unless fully sheathed.
func start_draw() -> bool:
	if state != State.SHEATHED:
		return false
	state = State.DRAWING
	_progress = 0.0
	draw_sound.play()
	return true


## Starts the sheathe animation. No-op (returns false) unless fully drawn.
func start_sheathe() -> bool:
	if state != State.DRAWN:
		return false
	state = State.SHEATHING
	_progress = 0.0
	sheathe_sound.play()
	return true


## Snaps straight to sheathed, skipping any in-progress draw or sheathe.
## Used when the leader picks up wood and needs both hands free immediately.
func force_sheathe() -> void:
	if state == State.SHEATHED:
		return
	state = State.SHEATHED
	_progress = 0.0
	_apply_transform()
	drawn_state_changed.emit(false)


func update(delta: float) -> void:
	match state:
		State.DRAWING:
			_progress = minf(_progress + delta / draw_seconds, 1.0)
			if _progress >= 1.0:
				state = State.DRAWN
				drawn_state_changed.emit(true)
		State.SHEATHING:
			_progress = minf(_progress + delta / sheathe_seconds, 1.0)
			if _progress >= 1.0:
				state = State.SHEATHED
				drawn_state_changed.emit(false)
	_apply_transform()


func _apply_transform() -> void:
	var t: float = 0.0
	match state:
		State.SHEATHED:
			t = 0.0
		State.DRAWN:
			t = 1.0
		State.DRAWING:
			t = _progress
		State.SHEATHING:
			t = 1.0 - _progress
	global_transform = hip_socket.global_transform.interpolate_with(hand_socket.global_transform, t)

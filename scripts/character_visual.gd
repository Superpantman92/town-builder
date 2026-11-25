class_name CharacterVisual
extends Node3D
## Shared chunky low-poly humanoid: head, torso, arms, legs, and a procedural
## walk / run / idle cycle.
##
## Owners call `update_motion()` every physics frame with their horizontal
## speed. Clothes are recoloured from the exported colours so the town leader
## and the peasants can share this one scene. The peasant also drives the
## `chopping` / `chop_swing` and `carrying` poses. The leader's placeholder
## `Sword` (see `scripts/sword.gd`) travels between a hip scabbard and the
## right hand; `show_sword` keeps it off the peasants.

enum Locomotion { IDLE, WALK, RUN }
enum HatStyle { NONE, STRAW, CROWN }

const LANDING_SECONDS: float = 0.15
## How long the sword-attack stub arcs the right arm out and back.
const SWORD_SWING_SECONDS: float = 0.22

@export_group("Look")
@export var skin_color: Color = Color(0.93, 0.74, 0.58)
@export var shirt_color: Color = Color(0.26, 0.46, 0.64)
@export var pants_color: Color = Color(0.36, 0.27, 0.2)
@export var boot_color: Color = Color(0.22, 0.15, 0.1)
@export var hat_color: Color = Color(0.95, 0.75, 0.2)
@export var cape_color: Color = Color(0.7, 0.18, 0.16)
@export var hat_style: HatStyle = HatStyle.NONE
@export var show_cape: bool = false
@export var show_axe: bool = false
@export var show_sword: bool = false

@export_group("Motion")
## Below this horizontal speed (m/s) the character stands idle.
@export var move_threshold: float = 0.2
## At or above this horizontal speed (m/s) the cycle switches to a run.
@export var run_threshold: float = 6.0
## Metres travelled per full stride cycle; ties the legs to the ground speed.
@export var walk_stride: float = 1.5
@export var run_stride: float = 2.1
@export var walk_swing: float = 0.55
@export var run_swing: float = 0.9
@export var walk_bob: float = 0.04
@export var run_bob: float = 0.08
@export var run_lean: float = 0.12
@export var blend_speed: float = 10.0
## Right arm rest angle (radians) while the sword is drawn, drawing, or sheathing.
@export var sword_ready_pose: float = -1.0

## Set by the owner: true while the axe is swinging.
var chopping: bool = false
## 0 = axe raised overhead, 1 = axe struck down. Only used while `chopping`.
var chop_swing: float = 0.0
## Set by the owner: true while a log or stone chunk is held.
var carrying: bool = false
## Set by the owner: which carried mesh to show while `carrying` is true.
var carrying_stone: bool = false

## True only once the sword has fully finished drawing. Fires `sword_drawn_changed`.
var is_sword_drawn: bool:
	get: return sword.is_sword_drawn

## True for the brief duration of a sword-attack stub. No damage or hit detection.
var is_sword_swinging: bool:
	get: return _sword_swing_time >= 0.0

signal sword_drawn_changed(is_drawn: bool)

var locomotion: Locomotion = Locomotion.IDLE
var stride_phase: float = 0.0
var _move_weight: float = 0.0
var _amplitude: float = 0.0
var _idle_time: float = 0.0
var _was_airborne: bool = false
var _landing_time: float = 0.0
## Negative while idle; counts up through `SWORD_SWING_SECONDS` after a swing.
var _sword_swing_time: float = -1.0

@onready var rig: Node3D = $Rig
@onready var leg_left: Node3D = $Rig/LegLeft
@onready var leg_right: Node3D = $Rig/LegRight
@onready var arm_left: Node3D = $Rig/ArmLeft
@onready var arm_right: Node3D = $Rig/ArmRight
@onready var axe: Node3D = $Rig/ArmRight/Axe
@onready var carried_log: Node3D = $Rig/CarriedLog
@onready var carried_stone: Node3D = $Rig/CarriedStone
@onready var straw_hat: Node3D = $Rig/StrawHat
@onready var crown: Node3D = $Rig/Crown
@onready var cape: Node3D = $Rig/Cape
@onready var sword: Sword = $Rig/Sword


func _ready() -> void:
	apply_look()
	sword.drawn_state_changed.connect(func(is_drawn: bool) -> void: sword_drawn_changed.emit(is_drawn))


## Starts the draw animation. Returns false (no-op) if not fully sheathed.
func try_draw_sword() -> bool:
	return sword.start_draw()


## Starts the sheathe animation. Returns false (no-op) if not fully drawn.
func try_sheathe_sword() -> bool:
	return sword.start_sheathe()


## Snaps straight to sheathed, skipping any in-progress draw or sheathe.
func force_sheathe_sword() -> void:
	sword.force_sheathe()


## Starts the sword-attack stub: a short right-arm arc, no damage or hit
## detection. Only meaningful while `is_sword_drawn` is true.
func play_sword_swing() -> void:
	_sword_swing_time = 0.0


func apply_look() -> void:
	_tint($Rig/Head, skin_color)
	_tint($Rig/Torso, shirt_color)
	_tint($Rig/Hips, pants_color)
	_tint($Rig/LegLeft/Leg, pants_color)
	_tint($Rig/Belt, boot_color)
	_tint($Rig/LegLeft/Boot, boot_color)
	_tint($Rig/StrawHat/Brim, hat_color)
	_tint($Rig/Crown/Band, hat_color)
	_tint($Rig/Cape, cape_color)
	straw_hat.visible = hat_style == HatStyle.STRAW
	crown.visible = hat_style == HatStyle.CROWN
	cape.visible = show_cape
	axe.visible = show_axe
	sword.visible = show_sword
	carried_log.visible = carrying and not carrying_stone
	carried_stone.visible = carrying and carrying_stone


## Picks idle, walk, or run from a horizontal speed in metres per second.
func locomotion_for_speed(horizontal_speed: float) -> Locomotion:
	if horizontal_speed < move_threshold:
		return Locomotion.IDLE
	if horizontal_speed >= run_threshold:
		return Locomotion.RUN
	return Locomotion.WALK


func is_moving() -> bool:
	return locomotion != Locomotion.IDLE


## Advances the limb cycle. Call once per physics frame.
func update_motion(horizontal_speed: float, delta: float, airborne: bool = false) -> void:
	sword.update(delta)
	var sword_swing_progress: float = -1.0
	if _sword_swing_time >= 0.0:
		_sword_swing_time += delta
		sword_swing_progress = clampf(_sword_swing_time / SWORD_SWING_SECONDS, 0.0, 1.0)
		if _sword_swing_time >= SWORD_SWING_SECONDS:
			_sword_swing_time = -1.0
	locomotion = locomotion_for_speed(horizontal_speed)
	var running: bool = locomotion == Locomotion.RUN
	var blend: float = clampf(delta * blend_speed, 0.0, 1.0)
	if is_moving():
		var stride: float = run_stride if running else walk_stride
		stride_phase = fmod(stride_phase + horizontal_speed * delta / stride * TAU, TAU)
	_move_weight = move_toward(_move_weight, 1.0 if is_moving() else 0.0, blend)
	_amplitude = lerpf(_amplitude, run_swing if running else walk_swing, blend)
	_idle_time += delta

	var swing: float = sin(stride_phase) * _amplitude * _move_weight
	var bob: float = run_bob if running else walk_bob
	rig.position.y = absf(sin(stride_phase)) * bob * _move_weight
	var lean: float = run_lean if running else 0.0
	if airborne:
		_landing_time = 0.0
		swing = 0.0
		rig.position.y = 0.0
		lean = 0.08
	elif _was_airborne:
		_landing_time = LANDING_SECONDS
	else:
		_landing_time = maxf(0.0, _landing_time - delta)
	_was_airborne = airborne
	var landing_weight: float = _landing_time / LANDING_SECONDS
	leg_left.rotation.x = -0.4 if airborne else lerpf(-swing, -0.45, landing_weight)
	leg_right.rotation.x = 0.28 if airborne else lerpf(swing, 0.45, landing_weight)
	rig.position.y = lerpf(rig.position.y, -0.08, landing_weight)
	rig.rotation.x = lerpf(rig.rotation.x, lean + 0.18 * landing_weight, blend)

	var breathe: float = sin(_idle_time * 2.0) * 0.03 * (1.0 - _move_weight)
	var left_target: float = swing * 0.8 + breathe
	var right_target: float = -swing * 0.8 + breathe
	if carrying:
		left_target = -1.25
		right_target = -1.25
	if chopping:
		left_target = -0.9
	arm_left.rotation.x = lerp_angle(arm_left.rotation.x, left_target, blend)
	var sword_busy: bool = show_sword and sword.state != Sword.State.SHEATHED
	if chopping:
		arm_right.rotation.x = lerpf(-2.4, -0.7, chop_swing)
	elif sword_swing_progress >= 0.0:
		arm_right.rotation.x = lerpf(sword_ready_pose, sword_ready_pose - 1.6, sin(sword_swing_progress * PI))
	elif sword_busy:
		arm_right.rotation.x = lerp_angle(arm_right.rotation.x, sword_ready_pose, blend)
	else:
		arm_right.rotation.x = lerp_angle(arm_right.rotation.x, right_target, blend)
	carried_log.visible = carrying and not carrying_stone
	carried_stone.visible = carrying and carrying_stone


func _tint(node: Node, color: Color) -> void:
	var mesh_instance: MeshInstance3D = node as MeshInstance3D
	var material: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
	material.albedo_color = color

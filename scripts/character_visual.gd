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
# The first pose puts the hand on the hilt at the right hip (`HipSocket`);
# keep it in sync with that node's position. The second lifts the
# blade out and away from the cape before the wrist turns into the ready pose.
const SWORD_GRASP: Vector3 = Vector3(0.3487, 0.0, -0.1002)
const SWORD_LIFT: Vector3 = Vector3(0.98, 0.0, 1.90)

@export_group("Look")
@export var skin_color: Color = Color(0.93, 0.74, 0.58)
@export var shirt_color: Color = Color(0.26, 0.46, 0.64)
@export var pants_color: Color = Color(0.36, 0.27, 0.2)
@export var boot_color: Color = Color(0.22, 0.15, 0.1)
@export var hat_color: Color = Color(0.95, 0.75, 0.2)
@export var cape_color: Color = Color(0.7, 0.18, 0.16)
@export var hair_color: Color = Color(0.36, 0.22, 0.12)
## Collar, cuffs, hem and placket.
@export var trim_color: Color = Color(0.62, 0.48, 0.3)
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
## Right arm rest angle (radians) while the sword is drawn.
@export var sword_ready_pose: float = -1.0

## Set by the owner: true while the axe is swinging.
var chopping: bool = false
## 0 = axe raised overhead, 1 = axe struck down. Only used while `chopping`.
var chop_swing: float = 0.0
## Set by the owner: true while a log or stone chunk is held.
var carrying: bool = false
## Set by the owner: which carried mesh to show while `carrying` is true.
var carrying_stone: bool = false
## Set by the owner: show a sawn plank instead of a log (ignored with `carrying_stone`).
var carrying_tool: bool = false
var carrying_weapon: bool = false
var carrying_gold_pouch: bool = false
var carrying_plank: bool = false
enum IronCargo { NONE, ORE, INGOT }
var iron_cargo: IronCargo = IronCargo.NONE

## True only once the sword has fully finished drawing. Fires `sword_drawn_changed`.
var is_sword_drawn: bool:
	get: return sword.is_sword_drawn

## True through the wind-up, arc, and recovery.
var is_sword_swinging: bool:
	get: return sword.is_swinging

signal sword_drawn_changed(is_drawn: bool)

var locomotion: Locomotion = Locomotion.IDLE
var stride_phase: float = 0.0
var _move_weight: float = 0.0
var _amplitude: float = 0.0
var _idle_time: float = 0.0
var _was_airborne: bool = false
var _landing_time: float = 0.0
var _draw_start_pose: Vector3

@onready var rig: Node3D = $Rig
@onready var leg_left: Node3D = $Rig/LegLeft
@onready var leg_right: Node3D = $Rig/LegRight
@onready var arm_left: Node3D = $Rig/ArmLeft
@onready var arm_right: Node3D = $Rig/ArmRight
@onready var axe: Node3D = $Rig/ArmRight/Axe
@onready var carried_log: Node3D = $Rig/CarriedLog
@onready var carried_stone: Node3D = $Rig/CarriedStone
@onready var carried_plank: Node3D = $Rig/CarriedPlank
@onready var carried_ore: Node3D = $Rig/CarriedOre
@onready var carried_tool: Node3D = $Rig/CarriedTool
@onready var carried_weapon: Node3D = $Rig/CarriedWeapon
@onready var carried_gold_pouch: Node3D = $Rig/CarriedGoldPouch
@onready var carried_ingot: Node3D = $Rig/CarriedIngot
@onready var straw_hat: Node3D = $Rig/StrawHat
@onready var crown: Node3D = $Rig/Crown
@onready var cape: Node3D = $Rig/Cape
@onready var scabbard: Node3D = $Rig/HipSocket/Scabbard
@onready var sword: Sword = $Rig/Sword


func _ready() -> void:
	apply_look()
	sword.drawn_state_changed.connect(func(is_drawn: bool) -> void: sword_drawn_changed.emit(is_drawn))


## Starts the draw animation. Returns false (no-op) if not fully sheathed.
func try_draw_sword() -> bool:
	if not show_sword or carrying or not sword.start_draw():
		return false
	_draw_start_pose = arm_right.rotation
	return true


## Starts the sheathe animation. Returns false (no-op) if not fully drawn.
func try_sheathe_sword() -> bool:
	return sword.start_sheathe()


## Snaps straight to sheathed, skipping any in-progress draw or sheathe.
func force_sheathe_sword() -> void:
	sword.force_sheathe()


func play_sword_swing() -> bool:
	return show_sword and not carrying and sword.start_slash()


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
	_tint($Rig/Hair, hair_color)
	_tint($Rig/Collar, trim_color)
	straw_hat.visible = hat_style == HatStyle.STRAW
	crown.visible = hat_style == HatStyle.CROWN
	cape.visible = show_cape
	axe.visible = show_axe
	sword.visible = show_sword
	scabbard.visible = show_sword
	_show_carried_mesh()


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
	var rest_pose: Vector3 = Vector3(right_target, 0.0, 0.08)
	if show_sword and sword.state != Sword.State.SHEATHED:
		arm_right.rotation = _sword_arm_pose(rest_pose)
	elif chopping:
		arm_right.rotation = Vector3(lerpf(-2.4, -0.7, chop_swing), 0.0, 0.08)
	else:
		arm_right.rotation = arm_right.rotation.lerp(rest_pose, blend)
	if show_sword:
		sword.update_pose()
	_show_carried_mesh()


func _sword_arm_pose(rest_pose: Vector3) -> Vector3:
	var ready: Vector3 = Vector3(sword_ready_pose, 0.42, 0.30)
	if sword.is_swinging:
		var yaw: float = sword.slash_yaw
		var sweep: Vector3 = Vector3(-1.36 - 0.15 * sin(yaw), yaw * 0.73, 0.19)
		return ready.lerp(sweep, sword.slash_pose_weight)
	if sword.is_sword_drawn:
		return ready

	var progress: float = sword.transfer_progress
	if progress < Sword.GRASP_PROGRESS:
		var start: Vector3 = _draw_start_pose if sword.state == Sword.State.DRAWING else rest_pose
		return start.lerp(SWORD_GRASP, smoothstep(0.0, Sword.GRASP_PROGRESS, progress))
	if progress < Sword.LIFT_PROGRESS:
		return SWORD_GRASP.lerp(SWORD_LIFT, smoothstep(Sword.GRASP_PROGRESS, Sword.LIFT_PROGRESS, progress))
	return SWORD_LIFT.lerp(ready, smoothstep(Sword.LIFT_PROGRESS, 1.0, progress))


func _tint(node: Node, color: Color) -> void:
	var mesh_instance: MeshInstance3D = node as MeshInstance3D
	var material: StandardMaterial3D = mesh_instance.material_override as StandardMaterial3D
	material.albedo_color = color


func _show_carried_mesh() -> void:
	carried_log.visible = carrying and not carrying_stone and not carrying_plank \
		and not carrying_tool and not carrying_weapon and not carrying_gold_pouch and iron_cargo == IronCargo.NONE
	carried_stone.visible = carrying and carrying_stone
	carried_plank.visible = carrying and carrying_plank and not carrying_stone
	carried_ore.visible = carrying and iron_cargo == IronCargo.ORE
	carried_tool.visible = carrying and carrying_tool
	carried_weapon.visible = carrying and carrying_weapon
	carried_gold_pouch.visible = carrying and carrying_gold_pouch
	carried_ingot.visible = carrying and iron_cargo == IronCargo.INGOT

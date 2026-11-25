class_name Sword
extends Node3D
## CharacterVisual advances the animation, poses the arm, then places the blade.
## The same blade poses drive the trail and physics overlap during the slash.

signal drawn_state_changed(is_drawn: bool)
signal sword_hit(target: PhysicsBody3D)

enum State { SHEATHED, DRAWING, DRAWN, SHEATHING }
enum Slash { FOREHAND, BACKHAND }

const GRASP_PROGRESS: float = 0.19
const LIFT_PROGRESS: float = 0.65
const WINDUP_END: float = 0.10
const ARC_END: float = 0.24
const SLASH_END: float = 0.36
const READY_YAW: float = 0.55
const READY_PITCH: float = -0.76
const WINDUP_YAW: float = 1.48
const FOLLOW_THROUGH_YAW: float = -1.37

@export_range(0.05, 2.0, 0.01, "suffix:s") var draw_seconds: float = 0.40
@export_range(0.05, 2.0, 0.01, "suffix:s") var sheathe_seconds: float = 0.40

@onready var hip_socket: Node3D = $"../HipSocket"
@onready var hand_socket: Node3D = $"../ArmRight/Hand"
@onready var blade: MeshInstance3D = $Blade
@onready var draw_sound: AudioStreamPlayer3D = $DrawSound
@onready var sheathe_sound: AudioStreamPlayer3D = $SheatheSound
@onready var whoosh: AudioStreamPlayer3D = $Whoosh
@onready var trail: MeshInstance3D = $Trail

var state: State = State.SHEATHED
var attacker: PhysicsBody3D
var slash: Slash = Slash.FOREHAND
var _next_slash: Slash = Slash.FOREHAND
var _progress: float = 0.0
var _slash_time: float = -1.0
var _arc_sample: bool = false
var _blade_poses: Array[Transform3D] = []
var _hit_bodies: Dictionary[int, bool] = {}
var _hit_query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
var _trail_mesh: ImmediateMesh = ImmediateMesh.new()
var _blade_half_length: float

var is_sword_drawn: bool:
	get: return state == State.DRAWN

var is_swinging: bool:
	get: return _slash_time >= 0.0

var step_weight: float:
	get:
		return float(is_swinging and _slash_time >= WINDUP_END and _slash_time < ARC_END)

## Both directions use the same poses so sheathing reverses the draw.
var transfer_progress: float:
	get: return 1.0 - _progress if state == State.SHEATHING else _progress

var slash_side: float:
	get: return 1.0 if slash == Slash.FOREHAND else -1.0

var slash_pose_weight: float:
	get:
		if _arc_sample:
			return 1.0
		return smoothstep(0.0, WINDUP_END, _slash_time) * (1.0 - smoothstep(ARC_END, SLASH_END, _slash_time))

var slash_yaw: float:
	get:
		var start: float = WINDUP_YAW * slash_side
		var finish: float = FOLLOW_THROUGH_YAW * slash_side
		if _slash_time < WINDUP_END:
			return lerpf(READY_YAW, start, smoothstep(0.0, WINDUP_END, _slash_time))
		if _arc_sample:
			return lerpf(start, finish, smoothstep(WINDUP_END, ARC_END, _slash_time))
		return lerpf(finish, READY_YAW, smoothstep(ARC_END, SLASH_END, _slash_time))

var camera_nudge: Vector2:
	get:
		if is_swinging:
			var pulse: float = sin(PI * smoothstep(WINDUP_END, SLASH_END, _slash_time))
			return Vector2(-slash_side * 0.07, 0.025) * pulse
		if state == State.DRAWING or state == State.SHEATHING:
			var side: float = 1.0 if state == State.DRAWING else -1.0
			return Vector2(side * 0.08, 0.035) * sin(PI * _progress)
		return Vector2.ZERO


func _ready() -> void:
	var blade_size: Vector3 = (blade.mesh as BoxMesh).size
	_blade_half_length = blade_size.z * 0.5
	var hit_shape: BoxShape3D = BoxShape3D.new()
	hit_shape.size = blade_size
	_hit_query.shape = hit_shape
	trail.mesh = _trail_mesh
	trail.global_transform = Transform3D.IDENTITY
	update_pose()


func start_draw() -> bool:
	if state != State.SHEATHED:
		return false
	state = State.DRAWING
	_progress = 0.0
	draw_sound.play()
	return true


func start_sheathe() -> bool:
	if state != State.DRAWN or is_swinging:
		return false
	state = State.SHEATHING
	_progress = 0.0
	sheathe_sound.play()
	return true


## Picking up supplies or mining with E frees both hands immediately.
func force_sheathe() -> void:
	if state == State.SHEATHED:
		return
	_finish_slash()
	state = State.SHEATHED
	_progress = 0.0
	update_pose()
	drawn_state_changed.emit(false)


func start_slash() -> bool:
	if not is_sword_drawn or is_swinging:
		return false
	slash = _next_slash
	_next_slash = Slash.BACKHAND if slash == Slash.FOREHAND else Slash.FOREHAND
	_slash_time = 0.0
	if is_instance_valid(attacker):
		_hit_query.exclude = [attacker.get_rid()]
	return true


func update(delta: float) -> void:
	match state:
		State.DRAWING:
			_progress = move_toward(_progress, 1.0, delta / draw_seconds)
			if _progress >= 1.0:
				state = State.DRAWN
				drawn_state_changed.emit(true)
		State.SHEATHING:
			_progress = move_toward(_progress, 1.0, delta / sheathe_seconds)
			if _progress >= 1.0:
				state = State.SHEATHED
				drawn_state_changed.emit(false)
	if is_swinging:
		var previous_time: float = _slash_time
		_slash_time += delta
		_arc_sample = previous_time < ARC_END and _slash_time >= WINDUP_END
		if previous_time < WINDUP_END and _arc_sample:
			whoosh.play()
		if _slash_time >= SLASH_END:
			_finish_slash()


func update_pose() -> void:
	if state == State.SHEATHED or (not is_sword_drawn and transfer_progress <= GRASP_PROGRESS):
		global_transform = hip_socket.global_transform
		return

	var pitch: float = READY_PITCH
	var yaw: float = READY_YAW
	if is_swinging:
		yaw = slash_yaw
		var slash_pitch: float = -0.13 - 0.27 * sin(yaw)
		pitch = lerpf(READY_PITCH, slash_pitch, slash_pose_weight)
	var rig_basis: Basis = hip_socket.get_parent_node_3d().global_basis
	var sword_basis: Basis = rig_basis * Basis.from_euler(Vector3(pitch, yaw, 0.2))
	if not is_sword_drawn:
		var turn: float = smoothstep(0.30, 1.0, transfer_progress)
		sword_basis = hip_socket.global_basis.slerp(sword_basis, turn)
	global_transform = Transform3D(sword_basis, hand_socket.global_position)

	if _arc_sample:
		_sample_arc(blade.global_transform)
	if _blade_poses.size() > 1:
		_update_trail()


func _sample_arc(pose: Transform3D) -> void:
	if _blade_poses.is_empty():
		_check_hits(pose)
	else:
		var previous: Transform3D = _blade_poses.back()
		# Sample the space between physics frames as the blade rotates and steps.
		var angle: float = previous.basis.get_rotation_quaternion().angle_to(pose.basis.get_rotation_quaternion())
		var travel: float = previous.origin.distance_to(pose.origin) + angle * _blade_half_length
		var steps: int = maxi(1, ceili(travel / 0.09))
		for index: int in range(1, steps + 1):
			_check_hits(previous.interpolate_with(pose, float(index) / float(steps)))
			if not is_swinging:
				return
	if is_swinging:
		_blade_poses.append(pose)


func _check_hits(pose: Transform3D) -> void:
	# AI views reuse the animation and trail. Their hits come from CombatSim.
	if not is_instance_valid(attacker):
		return
	_hit_query.transform = pose
	for result: Dictionary in get_world_3d().direct_space_state.intersect_shape(_hit_query):
		var target: PhysicsBody3D = result["collider"] as PhysicsBody3D
		if target == null or not target.is_in_group(&"damageable"):
			continue
		var target_id: int = target.get_instance_id()
		if _hit_bodies.has(target_id):
			continue
		_hit_bodies[target_id] = true
		sword_hit.emit(target)
		if not is_swinging:
			return


func _update_trail() -> void:
	_trail_mesh.clear_surfaces()
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var fade: float = 1.0 - smoothstep(ARC_END, SLASH_END, _slash_time)
	for index: int in _blade_poses.size():
		var pose: Transform3D = _blade_poses[index]
		var opacity: float = fade * float(index) / float(_blade_poses.size() - 1)
		_trail_mesh.surface_set_color(Color(0.45, 0.81, 1.0, opacity * 0.14))
		_trail_mesh.surface_add_vertex(pose * Vector3(0, 0, -_blade_half_length * 0.6))
		_trail_mesh.surface_set_color(Color(0.91, 0.97, 1.0, opacity * 0.8))
		_trail_mesh.surface_add_vertex(pose * Vector3(0, 0, _blade_half_length))
	_trail_mesh.surface_end()


func _finish_slash() -> void:
	_slash_time = -1.0
	_arc_sample = false
	_hit_bodies.clear()
	_blade_poses.clear()
	_trail_mesh.clear_surfaces()

class_name SawyerLever
extends StaticBody3D
## A processing building's hands-on assign control. Pull it to send a worker
## from the roster to the bench; pull it again to send them back to their job.
## Used by the lumber yard, masonhouse, and refinery.

enum Station { LUMBER_YARD, MASONHOUSE, REFINERY }

const OFF_ANGLE: float = -35.0
const ON_ANGLE: float = 35.0

@export var reject_material: Material
@export var station: Station = Station.LUMBER_YARD

@onready var _handle: Node3D = $Handle
@onready var _grip: MeshInstance3D = $Handle/Grip
@onready var _click: AudioStreamPlayer3D = $Click
@onready var _reject_sound: AudioStreamPlayer3D = $RejectSound
@onready var _normal_material: Material = _grip.material_override

var _economy: HubEconomy
var _movement: Tween
var _feedback: Tween


func _ready() -> void:
	add_to_group(Interactable.GROUP)


## Solid and interactive only once the finished yard is bound.
func bind(economy: HubEconomy) -> void:
	if _economy != null:
		_changed_signal().disconnect(_on_operator_changed)
	_economy = economy
	collision_layer = CarryItem.WORLD_LAYER
	_handle.rotation_degrees.z = _angle(_operator() != null)
	_changed_signal().connect(_on_operator_changed)


func can_interact(actor: Node) -> bool:
	return _economy != null and actor is Player


func prompt_text(_actor: Node) -> String:
	if _economy == null:
		return ""
	if station == Station.REFINERY:
		if _operator() != null:
			return "[Click / E] Release smelter (Worker %d)" % (_operator().id + 1)
		if _economy.free_processing_worker() == null:
			return "[Click / E] Assign smelter (no free worker)"
		return "[Click / E] Assign smelter"
	if station == Station.MASONHOUSE:
		if _economy.cutter != null:
			return "[Click / E] Release cutter (Mason %d)" % (_economy.cutter.id - HubEconomy.MASON_ID_BASE + 1)
		if _economy.free_cutter_candidate() == null:
			return "[Click / E] Assign cutter (no mason - hire one)"
		return "[Click / E] Assign cutter"
	if _economy.sawyer != null:
		return "[Click / E] Release sawyer (Worker %d)" % (_economy.sawyer.id + 1)
	if _economy.free_sawyer_candidate() == null:
		return "[Click / E] Assign sawyer (no free worker)"
	return "[Click / E] Assign sawyer"


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	var status: HubEconomy.AssignStatus
	match station:
		Station.REFINERY:
			status = _economy.toggle_smelter()
		Station.MASONHOUSE:
			status = _economy.toggle_cutter()
		_:
			status = _economy.toggle_sawyer()
	if _feedback != null:
		_feedback.kill()
	_grip.material_override = _normal_material
	_click.stop()
	_reject_sound.stop()
	if status == HubEconomy.AssignStatus.NO_FREE_WORKER or status == HubEconomy.AssignStatus.NO_YARD:
		_reject_sound.play()
		_grip.material_override = reject_material
		_feedback = create_tween()
		_feedback.tween_interval(0.24)
		_feedback.tween_callback(_grip.set_material_override.bind(_normal_material))
	else:
		_click.play()


func interact_position() -> Vector3:
	return _grip.global_position


func _operator() -> WorkerAgent:
	if station == Station.REFINERY:
		return _economy.refinery.operator
	return _economy.cutter if station == Station.MASONHOUSE else _economy.sawyer


func _changed_signal() -> Signal:
	if station == Station.REFINERY:
		return _economy.refinery.operator_changed
	return _economy.cutter_changed if station == Station.MASONHOUSE else _economy.sawyer_changed


func _on_operator_changed(worker: WorkerAgent) -> void:
	if not is_inside_tree():
		return
	if _movement != null:
		_movement.kill()
	_movement = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_movement.tween_property(_handle, "rotation_degrees:z", _angle(worker != null), 0.22)


static func _angle(assigned: bool) -> float:
	return ON_ANGLE if assigned else OFF_ANGLE

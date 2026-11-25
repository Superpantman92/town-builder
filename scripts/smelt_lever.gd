class_name SmeltLever
extends StaticBody3D
## Manual start control for the same batch the assigned smelter can run.

@onready var _handle: Node3D = $Handle
@onready var _grip: MeshInstance3D = $Handle/Grip
@onready var _click: AudioStreamPlayer3D = $Click
@onready var _reject: AudioStreamPlayer3D = $RejectSound
@onready var _normal_material: Material = _grip.material_override

@export var reject_material: Material

var _smelter: RefinerySmelter
var _feedback: Tween
var _pull: Tween


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(smelter: RefinerySmelter) -> void:
	_smelter = smelter
	collision_layer = CarryItem.WORLD_LAYER
	_smelter.changed.connect(_show_lever)


func can_interact(actor: Node) -> bool:
	return _smelter != null and actor is Player


func prompt_text(_actor: Node) -> String:
	if _smelter == null:
		return ""
	match _smelter.start_status():
		RefinerySmelter.StartStatus.BUSY:
			return "Refinery already smelting"
		RefinerySmelter.StartStatus.NO_ORE:
			return "Smelt lever needs ore in the hopper"
		RefinerySmelter.StartStatus.NO_FUEL:
			return "Smelt lever needs 1 plank in town stock"
	return "[Click / E] Smelt iron (1 plank)"


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	if _smelter.try_start() == RefinerySmelter.StartStatus.STARTED:
		_click.play()
		return
	_reject.play()
	if _feedback != null:
		_feedback.kill()
	_grip.material_override = reject_material
	_feedback = create_tween()
	_feedback.tween_interval(0.24)
	_feedback.tween_callback(_grip.set_material_override.bind(_normal_material))


func interact_position() -> Vector3:
	return _grip.global_position


func _show_lever() -> void:
	if _pull != null:
		_pull.kill()
	_pull = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var angle: float = -35.0 if _smelter.is_smelting() else 35.0
	_pull.tween_property(_handle, "rotation_degrees:z", angle, 0.22)

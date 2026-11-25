class_name SpawnWorkerButton
extends StaticBody3D

@onready var _cap: MeshInstance3D = $Cap
@onready var _press_sound: AudioStreamPlayer3D = $PressSound
@onready var _reject_sound: AudioStreamPlayer3D = $RejectSound
@onready var _raised_z: float = _cap.position.z
@onready var _normal_material: Material = _cap.material_override

@export var reject_material: Material

var _spawn_worker: Callable
var _prompt: String = ""
var _feedback: Tween


func _ready() -> void:
	add_to_group(Interactable.GROUP)


## `prompt` overrides the default lumber-worker prompt (the masonhouse's
## Spawn Mason button reuses this control, #49).
func bind(spawn_worker: Callable, prompt: String = "") -> void:
	_spawn_worker = spawn_worker
	_prompt = prompt


func can_interact(_actor: Node) -> bool:
	return _spawn_worker.is_valid()


func prompt_text(_actor: Node) -> String:
	if _prompt != "":
		return _prompt
	return "[Click / E] Spawn worker (%d planks)" % HubEconomy.SPAWN_WORKER_PLANK_COST


func interact(_actor: Node) -> void:
	if not _spawn_worker.is_valid():
		return
	var status: HubEconomy.SpawnStatus = _spawn_worker.call()
	if _feedback != null:
		_feedback.kill()
	_press_sound.stop()
	_reject_sound.stop()
	_cap.position.z = _raised_z
	_cap.material_override = _normal_material
	_feedback = create_tween()
	if status == HubEconomy.SpawnStatus.SUCCESS:
		_press_sound.play()
		_feedback.tween_property(_cap, "position:z", _raised_z - 0.1, 0.07)
		_feedback.tween_property(_cap, "position:z", _raised_z, 0.18)
	else:
		_reject_sound.play()
		_cap.material_override = reject_material
		_feedback.tween_interval(0.24)
		_feedback.tween_callback(_cap.set_material_override.bind(_normal_material))


func interact_position() -> Vector3:
	return to_global(Vector3(0.0, 0.0, _raised_z + 0.08))

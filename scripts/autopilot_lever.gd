class_name AutopilotLever
extends StaticBody3D

const OFF_ANGLE: float = -35.0
const ON_ANGLE: float = 35.0

@onready var _handle: Node3D = $Handle
@onready var _click: AudioStreamPlayer3D = $Click

var _economy: HubEconomy
var _movement: Tween


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(economy: HubEconomy) -> void:
	_economy = economy
	_handle.rotation_degrees.z = _angle(economy.autopilot)
	economy.autopilot_changed.connect(_animate)


func can_interact(_actor: Node) -> bool:
	return _economy != null


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Autopilot off" if _economy.autopilot else "[Click / E] Autopilot on"


func interact(_actor: Node) -> void:
	if _economy != null:
		_economy.set_autopilot(not _economy.autopilot)
		_click.play()


func interact_position() -> Vector3:
	return ($Handle/Grip as Node3D).global_position


func _animate(enabled: bool) -> void:
	if _movement != null:
		_movement.kill()
	_movement = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_movement.tween_property(_handle, "rotation_degrees:z", _angle(enabled), 0.22)


static func _angle(enabled: bool) -> float:
	return ON_ANGLE if enabled else OFF_ANGLE

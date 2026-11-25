class_name RaidBeacon
extends Node3D
## Raises a lit signal above the gatepost during a raid warning and attack.

const LIFT: float = 0.95
const LIFT_SECONDS: float = 0.45

@onready var _lantern: Node3D = $Lantern

var _lift_tween: Tween


func set_active(active: bool) -> void:
	if active == visible:
		return
	visible = active
	if _lift_tween != null:
		_lift_tween.kill()
	if active:
		_lantern.position.y = 0.0
		_lift_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_lift_tween.tween_property(_lantern, "position:y", LIFT, LIFT_SECONDS)

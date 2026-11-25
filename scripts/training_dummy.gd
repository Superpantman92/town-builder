class_name TrainingDummy
extends StaticBody3D
## A spring-mounted target that reacts to Player.sword_hit.

@onready var dummy: Node3D = $Dummy
@onready var thunk: AudioStreamPlayer3D = $Thunk

var _wobble: Tween


func react_to_sword_hit(target: PhysicsBody3D) -> void:
	if target != self or not is_visible_in_tree():
		return
	thunk.play()
	if _wobble != null:
		_wobble.kill()
	_wobble = create_tween()
	_wobble.tween_property(dummy, "rotation", Vector3(-0.15, 0, 0.23), 0.07)
	_wobble.tween_property(dummy, "rotation", Vector3(0.09, 0, -0.11), 0.10)
	_wobble.tween_property(dummy, "rotation", Vector3.ZERO, 0.23).set_trans(Tween.TRANS_SINE)

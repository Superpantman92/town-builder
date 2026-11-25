class_name DroppedLog
extends StaticBody3D
## A log the player dropped on the ground, independent of any felling site.
##
## Nothing else tracks it, so picking it back up just frees the node. `_claimed`
## only guards against the same log being interacted with twice in one frame
## before `queue_free()` takes effect.

const CUT_LOG: PackedScene = preload("res://scenes/props/cut_log.tscn")

var _claimed: bool = false


func _ready() -> void:
	collision_layer = CarryItem.LAYER
	collision_mask = 0
	add_to_group(Interactable.GROUP)
	var log_view: Node3D = CUT_LOG.instantiate() as Node3D
	log_view.position.y = 0.115
	log_view.rotation.y = randf() * TAU
	add_child(log_view)


func can_interact(actor: Node) -> bool:
	return not _claimed and (not actor.has_method("can_carry_more") or bool(actor.call("can_carry_more")))


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Pick up log"


func interact(actor: Node) -> void:
	if _claimed or not actor.has_method("pick_up_log"):
		return
	_claimed = true
	actor.call("pick_up_log")
	queue_free()


func interact_position() -> Vector3:
	return global_position

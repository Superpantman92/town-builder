class_name StoneChunk
extends StaticBody3D
## A mined stone chunk waiting on the ground, carried with `E` exactly like a
## log. Nothing else tracks it once it exists; picking it up just frees the
## node, mirroring `DroppedLog`.

var _claimed: bool = false


func _ready() -> void:
	collision_layer = CarryItem.LAYER
	collision_mask = 0
	add_to_group(Interactable.GROUP)


func can_interact(actor: Node) -> bool:
	return not _claimed and (not actor.has_method("can_carry_more") or bool(actor.call("can_carry_more")))


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Pick up stone"


func interact(actor: Node) -> void:
	if _claimed or not actor.has_method("pick_up_stone"):
		return
	_claimed = true
	actor.call("pick_up_stone")
	queue_free()


func interact_position() -> Vector3:
	return global_position

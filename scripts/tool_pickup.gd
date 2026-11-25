class_name ToolPickup
extends StaticBody3D
## A finished tool on the bench or dropped on the ground.

signal picked_up()

var _claimed: bool = false


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func can_interact(actor: Node) -> bool:
	return not _claimed and actor is Player and CarryItem.can_pick_up(actor)


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Pick up tool"


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	_claimed = true
	(actor as Player).pick_up_tool()
	queue_free()
	picked_up.emit()

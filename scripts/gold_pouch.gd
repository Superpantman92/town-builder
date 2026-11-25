class_name GoldPouch
extends StaticBody3D
## Bandit loot stays in the world or in the leader's hands until delivered.

const SCENE_PATH: String = "res://scenes/props/gold_pouch.tscn"
const GOLD_VALUE: int = 10


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func can_interact(actor: Node) -> bool:
	return not is_queued_for_deletion() and actor is Player and CarryItem.can_pick_up(actor)


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Pick up gold pouch (%d gold)" % GOLD_VALUE


func interact(actor: Node) -> void:
	if can_interact(actor):
		(actor as Player).pick_up_gold_pouch()
		queue_free()


func interact_position() -> Vector3:
	return global_position + Vector3.UP * 0.2

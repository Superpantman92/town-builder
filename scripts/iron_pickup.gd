class_name IronPickup
extends StaticBody3D
## A chunk of ore or a finished ingot waiting on the ground or the bench.

signal picked_up()

enum Kind { ORE, INGOT }

@export var kind: Kind = Kind.ORE
@onready var view: Node3D = $Model

var _claimed: bool = false


func _ready() -> void:
	collision_layer = CarryItem.LAYER
	collision_mask = 0
	add_to_group(Interactable.GROUP)


func can_interact(actor: Node) -> bool:
	return not _claimed and CarryItem.can_pick_up(actor) and actor.has_method(_pickup_method())


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Pick up ingot" if kind == Kind.INGOT else "[Click / E] Pick up iron ore"


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	_claimed = true
	actor.call(_pickup_method())
	queue_free()
	picked_up.emit()


func interact_position() -> Vector3:
	return view.global_position + Vector3.UP * 0.12


func _pickup_method() -> StringName:
	return &"pick_up_ingot" if kind == Kind.INGOT else &"pick_up_iron_ore"

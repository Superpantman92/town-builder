class_name WeaponCrate
extends StaticBody3D
## One packed weapon, on the forge rack or dropped on the ground.

signal picked_up()

var kind: WeaponType.Kind = WeaponType.Kind.NONE


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func can_interact(actor: Node) -> bool:
	return not is_queued_for_deletion() and kind != WeaponType.Kind.NONE \
		and actor is Player and CarryItem.can_pick_up(actor)


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Pick up %s crate" % WeaponType.label(kind)


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	if (actor as Player).pick_up_weapon(kind):
		queue_free()
		picked_up.emit()

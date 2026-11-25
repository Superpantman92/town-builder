class_name DroppedLog
extends StaticBody3D
## A log (or, with `plank` set, a sawn plank) the player dropped on the
## ground, independent of any felling site.
##
## Nothing else tracks it, so picking it back up just frees the node. `_claimed`
## only guards against the same log being interacted with twice in one frame
## before `queue_free()` takes effect.

const CUT_LOG: PackedScene = preload("res://scenes/props/cut_log.tscn")
const PLANK_COLOR: Color = Color(0.86, 0.66, 0.4)
const SLAB_COLOR: Color = Color(0.7, 0.71, 0.7)

## Set before adding to the tree: this is a plank, picked up as a plank.
@export var plank: bool = false
## Set before adding to the tree: this is a cut stone slab (#49).
@export var slab: bool = false

var _claimed: bool = false


func _ready() -> void:
	collision_layer = CarryItem.LAYER
	collision_mask = 0
	add_to_group(Interactable.GROUP)
	var view: Node3D
	if slab:
		view = _box_view(Vector3(0.6, 0.12, 0.4), SLAB_COLOR)
	elif plank:
		view = _plank_view()
	else:
		view = CUT_LOG.instantiate() as Node3D
	view.position.y = 0.06 if slab else (0.03 if plank else 0.115)
	view.rotation.y = randf() * TAU
	add_child(view)


static func _plank_view() -> MeshInstance3D:
	return _box_view(Vector3(0.9, 0.06, 0.2), PLANK_COLOR)


static func _box_view(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	var view: MeshInstance3D = MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	return view


func can_interact(actor: Node) -> bool:
	return not _claimed and (not actor.has_method("can_carry_more") or bool(actor.call("can_carry_more")))


func prompt_text(_actor: Node) -> String:
	if slab:
		return "[Click / E] Pick up slab"
	return "[Click / E] Pick up plank" if plank else "[Click / E] Pick up log"


func interact(actor: Node) -> void:
	var pick_up: StringName = &"pick_up_slab" if slab else (&"pick_up_plank" if plank else &"pick_up_log")
	if _claimed or not actor.has_method(pick_up):
		return
	_claimed = true
	actor.call(pick_up)
	queue_free()


func interact_position() -> Vector3:
	return global_position

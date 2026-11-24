class_name Interactable
extends RefCounted
## Shared "press E" contract for anything the player (or later, a hub button
## or lever) can act on, including ground logs and the lumberhouse.
##
## GDScript has no interface keyword, so an implementer is any node that
## joins `GROUP` in `_ready()` and defines three duck-typed methods:
##   can_interact(actor) -> bool
##   prompt_text(actor) -> String
##   interact(actor) -> void
## A node may also override `interact_position() -> Vector3` when the point
## to aim and measure range from differs from its own `global_position`, or
## define `interact_held(actor, delta) -> void` to keep acting while the
## player holds `E` (a `MineableRock` strikes on a cooldown; tap-only
## interactables like ground logs simply omit it).

const GROUP: String = "interactable"


static func supports(node: Object) -> bool:
	return node != null \
		and node.has_method("can_interact") \
		and node.has_method("prompt_text") \
		and node.has_method("interact")


static func position_of(node: Node) -> Vector3:
	if node.has_method("interact_position"):
		return node.call("interact_position") as Vector3
	return (node as Node3D).global_position

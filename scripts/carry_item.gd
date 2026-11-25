class_name CarryItem
extends RefCounted
## Physics conventions shared by player-dropped pickups. Keep character masks
## on the world layer and leave the interaction ray inclusive of pickup layers.

const WORLD_LAYER: int = 1 << 0
const LAYER: int = 1 << 1


static func can_pick_up(actor: Node, is_log: bool = false) -> bool:
	if actor.has_method("can_carry_more") and not bool(actor.call("can_carry_more")):
		return false
	return is_log or not actor.has_method("is_carrying") or not bool(actor.call("is_carrying"))


static func ground_below(actor: CharacterBody3D, minimum_y: float) -> Dictionary:
	var feet: Vector3 = actor.global_position
	var from: Vector3 = feet + Vector3.UP * actor.safe_margin * 2.0
	var to: Vector3 = Vector3(feet.x, minimum_y, feet.z)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, WORLD_LAYER)
	var excluded: Array[RID] = [actor.get_rid()]
	var space: PhysicsDirectSpaceState3D = actor.get_world_3d().direct_space_state
	while true:
		query.exclude = excluded
		var hit: Dictionary = space.intersect_ray(query)
		var body: PhysicsBody3D = hit.get("collider") as PhysicsBody3D
		if body == null or body is StaticBody3D:
			return hit
		excluded.append(body.get_rid())
	return {}

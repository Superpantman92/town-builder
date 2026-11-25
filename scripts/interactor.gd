class_name Interactor
extends RefCounted
## Finds the `Interactable`s the player's `E` and left-click act on.
##
## Prefers a ray through the camera's view centre (no crosshair is drawn); `E`
## falls back to the nearest valid candidate within `range` when the ray
## misses or hits nothing interactable, exposed as `current_target`. Left-click
## is "what I am aiming at" only, so it reads `ray_target` instead, which is
## `null` whenever the ray itself misses even if the proximity fallback would
## have found something.

var range: float = 2.5
var ray_length: float = 20.0

## Pickups can free themselves before the next physics target update.
var current_target: Node = null:
	get:
		return current_target if is_instance_valid(current_target) else null
var ray_target: Node = null:
	get:
		return ray_target if is_instance_valid(ray_target) else null


func update_target(actor: Node3D, camera: Camera3D) -> void:
	ray_target = _ray_target(actor, camera)
	current_target = ray_target
	if current_target == null:
		current_target = _nearest_target(actor)


func _ray_target(actor: Node3D, camera: Camera3D) -> Node:
	if camera == null or not camera.is_inside_tree():
		return null
	var world: World3D = camera.get_world_3d()
	if world == null:
		return null
	var from: Vector3 = camera.global_position
	var to: Vector3 = from - camera.global_transform.basis.z * ray_length
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	if actor is CollisionObject3D:
		query.exclude = [(actor as CollisionObject3D).get_rid()]
	var result: Dictionary = world.direct_space_state.intersect_ray(query)
	if result.is_empty():
		return null
	var candidate: Node = _ancestor_in_group(result.get("collider") as Node)
	if candidate == null or not Interactable.supports(candidate):
		return null
	if actor.global_position.distance_to(Interactable.position_of(candidate)) > range:
		return null
	if not bool(candidate.call("can_interact", actor)):
		return null
	return candidate


func _nearest_target(actor: Node3D) -> Node:
	var best: Node = null
	var best_distance: float = range
	for node: Node in actor.get_tree().get_nodes_in_group(Interactable.GROUP):
		if not Interactable.supports(node):
			continue
		if not bool(node.call("can_interact", actor)):
			continue
		var distance: float = actor.global_position.distance_to(Interactable.position_of(node))
		if distance <= best_distance:
			best = node
			best_distance = distance
	return best


static func _ancestor_in_group(node: Node) -> Node:
	var current: Node = node
	while current != null:
		if current.is_in_group(Interactable.GROUP):
			return current
		current = current.get_parent()
	return null

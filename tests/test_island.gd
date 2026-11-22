extends GutTest

const ISLAND_SCENE: PackedScene = preload("res://scenes/island.tscn")
const CLEARING_SIZE: Vector3 = Vector3(8.0, 2.0, 6.0)

var _level: Node3D
var _space: PhysicsDirectSpaceState3D


func before_each() -> void:
	_level = ISLAND_SCENE.instantiate() as Node3D
	add_child_autofree(_level)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_space = _level.get_world_3d().direct_space_state


func test_terrain_supports_a_route_between_the_shores() -> void:
	var terrain: Node = _level.get_node("Terrain")
	var water: Node3D = _level.get_node("Water") as Node3D
	for x: int in range(-16, 17):
		var sample := Vector3(float(x), 0.0, -0.3)
		var hit: Dictionary = _cast_down(sample)
		assert_eq(hit.get("collider"), terrain, "Continuous ground at %s" % sample)
		var normal: Vector3 = hit.get("normal", Vector3.ZERO)
		var contact: Vector3 = hit.get("position", Vector3.DOWN * 10.0)
		assert_gt(normal.dot(Vector3.UP), cos(deg_to_rad(35.0)), "Walkable slope at %s" % sample)
		assert_gt(contact.y, water.global_position.y, "Dry route at %s" % sample)

	assert_true(_cast_down(Vector3(25.0, 0.0, 0.0)).is_empty(), "Open water has no ground collider")


func test_clearing_has_level_ground_and_space_for_a_house() -> void:
	var terrain: Node = _level.get_node("Terrain")
	for x: float in [-4.0, 0.0, 4.0]:
		for z: float in [-3.0, 0.0, 3.0]:
			var sample := Vector3(x, 0.0, z)
			var hit: Dictionary = _cast_down(sample)
			assert_eq(hit.get("collider"), terrain, "House footprint is supported at %s" % sample)
			var contact: Vector3 = hit.get("position", Vector3.DOWN)
			assert_almost_eq(contact.y, 0.0, 0.01, "Clearing is level at %s" % sample)

	var footprint := BoxShape3D.new()
	footprint.size = CLEARING_SIZE
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = footprint
	query.transform.origin.y = CLEARING_SIZE.y / 2.0 + 0.05
	assert_true(_space.intersect_shape(query).is_empty(), "House footprint is clear above ground")


func test_placed_props_are_targetable_static_obstacles() -> void:
	var terrain: Node = _level.get_node("Terrain")
	var trees: Array[Node] = get_tree().get_nodes_in_group(&"trees")
	var rocks: Array[Node] = get_tree().get_nodes_in_group(&"rocks")
	assert_gte(trees.size(), 4, "Trees are discoverable by group")
	assert_gte(rocks.size(), 3, "Rocks are discoverable by group")

	for prop: Node in trees + rocks:
		assert_true(prop is StaticBody3D, "%s is a static obstacle" % prop.name)
		var body: StaticBody3D = prop as StaticBody3D
		if body == null:
			continue
		var hit: Dictionary = _cast_down(body.global_position)
		assert_eq(hit.get("collider"), body, "A physics query can target %s" % body.name)
		var ground: Dictionary = _cast_down(body.global_position, [body.get_rid()])
		assert_eq(ground.get("collider"), terrain, "%s is supported by terrain" % body.name)
		var contact: Vector3 = ground.get("position", Vector3.DOWN * 10.0)
		assert_almost_eq(contact.y, body.global_position.y, 0.02, "%s is grounded" % body.name)


func _cast_down(point: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 8.0, point + Vector3.DOWN * 4.0)
	ray.exclude = exclude
	return _space.intersect_ray(ray)

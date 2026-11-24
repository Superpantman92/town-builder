extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const WALLS_SCENE: PackedScene = preload("res://scenes/perimeter_walls.tscn")

var walls: PerimeterWalls
var player: Player
var main: Node3D


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	walls = main.get_node_or_null("PerimeterWalls") as PerimeterWalls
	player = main.get_node("Player") as Player
	player.set_physics_process(false)


func test_main_instances_the_standalone_perimeter_scene() -> void:
	var standalone_walls: PerimeterWalls = WALLS_SCENE.instantiate() as PerimeterWalls
	add_child_autofree(standalone_walls)
	assert_not_null(standalone_walls, "The wall scene can be instantiated by itself")
	assert_not_null(walls, "Main has a perimeter")
	assert_eq(walls.scene_file_path, WALLS_SCENE.resource_path)


func test_perimeter_footprint_contains_spawn_and_excludes_points_beyond_walls_and_gate() -> void:
	assert_true(walls.is_inside_perimeter(player.global_position), "Spawn is inside the yard")
	assert_true(walls.is_inside_perimeter(Vector3(0.0, 2.2, 2.8)), "Yard center is inside")
	assert_false(walls.is_inside_perimeter(Vector3(0.0, 2.2, -0.5)), "Beyond the back wall")
	assert_false(walls.is_inside_perimeter(Vector3(0.0, 2.2, 6.5)), "Beyond the gate on the grass")


func test_pines_are_preserved_with_at_least_one_outside_the_yard() -> void:
	var outside_count: int = 0
	for pine_name: String in ["PineA", "PineB", "PineC", "PineD"]:
		var pine: Node3D = main.get_node_or_null("Island/" + pine_name) as Node3D
		assert_not_null(pine, "%s remains on the island" % pine_name)
		if is_instance_valid(pine) and not walls.is_inside_perimeter(pine.global_position):
			outside_count += 1
	assert_gt(outside_count, 0, "At least one pine is outside the yard")


func test_all_solid_wall_segments_stop_the_player_capsule() -> void:
	await wait_physics_frames(2)
	var directions: Array[Vector3] = [
		Vector3.BACK, Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT,
	]
	# Approach the two front panels off center and the other walls from the yard center.
	var starts: Array[Vector3] = [
		Vector3(-1.95, 2.24, 4.0), Vector3(0.85, 2.24, 4.0),
		Vector3(0.0, 2.24, 2.875), Vector3(0.0, 2.24, 2.875), Vector3(0.0, 2.24, 2.875),
	]
	for index: int in starts.size():
		var hit: KinematicCollision3D = KinematicCollision3D.new()
		var from: Transform3D = Transform3D(Basis.IDENTITY, starts[index])
		assert_true(player.test_move(from, directions[index] * 4.0, hit),
			"Wall approach %d stops the capsule" % index)
		assert_eq(hit.get_collider(), walls, "The palisade stopped the capsule")


func test_player_capsule_can_walk_straight_from_spawn_through_gate() -> void:
	await wait_physics_frames(2)
	var from: Transform3D = player.global_transform
	# Sweep the actual player's capsule just above the ground toward the island's rim.
	from.origin.y = 2.24
	var exit_motion: Vector3 = Vector3(0.0, 0.0, 2.5)
	assert_false(player.test_move(from, exit_motion), "The capsule fits through the opening")
	assert_false(walls.is_inside_perimeter(from.origin + exit_motion), "The path exits the yard")

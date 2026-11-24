extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const WALLS_SCENE: PackedScene = preload("res://scenes/perimeter_walls.tscn")

var walls: PerimeterWalls
var player: Player


func before_each() -> void:
	var main: Node3D = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	walls = main.get_node("PerimeterWalls") as PerimeterWalls
	player = main.get_node("Player") as Player
	player.set_physics_process(false)


func test_main_instances_the_standalone_perimeter_scene() -> void:
	var standalone_walls: PerimeterWalls = WALLS_SCENE.instantiate() as PerimeterWalls
	add_child_autofree(standalone_walls)
	assert_not_null(standalone_walls, "The wall scene can be instantiated by itself")
	assert_eq(walls.scene_file_path, WALLS_SCENE.resource_path)


func test_perimeter_uses_a_horizontal_radius_and_the_gate_line() -> void:
	assert_eq(walls.inner_radius, 17.25)
	assert_true(walls.is_inside_perimeter(player.global_position), "Spawn is inside the yard")
	assert_true(walls.is_inside_perimeter(walls.global_position + Vector3.UP * 100.0))
	assert_true(walls.is_inside_perimeter(walls.to_global(Vector3(-12.0, 0.0, -12.0))))
	assert_false(walls.is_inside_perimeter(walls.to_global(Vector3(-13.0, 0.0, -13.0))),
		"A diagonal point with both coordinates below the radius is still outside the circle")
	assert_true(walls.is_inside_perimeter(walls.gate_point(-1.0)))
	assert_false(walls.is_inside_perimeter(walls.gate_point(1.5)), "Beyond the gate on the grass")
	assert_eq(walls.gate_outward, Vector3.BACK)
	assert_eq(walls.gate_point(0.0), walls.to_global(walls.gate_center))
	assert_almost_eq(walls.gate_center.z, walls.inner_radius, 0.25, "The gate follows the enlarged ring")


func test_solid_ring_stops_the_player_capsule() -> void:
	await wait_physics_frames(2)
	for step: int in range(1, 16):
		var outward: Vector3 = Vector3.BACK.rotated(Vector3.UP, step * TAU / 16.0)
		var start: Vector3 = walls.to_global(outward * (walls.inner_radius - 0.8) + Vector3.UP * 0.08)
		var hit: KinematicCollision3D = KinematicCollision3D.new()
		assert_true(player.test_move(Transform3D(Basis.IDENTITY, start), outward * 2.5, hit),
			"The ring stops the capsule at approach %d" % step)
		assert_eq(hit.get_collider(), walls)


func test_player_capsule_can_walk_straight_from_spawn_through_gate() -> void:
	await wait_physics_frames(2)
	var from: Transform3D = player.global_transform
	from.origin.y = walls.global_position.y + 0.08
	var outside: Vector3 = walls.gate_point(4.0) + Vector3.UP * 0.08
	assert_false(player.test_move(from, outside - from.origin), "The capsule fits through the opening")
	assert_false(walls.is_inside_perimeter(outside), "The path exits the yard")


func test_solid_ring_stops_the_capsule_at_maximum_jump_height() -> void:
	await wait_physics_frames(2)
	for step: int in range(1, 16):
		var outward: Vector3 = Vector3.BACK.rotated(Vector3.UP, step * TAU / 16.0)
		var start: Vector3 = walls.to_global(outward * (walls.inner_radius - 0.8) + Vector3.UP * 0.8)
		var hit: KinematicCollision3D = KinematicCollision3D.new()
		assert_true(player.test_move(Transform3D(Basis.IDENTITY, start), outward * 2.5, hit))
		assert_eq(hit.get_collider(), walls)

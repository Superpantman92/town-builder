extends GutTest
## Checks the player scene wiring and the pure movement/reset logic.
##
## Real physics settling (walking on the ground, sprinting faster) is left
## to manual testing in the editor/web build; these tests cover the parts
## that do not need a live physics step.

var player: Player


func before_each() -> void:
	var packed := load("res://scenes/player.tscn") as PackedScene
	player = packed.instantiate() as Player
	add_child_autofree(player)


func after_each() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right", "sprint"]:
		Input.action_release(action)


func test_player_scene_has_camera_rig() -> void:
	assert_true(player is CharacterBody3D, "Player root is a CharacterBody3D")
	assert_not_null(player.get_node_or_null("CollisionShape3D"), "Player has a collision shape")
	assert_not_null(player.get_node_or_null("Visual"), "Player has a visual body")
	var camera := player.get_node_or_null("CameraRig/CameraPitch/SpringArm3D/Camera3D")
	assert_not_null(camera, "Player has a third-person camera at the end of the spring arm")
	assert_true(camera.current, "Player's camera is the active camera")


func test_input_map_has_rebindable_actions() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right", "sprint", "interact"]:
		assert_true(InputMap.has_action(action), "InputMap defines the '%s' action" % action)


func test_movement_direction_forward() -> void:
	Input.action_press("move_forward")
	var direction := player.movement_direction()
	assert_almost_eq(direction.x, 0.0, 0.001)
	assert_almost_eq(direction.z, -1.0, 0.001)


func test_movement_direction_strafe_right() -> void:
	Input.action_press("move_right")
	var direction := player.movement_direction()
	assert_almost_eq(direction.x, 1.0, 0.001)
	assert_almost_eq(direction.z, 0.0, 0.001)


func test_movement_direction_is_zero_with_no_input() -> void:
	var direction := player.movement_direction()
	assert_almost_eq(direction.length(), 0.0, 0.001)


func test_sprint_speed_is_faster_than_walk_speed() -> void:
	assert_gt(player.sprint_speed, player.walk_speed, "Sprinting should be faster than walking")


func test_reset_if_fallen_returns_player_to_spawn() -> void:
	player.spawn_position = Vector3(1.0, 2.0, 3.0)
	player.global_position = Vector3(0.0, -50.0, 0.0)
	player.velocity = Vector3(5.0, -20.0, 5.0)
	player.reset_if_fallen()
	assert_eq(player.global_position, player.spawn_position, "Player respawns after falling into the void")
	assert_eq(player.velocity, Vector3.ZERO, "Velocity is cleared on respawn")


func test_reset_if_fallen_does_nothing_while_grounded() -> void:
	player.spawn_position = Vector3(1.0, 2.0, 3.0)
	player.global_position = Vector3(4.0, 5.0, 6.0)
	player.reset_if_fallen()
	assert_eq(player.global_position, Vector3(4.0, 5.0, 6.0), "Player is left alone while above the fall line")

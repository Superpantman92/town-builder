extends GutTest
## Checks player scene wiring, movement, and jumping on a physics floor.

var player: Player


func before_each() -> void:
	var packed := load("res://scenes/player.tscn") as PackedScene
	player = packed.instantiate() as Player
	add_child_autofree(player)


func after_each() -> void:
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump"]:
		Input.action_release(action)


func test_player_scene_has_camera_rig() -> void:
	assert_true(player is CharacterBody3D, "Player root is a CharacterBody3D")
	assert_not_null(player.get_node_or_null("CollisionShape3D"), "Player has a collision shape")
	assert_not_null(player.get_node_or_null("Visual"), "Player has a visual body")
	var camera := player.get_node_or_null("CameraRig/CameraPitch/SpringArm3D/Camera3D")
	assert_not_null(camera, "Player has a third-person camera at the end of the spring arm")
	assert_true(camera.current, "Player's camera is the active camera")


func test_input_map_has_rebindable_actions() -> void:
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "sprint", "interact", "jump"]:
		assert_true(InputMap.has_action(action), "InputMap defines the '%s' action" % action)
	var space: InputEventKey = InputEventKey.new()
	space.physical_keycode = KEY_SPACE
	assert_true(InputMap.action_has_event("jump", space))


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


func _settle_on_floor() -> void:
	var floor_body: StaticBody3D = StaticBody3D.new()
	var collider: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(8.0, 1.0, 8.0)
	collider.shape = box
	floor_body.add_child(collider)
	floor_body.position.y = -0.5
	add_child_autofree(floor_body)
	player.position.y = 0.25
	await wait_physics_frames(20)
	assert_true(player.is_on_floor())


func test_jump_has_small_apex_and_rejects_a_second_press_in_midair() -> void:
	await _settle_on_floor()
	player.pick_up_log()
	var floor_y: float = player.global_position.y
	Input.action_press("jump")
	await wait_physics_frames(5)
	Input.action_release("jump")
	assert_false(player.is_on_floor())
	assert_gt(player.velocity.y, 0.0)
	assert_true(player.is_carrying())
	assert_true(player.visual.carried_log.visible)
	assert_lt(player.visual.leg_left.rotation.x, -0.2, "The air pose tucks the legs")
	var upward_speed: float = player.velocity.y
	Input.action_press("jump")
	await wait_physics_frames(2)
	assert_lt(player.velocity.y, upward_speed, "A midair press only sees gravity")
	var apex: float = player.global_position.y - floor_y
	for frame: int in 45:
		if player.is_on_floor():
			break
		await wait_physics_frames(1)
		apex = maxf(apex, player.global_position.y - floor_y)
	assert_between(apex, 0.6, 0.8)
	assert_almost_eq(apex, player.jump_height, 0.02)
	assert_true(player.is_on_floor())
	assert_lt(player.visual.rig.position.y, -0.04, "The rig settles on landing")
	await wait_physics_frames(12)
	assert_true(player.is_on_floor(), "Holding Space does not start another jump")
	assert_almost_eq(player.visual.rig.position.y, 0.0, 0.01, "The landing pose releases")


func test_jump_keeps_the_drawn_sword_and_ready_pose() -> void:
	await _settle_on_floor()
	assert_true(player.try_draw_sword())
	await wait_physics_frames(60)
	assert_true(player.is_sword_drawn)
	Input.action_press("jump")
	await wait_physics_frames(5)
	assert_false(player.is_on_floor())
	assert_true(player.is_sword_drawn)
	assert_almost_eq(player.visual.arm_right.rotation.x, player.visual.sword_ready_pose, 0.1)

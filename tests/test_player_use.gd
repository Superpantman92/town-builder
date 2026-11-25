extends GutTest
## Left-click's primary "use" action: ray-only targeting (never the
## nearest-in-range fallback `E` uses), the shared swing cooldown, the
## sword-swing branch, and the uncaptured-mouse capture-only click. `E`'s own
## targeting and interactions are covered by `tests/test_interaction.gd` and
## `tests/test_rock_mining.gd`.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const ROCK_SCENE: PackedScene = preload("res://scenes/props/mineable_rock.tscn")
const FAKE_INTERACTABLE: Script = preload("res://tests/fake_interactable.gd")

var player: Player


func before_each() -> void:
	player = PLAYER_SCENE.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)


func after_each() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.action_release("use")


func _rock_in_ray_range() -> MineableRock:
	var rock: MineableRock = ROCK_SCENE.instantiate() as MineableRock
	add_child_autofree(rock)
	rock.global_position = Vector3(0.0, 0.0, -2.0)
	return rock


func _camera_looking_at(target_position: Vector3) -> Camera3D:
	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	camera.global_position = player.global_position + Vector3.UP * 1.6
	camera.look_at(target_position)
	return camera


func test_input_map_has_use_action_on_left_mouse() -> void:
	assert_true(InputMap.has_action("use"), "InputMap defines the 'use' action")
	var left_click: InputEventMouseButton = InputEventMouseButton.new()
	left_click.button_index = MOUSE_BUTTON_LEFT
	assert_true(InputMap.action_has_event("use", left_click))


func test_click_dispatches_interact_to_the_ray_targeted_rock_and_reuses_the_swing() -> void:
	var rock: MineableRock = _rock_in_ray_range()
	var camera: Camera3D = _camera_looking_at(rock.get_node("Collision").global_position)
	await wait_physics_frames(2)

	player.interactor.update_target(player, camera)
	assert_eq(player.interactor.ray_target, rock, "The camera-centre ray finds the rock")

	player.try_use()

	assert_eq(rock.strikes_done, 1, "The click landed a mining strike through the shared swing")
	player._update_mining_swing(1.0 / 60.0)
	assert_true(player.visual.chopping, "Rock strikes and the click swing share one leader pose")


func test_click_ignores_a_nearby_fallback_the_ray_missed() -> void:
	var nearby: Node3D = FAKE_INTERACTABLE.new() as Node3D
	add_child_autofree(nearby)
	nearby.add_to_group(Interactable.GROUP)
	nearby.global_position = player.global_position + Vector3.RIGHT

	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	camera.global_position = player.global_position + Vector3.UP * 1.6

	player.interactor.update_target(player, camera)
	assert_null(player.interactor.ray_target, "Nothing collidable sits in front of the camera")
	assert_eq(player.interactor.current_target, nearby, "E's proximity fallback still finds it")

	player.try_use()

	assert_eq(nearby.times_interacted, 0, "A click never falls back to a target the ray missed")


func test_swing_cooldown_blocks_a_second_click() -> void:
	var rock: MineableRock = _rock_in_ray_range()
	var camera: Camera3D = _camera_looking_at(rock.get_node("Collision").global_position)
	await wait_physics_frames(2)
	player.interactor.update_target(player, camera)

	player.try_use()
	assert_eq(rock.strikes_done, 1)

	player.try_use()
	assert_eq(rock.strikes_done, 1, "A second click during the cooldown lands no second strike")

	player._swing_cooldown_remaining = 0.0
	player.try_use()
	assert_eq(rock.strikes_done, 2, "Once the cooldown elapses, a click lands another strike")


func test_sword_drawn_click_swings_the_sword_and_emits_signal_without_interacting() -> void:
	assert_true(player.try_draw_sword())
	for frame: int in 60:
		player.visual.sword.update(1.0 / 60.0)
	assert_true(player.is_sword_drawn)

	var rock: MineableRock = _rock_in_ray_range()
	var camera: Camera3D = _camera_looking_at(rock.get_node("Collision").global_position)
	await wait_physics_frames(2)
	player.interactor.update_target(player, camera)

	var swings: Array = []
	player.swing.connect(func() -> void: swings.append(true))

	player.try_use()

	assert_eq(swings.size(), 1, "The swing signal fires once the sword attack starts")
	assert_eq(rock.strikes_done, 0, "A sword swing does not strike an Interactable")
	assert_true(player.visual.is_sword_swinging)


## The headless `DisplayServer` used in CI has no mouse feature, so it can
## never actually acquire a pointer lock and `Input.mouse_mode` always reads
## back `MOUSE_MODE_VISIBLE` no matter what is requested; that part is only
## verifiable by hand in a real (desktop or web) build. What this test can
## verify headless is the half that matters for gameplay correctness: while
## the mouse is not captured, `_handle_use_input()` never reaches `try_use()`,
## so a capturing click cannot also swing or interact. `try_use()` itself
## (reached once the mouse really is captured) is covered by every other
## test in this file.
func test_uncaptured_click_only_captures_the_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var rock: MineableRock = _rock_in_ray_range()
	var camera: Camera3D = _camera_looking_at(rock.get_node("Collision").global_position)
	await wait_physics_frames(2)
	player.interactor.update_target(player, camera)

	Input.action_press("use")
	player._handle_use_input()

	assert_eq(rock.strikes_done, 0, "The capturing click does not also strike the rock")
	assert_eq(player.visual.chopping, false, "The capturing click does not play the swing")


func test_click_with_nothing_targeted_still_swings_and_drops_a_carried_log() -> void:
	var floor_body: StaticBody3D = StaticBody3D.new()
	var collider: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(20.0, 1.0, 20.0)
	collider.shape = box
	floor_body.add_child(collider)
	floor_body.position.y = -0.5
	add_child_autofree(floor_body)

	player.global_position = Vector3(0.0, 0.6, 0.0)
	player.pick_up_log()
	player.interactor.update_target(player, null)
	assert_null(player.interactor.ray_target)

	player.try_use()

	assert_false(player.is_carrying(), "A click with no ray target still drops at the feet, like E")
	player._update_mining_swing(1.0 / 60.0)
	assert_true(player.visual.chopping, "The swing still plays even though the click hit nothing")

extends GutTest
## Smoke checks for the project foundation.
##
## Feature work adds its own tests beside these. Keep at least one test
## that proves the main scene still loads.


func test_two_plus_two() -> void:
	assert_eq(2 + 2, 4, "Arithmetic still works")


func test_main_scene_loads() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	assert_not_null(packed, "Main scene resource loads")
	var island := packed.instantiate()
	add_child_autofree(island)
	assert_not_null(island.get_node_or_null("Sun"), "Main scene has a directional light")
	var sun := island.get_node("Sun")
	assert_true(sun is DirectionalLight3D, "Sun is a DirectionalLight3D")
	assert_not_null(island.get_node_or_null("WorldEnvironment"), "Main scene has an environment")
	assert_not_null(island.get_node_or_null("Island"), "Main scene has ground to stand on")
	assert_not_null(island.get_node_or_null("Ground"), "Main scene has ground collision")
	var player := island.get_node_or_null("Player")
	assert_not_null(player, "Main scene has a player")
	assert_true(player is CharacterBody3D, "Player is a CharacterBody3D")
	assert_not_null(
		player.get_node_or_null("CameraRig/CameraPitch/SpringArm3D/Camera3D"),
		"Player has a third-person camera"
	)

extends GutTest


func test_main_scene_is_configured() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://scenes/main.tscn")
	assert_true(ResourceLoader.exists("res://scenes/main.tscn"))


func test_project_name() -> void:
	assert_eq(ProjectSettings.get_setting("application/config/name"), "Lumbria: Crowns & Roads")

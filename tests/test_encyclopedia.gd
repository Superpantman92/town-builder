extends GutTest

var _reduce_motion: bool


func before_each() -> void:
	_reduce_motion = Settings.reduce_motion
	Settings.reduce_motion = true


func after_each() -> void:
	Settings.reduce_motion = _reduce_motion


func _encyclopedia() -> Encyclopedia:
	var panel := Encyclopedia.new()
	panel.theme = UiTheme.get_theme()
	panel.hide()
	add_child_autofree(panel)
	panel.open()
	return panel


func _data(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % name))


func test_every_article_renders_with_an_icon_and_working_link_targets() -> void:
	var panel: Encyclopedia = _encyclopedia()
	var catalog: EncyclopediaCatalog = panel.catalog
	assert_gt(catalog.articles.size(), 60)
	for article: EncyclopediaCatalog.Article in catalog.articles.values():
		panel.open_article(article.id)
		var heading := panel.content.find_child("ArticleTitle", true, false) as Label
		var body := panel.content.find_child("ArticleBody", false, false) as Label
		var icon := panel.content.find_child("Icon", true, false) as TextureRect
		assert_eq(heading.text, article.title, article.id)
		assert_true(body.is_visible_in_tree() and not body.text.is_empty(), article.id)
		assert_not_null(icon.texture, article.id)
		for link: String in article.links:
			assert_true(catalog.articles.has(link), "%s links to %s" % [article.id, link])
			assert_not_null(panel.content.find_child("Article_" + link, true, false))
		await wait_process_frames(1)
	for topic: Array in HowToPlay.TOPICS:
		assert_true(catalog.articles.has(topic[0]), "Guide topic %s has a reference page" % topic[0])
		assert_not_null(UiTheme.icon(topic[1]), "Guide topic %s has an illustration" % topic[0])


func test_catalog_numbers_come_from_the_live_definitions() -> void:
	var catalog := EncyclopediaCatalog.new()
	var economy: Dictionary = _data("economy")
	for unit: Dictionary in _data("units")["units"]:
		var body: String = catalog.articles["unit_" + String(unit["id"])].body
		var prices: Dictionary = economy["units"][unit["id"]]
		assert_string_contains(body, "Health: %d" % int(unit["hp"]))
		assert_string_contains(body, "%s grain, %s gold" % [
			str(prices["upkeep"]).trim_suffix(".0"), str(prices["gold_upkeep"]).trim_suffix(".0")])
		for resource: String in prices["cost"]:
			if int(prices["cost"][resource]) > 0:
				assert_string_contains(body, "%d %s" % [int(prices["cost"][resource]), resource])
	for building: Dictionary in economy["buildings"]:
		var body: String = catalog.articles["building_" + String(building["id"])].body
		var levels: Array = building["levels"]
		for i: int in levels.size():
			assert_string_contains(body, "Level %d ·" % (i + 1))
			for resource: String in levels[i]["cost"]:
				assert_string_contains(body, "%d %s" % [int(levels[i]["cost"][resource]), resource])
	var terrain: Dictionary = _data("terrain")
	var roads: Dictionary = _data("trade_roads")
	for id: String in terrain["routes"]:
		var body: String = catalog.articles["route_" + id].body
		assert_string_contains(body, "Army march speed: %d%%" % roundi(100.0 * float(terrain["routes"][id]["march_speed"])))
		assert_string_contains(body, "Caravan speed: %d%%" % roundi(100.0 * float(roads["routes"][id]["speed"])))
	assert_string_contains(catalog.articles["caravans"].body, "up to %d units" % int(roads["units_per_caravan"]))
	var combat: Dictionary = _data("combat")
	for id: String in combat["stances"]:
		assert_string_contains(catalog.articles["stance_" + id].body,
			"Damage dealt: %d%%" % roundi(100.0 * float(combat["stances"][id]["dealt"])))
	var late: Dictionary = _data("late_game")
	for id: String in late["wonders"]:
		var wonder: Dictionary = late["wonders"][id]
		var body: String = catalog.articles["wonder_" + id].body
		assert_string_contains(body, "%d stages" % int(wonder["stages"]))
		assert_string_contains(body, "Crowns on completion: +%d" % int(wonder["crowns"]))


func test_search_cross_links_and_back_work_through_controls() -> void:
	var panel: Encyclopedia = _encyclopedia()
	panel.search_field.text = "  trained FOOTMAN "
	panel.search_field.text_changed.emit(panel.search_field.text)
	var result := panel.content.find_child("Article_unit_trained_footman", false, false) as Button
	assert_not_null(result, "Case-insensitive search finds a unit outside the selected category")
	result.pressed.emit()
	assert_eq(panel.article_id, "unit_trained_footman")
	var link := panel.content.find_child("Article_building_military", true, false) as Button
	link.pressed.emit()
	assert_eq(panel.article_id, "building_military")
	panel.back_button.pressed.emit()
	assert_eq(panel.article_id, "unit_trained_footman")
	panel.back_button.pressed.emit()
	assert_eq(panel.article_id, "")
	assert_not_null(panel.content.find_child("Article_unit_trained_footman", false, false))
	panel.search_field.text = "sAwMiLl"
	panel.search_field.text_changed.emit(panel.search_field.text)
	assert_not_null(panel.content.find_child("Article_building_sawmill", false, false))
	panel.search_field.text_submitted.emit(panel.search_field.text)
	assert_eq(panel.article_id, "building_sawmill")
	await wait_process_frames(1)


func test_pause_menu_and_guide_read_more_return_to_their_callers() -> void:
	Game.new_game(216)
	Game.paused = false
	var menu: Control = load("res://scripts/ui/pause_menu.gd").new()
	menu.theme = UiTheme.get_theme()
	add_child_autofree(menu)
	menu.open()
	var entry := menu.column.get_node("EncyclopediaButton") as Button
	entry.pressed.emit()
	assert_true(menu.encyclopedia.visible)
	menu.encyclopedia.close()
	assert_true(menu.visible)
	assert_true(menu.column.is_visible_in_tree())
	assert_true(Game.paused)
	(menu.column.get_node("HowToPlayButton") as Button).pressed.emit()
	var read_more := menu.how_to_play.content.find_child("Read_caravans", true, false) as Button
	read_more.pressed.emit()
	assert_eq(menu.encyclopedia.article_id, "caravans")
	menu.encyclopedia.close()
	assert_true(menu.how_to_play.visible)
	assert_true(read_more.has_focus())
	menu.close()
	assert_false(Game.paused)
	await wait_process_frames(1)

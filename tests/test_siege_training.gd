extends GutTest
## Issue #150 regression: "I could only build one siege engine". Training
## several siege units in a row must work, and every one must show up: in
## the Train row count (recruits join the army, not the garrison) and as a
## figure in the army column (siege was cut off by the 24-figure cap).

const ArmyVisualScript := preload("res://scripts/world/army_visual.gd")

var town: Town


func before_each() -> void:
	Game.new_game(7)
	Game.paused = true
	Game.ai_enabled = false
	town = Game.player_town()
	town.training.clear()
	town.units = {"footman": 30}
	town.away = {}
	Game.armies.clear()
	for r: String in Defs.RESOURCE_IDS:
		town.stock[r] = 10000.0
	town.set_level("town_hall", 3)
	town.set_level("siege_workshop", 2)


func after_each() -> void:
	Game.paused = false


func _step_for(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		Game.step(minf(0.1, left))
		left -= 0.1


func _army_units(u: String) -> int:
	var n: int = 0
	for a: Army in Game.armies_of("player"):
		n += int(a.units.get(u, 0))
	return n


func test_three_catapults_in_a_row_with_enough_resources() -> void:
	var a: Army = Game.create_army("player", {"footman": 30})
	assert_not_null(a)
	for i: int in 3:
		assert_eq(Military.train_block_reason(town, "catapult", 1), "", "catapult %d can be queued" % (i + 1))
		assert_true(Game.request_training("player", "catapult", 1, "", "siege_workshop"), "catapult %d queued" % (i + 1))
		_step_for(Military.unit_train_time(town, "catapult") + 0.2)
	assert_eq(int(a.units.get("catapult", 0)), 3, "all three join the army")
	assert_eq(MilitaryTab.owned_count(town, "catapult"), 3, "Train row counts the army's catapults")


func test_three_catapults_queued_back_to_back() -> void:
	for i: int in 3:
		assert_true(Game.request_training("player", "catapult", 1, "", "siege_workshop"))
	assert_eq(Military.queue_of(town, "siege_workshop").size(), 3)
	_step_for(Military.unit_train_time(town, "catapult") * 3.0 + 0.5)
	assert_eq(_army_units("catapult"), 3)


func test_three_siege_engines_in_a_row() -> void:
	for i: int in 3:
		assert_true(Game.request_training("player", "siege_engine", 1, "", "siege_workshop"), "siege engine %d" % (i + 1))
		_step_for(Military.unit_train_time(town, "siege_engine") + 0.2)
	assert_eq(_army_units("siege_engine"), 3)


func test_train_tab_keeps_the_catapult_button_enabled() -> void:
	var tab: MilitaryTab = MilitaryTab.new()
	tab.section = "train"
	tab.town_id = "player"
	tab.building_filter = "siege_workshop"
	add_child_autofree(tab)
	tab.refresh()
	var row: Dictionary = tab._unit_rows["catapult"]
	for i: int in 3:
		assert_false((row["button"] as Button).disabled, "Train enabled before catapult %d" % (i + 1))
		assert_true(tab.train("catapult", 1))
		_step_for(Military.unit_train_time(town, "catapult") + 0.2)
		tab.refresh()
	assert_string_contains((row["label"] as Label).text, "(3)")
	assert_false((row["button"] as Button).disabled)


func test_army_column_draws_every_siege_unit() -> void:
	var kinds: Array[String] = ArmyVisualScript.figure_kinds({"footman": 30, "catapult": 3})
	assert_lte(kinds.size(), ArmyVisualScript.MAX_FIGURES)
	assert_eq(kinds.count("catapult"), 3, "three catapults, three figures")
	assert_gt(kinds.count("footman"), 0)
	var mixed: Array[String] = ArmyVisualScript.figure_kinds({"footman": 40, "bowman": 2, "siege_engine": 1})
	assert_eq(mixed.count("siege_engine"), 1)
	assert_gt(mixed.count("bowman"), 0, "every type gets a figure")
	assert_eq(ArmyVisualScript.figure_kinds({"footman": 5}).size(), 5)

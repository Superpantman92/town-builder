extends GutTest
## Wall v2 (docs/REDESIGN_ECONOMY_SLOTS.md sections 9, 13 and 15): five levels
## bought from the town centre, stone + gold costs, Town Hall gates, the
## defender bonus list, archer damage and the AI's raid response.

func before_each() -> void:
	Game.new_game(1503)
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	Game.paused = false
	Game.match_over = false


func _town() -> Town:
	var t: Town = Town.create_start("w", "Walls", "player", Color.BLUE)
	for r: String in Defs.RESOURCE_IDS:
		t.stock[r] = 5000 if r == "gold" else 5000.0
	return t


func test_wall_is_data_driven_from_level_1_to_5_without_a_plot() -> void:
	var d: Dictionary = Defs.building("wall")
	assert_false(Town.uses_plot("wall"), "the Wall is bought from the town centre")
	assert_eq(int(d["max_level"]), 5)
	assert_eq(Town.level_cost("wall", 1), {"stone": 60.0, "gold": 2.0})
	assert_eq(Town.level_time("wall", 1), 30.0)
	assert_eq(Town.level_cost("wall", 2), {"stone": 200.0, "gold": 10.0})
	assert_eq(Town.level_time("wall", 2), 60.0)
	assert_eq(Town.level_cost("wall", 3), {"stone": 500.0, "gold": 25.0})
	assert_eq(Town.level_time("wall", 3), 120.0)
	assert_eq(Town.level_cost("wall", 4), {"stone": 900.0, "gold": 50.0})
	assert_eq(Town.level_time("wall", 4), 180.0)
	assert_eq(Town.level_cost("wall", 5), {"stone": 1500.0, "gold": 80.0})
	assert_eq(Town.level_time("wall", 5), 240.0)
	assert_eq((d["effects"]["defender_bonus"] as Array), [0.15, 0.30, 0.50, 0.75, 1.00])


func test_wall_upgrade_pays_stone_and_gold_and_queues_from_the_town_centre() -> void:
	var t: Town = _town()
	assert_eq(t.upgrade_block_reason("wall"), "")
	assert_true(t.start_upgrade("wall"))
	assert_eq(float(t.stock["stone"]), 4940.0, "60 stone")
	assert_eq(Treasury.gold(t), 4998, "2g")
	assert_eq(t.queue.size(), 1)
	assert_eq(String(t.queue[0]["target"]), "wall")
	t.advance_queue(30.1)
	assert_eq(t.level("wall"), 1)


func test_town_hall_gates_match_the_spec() -> void:
	var t: Town = _town()
	t.set_level("town_hall", 1)
	assert_eq(Town.town_hall_needed("wall", 2), 1, "L1/L2 work at TH1")
	t.set_level("wall", 2)
	assert_eq(t.upgrade_block_reason("wall"), "Needs Town Hall 2", "L3 needs TH2")
	t.set_level("town_hall", 2)
	assert_eq(t.upgrade_block_reason("wall"), "")
	t.set_level("wall", 3)
	assert_eq(t.upgrade_block_reason("wall"), "Needs Town Hall 3", "L4 needs TH3")
	t.set_level("town_hall", 3)
	assert_eq(t.upgrade_block_reason("wall"), "")
	t.set_level("wall", 4)
	assert_eq(t.upgrade_block_reason("wall"), "", "L5 works at TH3")
	t.set_level("wall", 5)
	assert_eq(t.upgrade_block_reason("wall"), "Max level")


func test_defender_bonus_is_the_data_list_in_combat() -> void:
	for level: int in [1, 2, 3, 4, 5]:
		var expected: float = [0.15, 0.30, 0.50, 0.75, 1.00][level - 1]
		assert_almost_eq(Military.wall_defence_bonus(level), expected, 0.001, "Wall L%d" % level)
	var sim: BattleSim = BattleSim.new(BattleSim.Context.TOWN_HOLD, 1, 1)
	var foot: BattleSim.Soldier = sim.add_soldier("footman", 1, Vector2.ZERO, null, true)
	assert_almost_eq(foot.armour, 2.0 * 1.15, 0.001, "L1 armour +15%")
	assert_almost_eq(foot.dmin, 11.0 * 1.15, 0.001, "L1 damage +15%")
	var archer: BattleSim.Soldier = sim.add_soldier("bowman", 1, Vector2.ZERO, null, true)
	assert_almost_eq(archer.accuracy, 0.58 * 1.15, 0.001, "L1 accuracy +15%")
	var sim5: BattleSim = BattleSim.new(BattleSim.Context.TOWN_HOLD, 5, 1)
	var foot5: BattleSim.Soldier = sim5.add_soldier("footman", 1, Vector2.ZERO, null, true)
	assert_almost_eq(foot5.armour, 2.0 * 2.0, 0.001, "L5 armour +100%")
	var archer5: BattleSim.Soldier = sim5.add_soldier("bowman", 1, Vector2.ZERO, null, true)
	assert_almost_eq(archer5.accuracy, 0.95, 0.001, "L5 accuracy +100% is capped at 0.95")
	assert_almost_eq(sim5.gate_max_hp, 9000.0 * 0.4, 0.001, "L5 wall HP is data-driven")


func test_wall_archer_damage_grows_15_percent_per_level() -> void:
	var t: Town = Town.create_start("w", "Walls", "baron", Color.RED)
	t.units = {"bowman": 10}
	var dps_open: float = Outskirts.wall_archer_dps(t, "footman")
	for level: int in [1, 2, 3, 4, 5]:
		t.set_level("wall", level)
		var dps: float = Outskirts.wall_archer_dps(t, "footman")
		assert_almost_eq(dps, dps_open * (1.0 + 0.15 * level), 0.001, "Wall L%d archer damage" % level)


func test_build_tab_exposes_upgrade_wall_with_cost() -> void:
	var t: Town = Game.player_town()
	t.set_level("town_hall", 2)
	t.stock["stone"] = 5000.0
	t.stock["gold"] = 500
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var ui: Control = main.ui
	ui.call("open_modal", "build")
	await wait_process_frames(1)
	var card: Control = ui.modal.build_tab.find_child("wall", true, false) as Control
	assert_not_null(card, "the town-centre Wall card")
	var button: Button = card.find_child("Action", true, false)
	assert_not_null(button)
	assert_string_contains(button.text, "Upgrade Wall")
	var prices: Dictionary = ui.modal.build_tab._rows["wall"]["prices"]
	var stone: Label = prices["stone"]
	var gold: Label = prices["gold"]
	assert_true(stone.is_visible_in_tree())
	assert_eq((stone.get_parent().get_node("Icon") as TextureRect).texture, UiTheme.icon("stone"))
	assert_true(gold.is_visible_in_tree())
	assert_eq(gold.text, "2")


func test_ai_upgrades_the_wall_when_raided_often() -> void:
	var t: Town = Game.town("baron")
	for b: String in (Defs.ai["opening"] as Array):
		if t.count_of(b) == 0:
			t.set_level(b, 1)
	for b: String in ["woodcutter", "quarry"]:
		while t.count_of(b) < AiController.opening_wanted(b):
			t.start_build(t.free_plot_for(b), b)
	t.advance_queue(1000.0)
	t.stock["stone"] = 500.0
	t.stock["wood"] = 100.0
	t.stock["iron"] = 20.0
	t.stock["gold"] = 100
	var ai: AiController = Game.ai["baron"]
	Game._note_raid_suffered("baron")
	Game._note_raid_suffered("baron")
	assert_eq(ai.spend_build(t), "wall", "two raids make the Wall the next build")
	assert_eq(String(t.queue[0]["target"]), "wall")
	assert_eq(Treasury.gold(t), 98, "the 2g Wall L1 cost was paid")

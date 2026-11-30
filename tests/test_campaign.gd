extends GutTest
## The campaign uses the normal build, market, army and save entry points.

const PROGRESS_FIXTURE := "user://test_campaign_progress.json"
const SAVE_FIXTURE := "campaign_test"

var _old_progress_path: String
var _old_loose_units: bool
var _old_reduce_motion: bool


func before_each() -> void:
	_old_progress_path = CampaignProgress.path
	CampaignProgress.path = PROGRESS_FIXTURE
	assert_false(FileAccess.file_exists(PROGRESS_FIXTURE))
	_old_loose_units = Game.allow_loose_units
	_old_reduce_motion = Settings.reduce_motion
	Settings.reduce_motion = false
	Game.allow_loose_units = false
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	for path: String in [PROGRESS_FIXTURE, PROGRESS_FIXTURE + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	CampaignProgress.path = _old_progress_path
	SaveGame.delete_slot(SAVE_FIXTURE)
	Game.allow_loose_units = _old_loose_units
	Settings.reduce_motion = _old_reduce_motion
	Game.ai_enabled = false
	Game.arc_enabled = false
	Game.loaded_from_save = false
	Game.new_game(1, "normal", 3)
	Game.paused = true


func _start(index: int, skip: bool = false) -> void:
	assert_true(Game.start_campaign(String(Campaign.missions()[index]["id"]), skip))
	Game.paused = true


func _step_for(seconds: int) -> void:
	for _s: int in seconds:
		if Game.match_over:
			break
		Game.step(1.0)


func _rally_army() -> Army:
	Game.step(1.0)
	var formed: Array[Army] = Game.armies_of(Game.PLAYER_TOWN)
	assert_eq(formed.size(), 1, "Starting troops are assigned to a rally army")
	return formed.front() if not formed.is_empty() else null


func _goal(id: String) -> Dictionary:
	for row: Dictionary in Game.campaign.rows:
		if row["id"] == id:
			return row
	return {}


func test_mission_definitions_and_real_maps() -> void:
	assert_eq(Campaign.missions().size(), 6)
	var ids: Dictionary = {}
	var seeds: Dictionary = {}
	var towns: Dictionary = {}
	for t: Dictionary in Defs.map["towns"]:
		towns[t["owner"]] = t["id"]
	var used_types: Dictionary = {}
	for i: int in Campaign.missions().size():
		var mission: Dictionary = Campaign.missions()[i]
		assert_false(ids.has(mission["id"]))
		ids[mission["id"]] = true
		var seed_value: int = int(mission["seed"])
		assert_true(seed_value > 0 and float(seed_value) == float(mission["seed"]))
		assert_false(seeds.has(seed_value))
		seeds[seed_value] = true
		assert_has(MapGen.STYLES, String(mission["style"]))
		assert_has(MapGen.SIZES, String(mission["size"]))
		assert_has(Difficulty.levels(), String(mission["difficulty"]))
		assert_eq(mission["features"], Array(Campaign.FEATURES.slice(0, i + 1)))
		var roster: Dictionary = mission["rivals"]
		assert_has(roster, mission["lord"])
		for owner: String in roster:
			assert_has(towns, owner)
			assert_has(Defs.ai["personalities"], roster[owner])
		var start: Dictionary = mission["start"]
		for resource: String in start["stock"]:
			assert_has(Defs.RESOURCE_IDS, resource)
			assert_gte(float(start["stock"][resource]), 0.0)
		for building: String in start["buildings"]:
			assert_false(Defs.level_def(building, int(start["buildings"][building])).is_empty())
			assert_has(mission["features"], Campaign.building_feature(building))
		for unit: String in start["units"]:
			assert_has(Defs.units, unit)
		assert_gt((mission["goals"] as Array).size(), 0)
		var goal_ids: Dictionary = {}
		for goal: Dictionary in (mission["goals"] as Array) + (mission["bonus"] as Array):
			assert_false(goal_ids.has(goal["id"]))
			goal_ids[goal["id"]] = true
			assert_has(Campaign.GOAL_TYPES, goal["type"])
			used_types[goal["type"]] = true
			assert_gt(int(goal["target"]), 0)
			assert_ne(String(goal["text"]), "")
			match String(goal["type"]):
				"building":
					assert_false(Defs.level_def(goal["building"], int(goal["target"])).is_empty())
				"bank_sold":
					assert_has(Bank.RESOURCES, goal["resource"])
				"alliance":
					assert_has(roster, goal["lord"])
				"stance":
					assert_true(Combat.valid_stance(goal["stance"]))
				"raids_survived":
					assert_eq(int(goal["target"]), (mission["raid_times_s"] as Array).size())
		var mid_goal: String = mission.get("mid_goal", "")
		if mid_goal != "":
			assert_has(goal_ids, mid_goal)
		_start(i)
		assert_eq(Game.match_seed, seed_value)
		assert_eq(Game.ai.size(), roster.size())
		for owner: String in roster:
			assert_eq(Game.ai[towns[owner]].personality, Defs.ai["personalities"][roster[owner]])
		assert_eq(Game.map_data, MapGen.generate(seed_value, mission["style"], mission["size"], roster.size(), roster))
	assert_eq(used_types.size(), Campaign.GOAL_TYPES.size())


func test_each_goal_type_at_threshold() -> void:
	var facts: Dictionary = {"building": {"market": 2}, "bank_sold": {"wood": 40},
		"trained": 8, "road_posts": 3, "stance": {"defensive": true}, "raids_survived": 3,
		"battle_wins": 2, "forts": 2, "alliance": ["merchant"], "crowns": 10}
	for mission: Dictionary in Campaign.missions():
		var run := Campaign.new()
		run.mission_id = mission["id"]
		assert_false(run.won())
		assert_eq(run.update({}).size(), 0)
		assert_false(run.won())
		var all: Array = (mission["goals"] as Array) + (mission["bonus"] as Array)
		var mission_facts: Dictionary = facts.duplicate(true)
		for goal: Dictionary in all:
			if goal["type"] == "building":
				mission_facts["building"][goal["building"]] = int(goal["target"])
			assert_eq(Campaign.goal_value(goal, {}), 0, String(goal["id"]))
		assert_eq(run.update(mission_facts).size(), all.size())
		assert_true(run.won())
		assert_eq(run.stars(), (mission["bonus"] as Array).size())
		assert_eq(run.update(mission_facts).size(), 0, "No repeated completion notices")
		run.update({})
		assert_false(run.won())
		assert_eq(run.update(mission_facts).size(), 0, "Reacquisition does not repeat the notice")


func test_progress_unlocks_in_order_and_keeps_best_stars() -> void:
	var first: String = Campaign.missions()[0]["id"]
	var second: String = Campaign.next_id(first)
	assert_true(CampaignProgress.unlocked(first, CampaignProgress.read()))
	assert_false(CampaignProgress.unlocked(second, CampaignProgress.read()))
	assert_eq(CampaignProgress.record(first, 0), OK)
	assert_true(CampaignProgress.unlocked(second, CampaignProgress.read()))
	assert_false(CampaignProgress.unlocked(Campaign.next_id(second), CampaignProgress.read()))
	assert_eq(CampaignProgress.record(first, 1), OK)
	assert_eq(CampaignProgress.record(first, 0), OK)
	assert_eq(int(CampaignProgress.read()[first]), 1)


func test_ashford_smoke_runs_for_three_minutes_and_wins_by_building() -> void:
	_start(0)
	Game.ai_enabled = true
	var ashford: Town = Game.town(Game.PLAYER_TOWN)
	assert_eq(ashford.stock["wood"], 125.0)
	assert_eq(ashford.level("farm"), 1)
	assert_false(Game.request_build(ashford.id, ashford.free_plot_for("market"), "market"))
	assert_false(Game.bank_sell(ashford.id, "grain", 8))
	assert_true(Game.request_build(ashford.id, ashford.free_plot_for("woodcutter"), "woodcutter"))
	assert_true(Game.request_build(ashford.id, ashford.free_plot_for("quarry"), "quarry"))
	_step_for(180)
	assert_eq(Game.clock, 180.0)
	assert_false(Game.match_over)
	assert_true(Game.armies.is_empty())
	assert_true(bool(_goal("quarry").get("done", false)))
	assert_eq(Game.voice.feed[0]["kind"], "campaign_start")
	assert_true(Game.campaign.mid_told)
	assert_true(Game.request_upgrade(ashford.id, "town_hall"))
	_step_for(50)
	assert_true(Game.match_over)
	assert_eq(Game.match_winner, Game.PLAYER_TOWN)
	assert_true(CampaignProgress.unlocked(Campaign.next_id(Game.campaign.mission_id), CampaignProgress.read()))
	assert_eq(Game.voice.feed.back()["kind"], "campaign_victory")


func test_market_mission_save_and_resume_preserves_objective_and_roster() -> void:
	_start(1, true)
	var ashford: Town = Game.player_town()
	assert_null(Game.town("baron"))
	assert_not_null(Game.town("merchant"))
	assert_true(Game.bank_sell(ashford.id, "wood", 8))
	assert_false(Game.campaign.bank_sold.has("wood"))
	assert_true(Game.request_build(ashford.id, ashford.free_plot_for("market"), "market"))
	_step_for(15)
	assert_true(Game.bank_sell(ashford.id, "wood", 16))
	_step_for(2)
	assert_eq(int(_goal("timber").get("value", -1)), 16)
	assert_eq(Game.save_match(SAVE_FIXTURE), "")
	assert_eq(SaveGame.read_header(SAVE_FIXTURE)["info"]["mission"], Game.campaign.mission_id)
	assert_true(SaveLoadPanel.slot_summary(SAVE_FIXTURE).contains("A Price for Timber"))
	Game.new_game(1)
	assert_false(Game.campaign.active())
	assert_eq(Game.load_match(SAVE_FIXTURE), "")
	Game.paused = true
	assert_eq(Game.campaign.mission_id, Campaign.missions()[1]["id"])
	assert_true(Game.campaign.story_skipped)
	assert_true(Game.voice.feed.is_empty())
	assert_true(bool(_goal("market").get("done", false)))
	assert_eq(int(_goal("timber").get("value", -1)), 16)
	assert_true(Game.campaign.announced.has("market"))
	assert_true(Game.bank_sell(ashford.id, "wood", 24))
	_step_for(3)
	assert_true(Game.match_over)
	assert_eq(Game.match_winner, Game.PLAYER_TOWN)


func test_loading_older_save_clears_campaign_state() -> void:
	Game.new_game(991, "normal", 3)
	var snapshot: Dictionary = SaveGame.snapshot(Game)
	snapshot["root"].erase("campaign")
	_start(2)
	assert_eq(SaveGame.restore(Game, snapshot), "")
	assert_false(Game.campaign.active())
	assert_true(Game.campaign.allows("crowns"))


func test_patrol_can_train_and_secure_three_distinct_posts() -> void:
	_start(2)
	var t: Town = Game.player_town()
	assert_true(Game.request_training(t.id, "footman", 8, "", "military"))
	_step_for(10)
	var armies: Array[Army] = Game.armies_of(Game.PLAYER_TOWN)
	assert_eq(armies.size(), 1)
	if armies.is_empty():
		return
	var patrol: Army = armies[0]
	assert_false(Game.set_army_stance(patrol.id, "defensive"))
	var posts: Array[String] = Game.roads.ids_of_kind("waypoint")
	for post: String in [posts[0], posts[0], posts[1], posts[2]]:
		assert_true(Game.issue_order(patrol.id, Army.Order.HALT, post))
		_step_for(ceili(patrol.eta()) + 2)
	assert_true(Game.match_over)
	assert_eq(Game.campaign.road_posts.size(), 3)


func test_scripted_raids_and_stance_can_win() -> void:
	_start(3)
	var t: Town = Game.player_town()
	var a: Army = _rally_army()
	if a == null:
		return
	assert_true(Game.issue_order(a.id, Army.Order.DEFEND_OUTSKIRTS, t.id))
	assert_true(Game.set_army_stance(a.id, "defensive"))
	_step_for(100)
	assert_eq(Game.campaign.next_raid, 1)
	var snapshot: Dictionary = SaveGame.snapshot(Game)
	assert_eq(SaveGame.restore(Game, snapshot), "")
	_step_for(400)
	assert_true(Game.match_over)
	assert_eq(Game.campaign.raids_survived, 3)
	assert_eq(Game.match_winner, Game.PLAYER_TOWN)
	assert_gte(int(Game.stats["battles_won"]), 2)


func test_timeout_defeat_keeps_progress_locked() -> void:
	_start(3, true)
	Game.step(1000.0)
	assert_eq(Game.clock, 480.0)
	assert_eq(Game.match_reason, "time")
	assert_eq(Game.match_winner, "")
	assert_true(CampaignProgress.read().is_empty())
	assert_true(Game.voice.feed.is_empty())


func test_alliance_and_battles_finish_the_same_mission() -> void:
	_start(4)
	var t: Town = Game.player_town()
	assert_true(Game.propose_alliance(t.owner, "merchant"))
	Game.stats["battles_won"] = 2
	Game.step(1.0)
	assert_eq(Game.match_winner, Game.PLAYER_TOWN)
	assert_eq(Game.forts.size(), 0)


func test_campaign_crowns_take_priority_over_skirmish_conditions() -> void:
	_start(5)
	assert_eq(Game.crown_target_for(Game.PLAYER_TOWN), 10)
	assert_eq(Game.crown_target_for("baron"), Crowns.target())
	var t: Town = Game.player_town()
	t.set_level("town_hall", 5)
	Game.crowns.milestones = {"great_walls": Game.PLAYER_TOWN, "grand_market": Game.PLAYER_TOWN,
		"royal_treasury": Game.PLAYER_TOWN, "great_host": Game.PLAYER_TOWN}
	Game.step(1.0)
	assert_eq(Game.crowns_of(Game.PLAYER_TOWN), 10)
	assert_eq(Game.forts.size(), 0)
	assert_eq(Game.match_reason, "objectives")
	assert_eq(Game.campaign.stars(), 1)


func test_title_mission_map_and_match_hud() -> void:
	var menu: Node = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	add_child_autofree(menu)
	menu.find_child("CampaignButton", true, false).pressed.emit()
	var panel: CampaignMap = menu.campaign_panel
	assert_true(panel.visible)
	var first: String = Campaign.missions()[0]["id"]
	var second: String = Campaign.next_id(first)
	assert_false(panel.find_child(first, true, false).disabled)
	assert_true(panel.find_child(second, true, false).disabled)
	panel.find_child(first, true, false).pressed.emit()
	assert_eq(panel.title_label.text, String(Campaign.missions()[0]["name"]))
	assert_not_null(panel.find_child("LordPortrait", true, false).texture)
	panel.close()
	assert_not_null(panel.find_child(first, true, false))
	menu.queue_free()
	await wait_process_frames(1)
	_start(0)
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	main.campaign_cinematic.skip()
	var goals: Control = main.find_child("CampaignGoals", true, false)
	assert_not_null(goals)
	var toggle: Button = goals.find_child("ToggleObjectives", true, false)
	toggle.button_pressed = false
	assert_false(goals._list.visible)
	assert_false(main.arc_hud.strip.visible)
	main.ui.open_modal("trade")
	assert_false(main.ui.modal.trade_board.is_visible_in_tree())
	assert_null(main.find_child("DiplomacyButton", true, false))
	var ashford: Town = Game.player_town()
	ashford.set_level("quarry", 1)
	ashford.set_level("town_hall", 2)
	Game.step(1.0)
	assert_true(main.campaign_cinematic.active)
	assert_false(main.campaign_result.visible)
	assert_true(CampaignProgress.unlocked(second, CampaignProgress.read()))
	main.campaign_cinematic.skip()
	assert_true(main.campaign_result.visible)
	assert_not_null(main.campaign_result.find_child("NextMission", true, false))

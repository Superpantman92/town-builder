extends GutTest

const TEST_SLOT := "onboarding-test"
const TEST_PROGRESS := "user://onboarding-test.cfg"
const TEST_SETTINGS := "user://onboarding-settings-test.cfg"
var _hidden: bool
var _settings_path: String
var _reduce_motion: bool


func before_each() -> void:
	_hidden = Settings.hide_hints
	_settings_path = Settings.path
	_reduce_motion = Settings.reduce_motion
	Settings.hide_hints = false
	Settings.reduce_motion = true
	Settings.path = TEST_SETTINGS
	Game.new_game(216)
	Game.paused = true


func after_each() -> void:
	Settings.path = _settings_path
	Settings.hide_hints = _hidden
	Settings.reduce_motion = _reduce_motion
	Game.paused = false
	SaveGame.delete_slot(TEST_SLOT)
	for path: String in [TEST_PROGRESS, TEST_SETTINGS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _hints() -> ContextHints:
	var hint := ContextHints.new()
	hint.theme = UiTheme.get_theme()
	add_child_autofree(hint)
	return hint


func _fire(id: String) -> void:
	match id:
		"caravan_ambushes":
			Game.caravan_ambushed.emit({"owner": Game.PLAYER_TOWN}, "baron", "a ford", true)
		"joint_attacks":
			Game.proposal_received.emit({"kind": "joint_op", "to": Game.PLAYER_TOWN})
		"aid":
			Game.proposal_received.emit({"kind": "aid", "to": Game.PLAYER_TOWN})
		"crises":
			Game.late_game_event.emit({"kind": "crisis"})
		"title_contests":
			Game.late_game_event.emit({"kind": "title_contest"})
		"wonders":
			Game.late_game_event.emit({"kind": "wonder_started"})
		"embargoes":
			Game.embargo_changed.emit("baron", Game.PLAYER_TOWN, true)
		"trade_pacts":
			Game.proposal_received.emit({"kind": "trade_pact", "to": Game.PLAYER_TOWN})


func test_each_context_hint_fires_once_and_finds_its_article() -> void:
	var hint: ContextHints = _hints()
	var catalog := EncyclopediaCatalog.new()
	for id: String in ContextHints.ARTICLES:
		assert_true(catalog.articles.has(id))
		_fire(id)
		assert_true(hint.visible, id)
		assert_eq(hint.article_id, id)
		_fire(id)
		(hint.find_child("Dismiss", true, false) as Button).pressed.emit()
		assert_false(hint.visible, "%s has no duplicate queued" % id)
		_fire(id)
		assert_false(hint.visible, "%s never repeats in the match" % id)
	Game.new_game(216)
	_fire("crises")
	assert_eq(hint.article_id, "crises", "A new match resets the first-encounter hints")


func test_hints_queue_and_open_the_linked_article() -> void:
	var hint: ContextHints = _hints()
	var menu: Control = load("res://scripts/ui/pause_menu.gd").new()
	menu.theme = UiTheme.get_theme()
	add_child_autofree(menu)
	hint.article_requested.connect(menu.open_encyclopedia)
	_fire("joint_attacks")
	_fire("crises")
	_fire("crises")
	assert_eq(hint.article_id, "joint_attacks")
	(hint.find_child("LearnMore", true, false) as Button).pressed.emit()
	assert_true(menu.encyclopedia.visible)
	assert_eq(menu.encyclopedia.article_id, "joint_attacks")
	menu.encyclopedia.close()
	assert_eq(hint.article_id, "crises")
	hint.dismiss()
	assert_false(hint.visible)


func test_ignores_unrelated_events_and_honours_the_persisted_setting() -> void:
	var hint: ContextHints = _hints()
	Game.caravan_ambushed.emit({"owner": "merchant"}, "baron", "a ford", true)
	Game.proposal_received.emit({"kind": "joint_op", "to": "baron"})
	Game.embargo_changed.emit("baron", Game.PLAYER_TOWN, false)
	Game.late_game_event.emit({"kind": "crisis_end"})
	assert_false(hint.visible)
	_fire("crises")
	assert_true(hint.visible)
	var options: ScreenPanel = load("res://scripts/ui/settings_panel.gd").new()
	add_child_autofree(options)
	var check := options.find_child("HideHints", true, false) as CheckButton
	check.button_pressed = true
	assert_true(Settings.hide_hints)
	assert_false(hint.visible)
	_fire("title_contests")
	assert_false(hint.visible)
	Settings.hide_hints = false
	Settings.load_settings()
	assert_true(Settings.hide_hints)
	check.button_pressed = false
	_fire("title_contests")
	assert_eq(hint.article_id, "title_contests")


func test_saving_hint_progress_keeps_seen_and_queued_hints() -> void:
	var original: ContextHints = _hints()
	_fire("crises")
	_fire("title_contests")
	assert_eq(Game.save_match(TEST_SLOT), "")
	original.save_progress(TEST_SLOT, TEST_PROGRESS)

	assert_eq(Game.load_match(TEST_SLOT), "")
	var loaded: ContextHints = _hints()
	loaded._restore_progress(TEST_SLOT, TEST_PROGRESS)
	assert_eq(loaded.article_id, "title_contests")
	loaded.dismiss()
	_fire("crises")
	_fire("title_contests")
	assert_false(loaded.visible)

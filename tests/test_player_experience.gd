extends GutTest
## Issue #167: guided first match, advisor tips, grain warning, overlay layout.

const Tutorial := preload("res://scripts/ui/tutorial.gd")
const TipCard := preload("res://scripts/ui/advisor_tip_card.gd")

var _guided_done: bool
var _tips: bool
var _settings_path: String


func before_each() -> void:
	_guided_done = Settings.guided_done
	_tips = Settings.tips
	_settings_path = Settings.path
	Settings.path = "user://test_player_experience.cfg"
	Game.new_game(7, "normal", 3)
	Game.tutorial_done = false
	Game.guided_match = true


func after_each() -> void:
	Settings.guided_done = _guided_done
	Settings.tips = _tips
	Settings.path = _settings_path
	Game.tutorial_done = false
	Game.guided_match = false
	Game.paused = false


func _tutorial() -> Control:
	var tut: Control = Tutorial.new()
	add_child_autofree(tut)
	return tut


# --- Guided first match -----------------------------------------------------

func test_steps_cover_the_requested_chain() -> void:
	var ids: Array[String] = []
	for s: Dictionary in Tutorial.STEPS:
		ids.append(String(s["id"]))
		assert_false(String(s["text"]).is_empty())
	assert_eq(ids, ["producer", "town_hall", "military", "mixed_army", "stance", "raid", "report",
		"sell_price", "commander", "crowns"] as Array[String])


func test_steps_complete_from_game_state_and_signals() -> void:
	var tut: Control = _tutorial()
	assert_true(tut.visible)
	assert_eq(tut.current_id(), "producer")
	assert_false(tut.check(), "nothing built yet")
	var t: Town = Game.town("player")
	var outside: int = -1
	var inside: int = -1
	for i: int in t.plots.size():
		if not bool(t.plots[i]["inside"]) and outside < 0:
			outside = i
		if bool(t.plots[i]["inside"]) and inside < 0:
			inside = i
	t.plots[outside]["building"] = "farm"
	t.plots[outside]["level"] = 1
	Game.build_finished.emit("player", Town.plot_target(outside), 1)
	assert_eq(tut.current_id(), "town_hall")
	t.levels["town_hall"] = int(t.levels["town_hall"]) + 1
	t.plots[inside]["building"] = "military"
	t.plots[inside]["level"] = 1
	tut.check()
	assert_eq(tut.current_id(), "mixed_army", "town hall and military both done")
	t.units = {"footman": 3, "bowman": 2}
	tut.check()
	assert_eq(tut.current_id(), "stance")
	var a: Army = Game.create_army("player", {"footman": 3, "bowman": 2})
	assert_not_null(a)
	assert_true(Game.set_army_stance(a.id, Combat.stance_ids()[-1]))
	assert_eq(tut.current_id(), "raid")
	Game.raid_launched.emit(a.id, ["baron"])
	assert_eq(tut.current_id(), "report")
	Game.ui_milestone.emit("report_read")
	assert_eq(tut.current_id(), "sell_price")
	Game.player_town().stock["wood"] = 50.0
	assert_gt(Game.market_sell("player", "wood"), 0)
	assert_eq(tut.current_id(), "commander")
	tut.flags["commander"] = true
	tut.check()
	assert_eq(tut.current_id(), "crowns", "the crown step waits for Got it")
	assert_true((tut.find_child("Next", true, false) as Button).visible)
	tut.advance()
	assert_false(tut.visible)
	assert_true(Game.tutorial_done)
	assert_true(Settings.guided_done)


func test_skip_step_and_end_tutorial() -> void:
	var tut: Control = _tutorial()
	(tut.find_child("SkipStep", true, false) as Button).pressed.emit()
	assert_eq(tut.current_id(), "town_hall")
	(tut.find_child("Skip", true, false) as Button).pressed.emit()
	assert_false(tut.visible)
	assert_true(Settings.guided_done)


func test_runs_on_first_match_and_replays_on_request() -> void:
	Game.guided_match = false
	Settings.guided_done = false
	assert_true(Tutorial.should_run(), "first match")
	Settings.guided_done = true
	assert_false(Tutorial.should_run(), "done once: not again by default")
	Game.guided_match = true
	assert_true(Tutorial.should_run(), "New Game > Guided match replays it")


func test_main_scene_highlights_the_step_control() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var tut: Control = main.find_child("Tutorial", true, false)
	assert_true(tut.visible)
	assert_eq(tut.highlighted_name(), "BuildModeButton")
	tut.advance()
	assert_eq(tut.highlighted_name(), "TownCard")


# --- Advisor tips -----------------------------------------------------------

## A Military L1 on the first inside plot and a few footmen at home.
func _military(t: Town) -> void:
	for p: Dictionary in t.plots:
		if bool(p["inside"]):
			p["building"] = "military"
			p["level"] = 1
			break
	t.units["footman"] = int(t.units.get("footman", 0)) + 4

func _starve(t: Town) -> void:
	for p: Dictionary in t.plots:
		if String(p["building"]) == "farm":
			p["building"] = ""
	t.units = {"footman": 60}
	t.stock["grain"] = 40.0


func test_grain_eta_and_warning() -> void:
	var t: Town = Game.town("player")
	_starve(t)
	var eta: float = AdvisorTips.grain_eta_s(t)
	assert_lt(eta, 150.0)
	assert_gt(eta, 0.0)
	var tips := AdvisorTips.new()
	var w: Dictionary = tips.grain_warning(Game)
	assert_eq(w["title"], "Grain running out")
	assert_string_contains(String(w["text"]), "granary empty in")
	t.units = {}
	assert_true(tips.grain_warning(Game).is_empty(), "no soldiers: nothing deserts")


func test_tip_card_grain_fixes() -> void:
	var t: Town = Game.town("player")
	_starve(t)
	t.stock["gold"] = 500
	var card: Control = TipCard.new()
	add_child_autofree(card)
	var shown: Dictionary = card.refresh()
	assert_eq(shown.get("kind", ""), "grain")
	assert_true(card.visible)
	assert_true(card.buy_button.visible)
	var before: float = float(t.stock["grain"])
	assert_gt(card.buy_grain(), 0, "one click buys grain")
	assert_gt(float(t.stock["grain"]), before)
	card.stop_selling_grain()
	assert_eq(int(Game.ask_of("player", "grain").get("available", 1)), 0, "grain kept off the market")
	_starve(t)
	card.refresh()
	card.dismiss()
	assert_false(card.visible)
	assert_true(card.refresh().is_empty() or card.current.get("kind", "") != "grain", "snoozed after dismiss")


func test_counter_suggestion_names_a_counter_unit() -> void:
	var s: String = AdvisorTips.counter_suggestion({"footman": 10})
	assert_false(s.is_empty())
	assert_string_contains(s, "strong vs")


func test_tips_are_one_time_and_rate_limited() -> void:
	var tips := AdvisorTips.new()
	var t: Town = Game.town("player")
	_military(t)
	var a: Army = Game.create_army("player", {"footman": 2})
	assert_not_null(a)
	var first: Dictionary = tips.next_tip(Game)
	assert_false(first.is_empty())
	assert_true(tips.next_tip(Game).is_empty(), "rate-limited")
	Game.clock += tips.min_gap_s + 1.0
	var second: Dictionary = tips.next_tip(Game)
	assert_ne(second.get("id", ""), first["id"], "never the same tip twice")


func test_military_intel_tip_when_one_army() -> void:
	var tips := AdvisorTips.new()
	_military(Game.town("player"))
	assert_not_null(Game.create_army("player", {"footman": 2}))
	var ids: Array = []
	for c: Dictionary in tips.candidates(Game):
		ids.append(c["id"])
	assert_has(ids, "military_intel")


func test_tips_toggle_hides_tips_but_not_grain() -> void:
	Settings.tips = false
	_military(Game.town("player"))
	assert_not_null(Game.create_army("player", {"footman": 2}))
	var card: Control = TipCard.new()
	add_child_autofree(card)
	assert_true(card.refresh().is_empty(), "tips off")
	_starve(Game.town("player"))
	assert_eq(card.refresh().get("kind", ""), "grain", "grain warning still shows")


func test_settings_has_tips_toggle() -> void:
	var panel: Control = preload("res://scripts/ui/settings_panel.gd").new()
	add_child_autofree(panel)
	var check: CheckButton = panel.find_child("Tips", true, false)
	assert_not_null(check)
	check.toggled.emit(false)
	assert_false(Settings.tips)


# --- Overlay layout (bug sweep) ----------------------------------------------

func _right_column(view: Vector2) -> Rect2:
	return Rect2(view.x - UiTheme.STRIP_W - 330.0, UiTheme.TOP_BAR_H + 8.0, 322.0, 70.0)


func test_banner_clears_crown_strip_at_720p_and_150pct() -> void:
	for view: Vector2 in [Vector2(1280, 720), Vector2(1280, 720) / 1.5]:
		var crowns: Rect2 = _right_column(view)
		var tut := Rect2(10, UiTheme.TOP_BAR_H + 8.0, UiTheme.CARD_W, 140)
		for left: float in [0.0, tut.end.x]:
			var blockers: Array[Rect2] = [crowns]
			if left > 0.0:
				blockers.append(tut)
			var r: Rect2 = OverlayLayout.banner_rect(view, Vector2(520, 110), UiTheme.TOP_BAR_H + 6.0, left, crowns.position.x, blockers)
			assert_false(r.intersects(crowns), "banner vs crown strip at %s" % view)
			if left > 0.0:
				assert_false(r.intersects(tut), "banner vs tutorial at %s" % view)
			assert_gte(r.position.x, 0.0)
			assert_lte(r.end.x, view.x - UiTheme.STRIP_W, "banner clear of the trade strip")
			assert_lte(r.end.y, view.y, "banner on screen")


func test_main_scene_banner_never_covers_the_crown_strip() -> void:
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	var r: Rect2 = main.layout_overlays()
	var crowns: Control = main.find_child("CrownStrip", true, false)
	assert_false(r.intersects(crowns.get_global_rect()))
	var tut: Control = main.find_child("Tutorial", true, false)
	if tut.visible:
		assert_false(r.intersects(tut.get_global_rect()))


# --- Scripted full match (bug sweep) -----------------------------------------

## A scripted "player" (the AI controller on the player town) plays 12 game
## minutes on Hard while the real match UI runs: the tutorial, tip card,
## grain warning and banner layout must never error or overlap the crowns.
func test_scripted_match_runs_the_ui_without_errors() -> void:
	Game.new_game(11, "hard", 3)
	Game.tutorial_done = false
	Game.guided_match = true
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	await wait_process_frames(2)
	Game.paused = true
	Game.ai["player"] = AiController.new("player", "player")
	var card: Control = main.find_child("AdvisorTipCard", true, false)
	var tut: Control = main.find_child("Tutorial", true, false)
	var crowns: Control = main.find_child("CrownStrip", true, false)
	var seen: Dictionary = {}
	for i: int in 1440:
		Game.step(0.5)
		if i % 40 == 0:
			var c: Dictionary = card.refresh()
			if not c.is_empty():
				seen[String(c.get("id", c.get("kind", "")))] = true
				card.dismiss()
			tut.check()
			var r: Rect2 = main.layout_overlays()
			assert_false(r.intersects(crowns.get_global_rect()), "banner vs crowns at %s" % Game.format_clock(Game.clock))
		if Game.match_over:
			break
	Game.ai.erase("player")
	assert_gt(Game.clock, 300.0)
	assert_gt(tut.index, 0, "the scripted player completed objectives")
	assert_false(seen.is_empty(), "the advisor spoke at least once")

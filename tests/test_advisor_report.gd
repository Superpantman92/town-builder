extends GutTest


func before_each() -> void:
	Game.new_game(128, "normal", 3)
	Game.ai_enabled = false
	Game.paused = true


func after_each() -> void:
	Game.speed = 1.0
	Game.paused = false


func test_first_report_arrives_at_ten_minutes_at_every_speed() -> void:
	for speed: float in Game.SPEEDS:
		Game.new_game(128)
		Game.set_speed(speed)
		var delivered: Array[float] = []
		var listener: Callable = func(_report: Dictionary) -> void: delivered.append(Game.clock)
		Game.advisor_report_delivered.connect(listener)
		Game.paused = false
		# This frame length doesn't divide evenly into the report interval.
		var frame: float = 0.37
		for i: int in int(600.0 / (frame * speed)):
			Game._process(frame)
		assert_true(Game.advisor_reports.is_empty(), "No early delivery at %sx" % speed)
		Game._process(frame)
		assert_eq(delivered, [600.0], "Signal clock at %sx" % speed)
		assert_eq(Game.advisor_reports[0]["at"], 600.0)
		assert_eq(Game.advisor_reports[0]["sample_at"], 300.0)
		assert_eq(Game.events[-1], "[10:00] Advisor report available")
		Game.advisor_report_delivered.disconnect(listener)


func test_leaderboards_reveal_only_the_fields_for_each_level() -> void:
	var factions: Array = ["baron", "player", "warlord", "merchant"]
	var scores: Dictionary = {"baron": 300.0, "player": 160.0, "warlord": 75.0, "merchant": 30.0}
	var current: Dictionary = {
		"at": 300.0, "economy": scores, "military": {"baron": 900.0, "player": 300.0, "warlord": 100.0, "merchant": 20.0},
		"alliances": ["baron|warlord"],
	}
	var prior: Dictionary = {
		"economy": {"baron": 200.0, "player": 160.0, "warlord": 90.0, "merchant": 20.0},
		"military": {"baron": 900.0, "player": 320.0, "warlord": 80.0, "merchant": 20.0},
	}
	for level: int in 4:
		var report: Dictionary = AdvisorReport.reveal(current, prior, "player", level, 600.0)
		assert_eq(report.has("alliances"), level >= 2)
		if level >= 2:
			assert_eq(report["alliances"], ["baron|warlord"])
		for board: String in AdvisorReport.BOARDS:
			assert_eq(report[board]["total"], 4)
			var rows: Array[Dictionary] = report[board]["rows"]
			if level == 0:
				assert_eq(rows, [{"rank": 2}] as Array[Dictionary])
				continue
			assert_eq(rows.size(), 4)
			for i: int in rows.size():
				var row: Dictionary = rows[i]
				assert_eq(row["rank"], i + 1)
				assert_eq(row["owner"], factions[i])
				assert_eq(row.has("band"), level == 2)
				assert_eq(row.has("score"), level == 3)
				assert_eq(row.has("trend"), level == 3)
				if level == 2:
					assert_eq(row["band"], ["Dominant", "Strong", "Moderate", "Weak"][i])
				elif level == 3:
					assert_eq(row["score"], current[board][factions[i]])
					var trends: Array = [1, 0, -1, 1] if board == "economy" else [0, -1, 1, 0]
					assert_eq(row["trend"], trends[i])


func test_power_includes_output_stock_and_units_away_once() -> void:
	var player: Town = Game.player_town()
	player.stock = {"wood": 20.0, "iron": 10.0, "gold": 5, "silver": 0}
	player.set_level("town_hall", 2)
	player.set_level("woodcutter", 1)
	player.units = {"footman": 3, "bowman": 2}
	var army: Army = Game.create_army("player", {"footman": 1, "bowman": 2})
	assert_not_null(army)
	var snapshot: Dictionary = AdvisorReport.snapshot(0.0, ["player"], [player], Game.armies, Game.engagements, Game.diplomacy)
	assert_eq(snapshot["economy"]["player"], 18.0, "12.5 wood + 1.0 tax + (20 wood + 10 iron × 2 + 5 gold) / 10")
	assert_eq(snapshot["military"]["player"], 55.0, "3 Footmen at 13 and 2 Bowmen at 8")


func test_report_uses_five_minute_old_scores_and_alliances() -> void:
	Game.diplomacy.make_alliance("player", "baron")
	Game.diplomacy.make_alliance("warlord", "merchant")
	Game.town("baron").set_level("watchtower", 3)
	var player: Town = Game.player_town()
	player.stock = {"wood": 100.0, "stone": 0.0, "iron": 0.0, "grain": 0.0, "gold": 0, "silver": 0}
	player.units = {}
	Game.step(300.0)
	assert_true(Game.advisor_reports.is_empty())
	player.stock["wood"] = 300.0
	Game.diplomacy.break_alliance("warlord", "merchant")
	Game.step(300.0)
	var first: Dictionary = Game.advisor_reports[0]
	assert_eq(first["level"], 3, "allied Watchtower is used at delivery")
	assert_eq(first["alliances"], ["baron|player", "merchant|warlord"])
	assert_eq(_row(first, "economy", "player")["score"], 10.0)
	assert_eq(_row(first, "military", "player")["score"], 0.0)
	Game.step(600.0)
	var second: Dictionary = Game.advisor_reports[1]
	assert_eq(second["at"], 1200.0)
	assert_eq(second["sample_at"], 900.0)
	assert_eq(second["alliances"], ["baron|player"])
	assert_eq(_row(second, "economy", "player")["score"], 30.0)
	assert_eq(_row(second, "economy", "player")["trend"], 1)
	Game.new_game(128)
	assert_true(Game.advisor_reports.is_empty())


func _row(report: Dictionary, board: String, owner: String) -> Dictionary:
	for row: Dictionary in report[board]["rows"]:
		if row["owner"] == owner:
			return row
	return {}


func test_match_delivers_toast_and_modal_and_reopens_original_from_log() -> void:
	var main: Node3D = preload("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	Game.ai_enabled = false
	Game.step(605.0)
	var ui: Control = main.ui
	var report: ScreenPanel = ui.advisor_panel
	assert_true(report.visible)
	var timestamp: Label = report.content.get_child(0)
	assert_eq(timestamp.text, "10:00 · Data from 05:00 · Intel L0")
	await wait_process_frames(1)
	assert_true(ui.toasts.visible)
	var toast: PanelContainer = ui.toasts.get_child(ui.toasts.get_child_count() - 1)
	assert_eq((toast.get_child(0) as Label).text, "[10:00] Advisor report available")
	assert_true(ui.back_out())
	await wait_for_signal(report.closed, 0.5)
	assert_false(report.visible)
	Game.player_town().set_level("watchtower", 3)
	# Ordinary log lines can roll off while an advisor report stays readable.
	for i: int in 60:
		Game.log_event("Event %d" % i)
	ui.top_bar.log_pressed.emit()
	assert_true(ui.log_panel.visible)
	var entry: Button = ui._log_reports.get_child(0)
	assert_eq(entry.text, "[10:00] Read Advisor Report")
	entry.pressed.emit()
	assert_true(report.visible)
	assert_eq(timestamp.text, "10:00 · Data from 05:00 · Intel L0")

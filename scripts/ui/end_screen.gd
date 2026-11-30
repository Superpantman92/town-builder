extends PanelContainer
## Victory / defeat screen (issue #164): verdict, crowns-over-time chart,
## key battles, best commander, units trained / lost, gold earned, and
## Play again / Continue watching / Main menu. Built from MatchSummary.

const MENU_SCENE := "res://scenes/menu.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"

var _title: Label
var _subtitle: Label
var _stats: Label
var chart: Control
var summary: Dictionary = {}
var continue_button: Button
## Issue #214: the chronicle scroll page and its buttons.
var scroll: ChronicleScroll
var chronicle_button: Button
var copy_button: Button
var _stats_page: Array[Control] = []
## Issue #217: plays the recorded match back in spectator mode.
var replay_button: Button


class CrownChart extends Control:
	## {owner: Array[Vector2(t, crowns)]}
	var series: Dictionary = {}
	var target: int = 12

	func _draw() -> void:
		var r := Rect2(Vector2(28, 6), size - Vector2(36, 20))
		draw_rect(r, Color(0, 0, 0, 0.25))
		var t_max: float = 60.0
		var c_max: float = float(target)
		for o: String in series:
			for p: Vector2 in (series[o] as Array):
				t_max = maxf(t_max, p.x)
				c_max = maxf(c_max, p.y)
		var font: Font = get_theme_default_font()
		var ty: float = r.position.y + r.size.y * (1.0 - float(target) / c_max)
		draw_dashed_line(Vector2(r.position.x, ty), Vector2(r.end.x, ty), UiTheme.GOLD, 1.0, 4.0)
		draw_string(font, Vector2(2, ty + 4), str(target), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UiTheme.GOLD)
		draw_string(font, Vector2(r.end.x - 40, size.y - 2), Game.format_clock(t_max), HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
		for o: String in series:
			var pts: PackedVector2Array = []
			for p: Vector2 in (series[o] as Array):
				pts.append(r.position + Vector2(p.x / t_max * r.size.x, r.size.y * (1.0 - p.y / c_max)))
			if pts.size() >= 2:
				draw_polyline(pts, CrownChart.color_of(o), 2.0 if o == Game.PLAYER_TOWN else 1.5)

	static func color_of(o: String) -> Color:
		if o == Game.PLAYER_TOWN:
			return Palette.lord(o, Color(0.35, 0.6, 1.0))
		var t: Town = Game.town(o)
		return Palette.lord(o, t.color if t != null else Color.GRAY)


func _ready() -> void:
	name = "EndScreen"
	process_mode = Node.PROCESS_MODE_ALWAYS
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 34)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 15)
	col.add_child(_subtitle)
	var head := Label.new()
	head.text = "Crowns over time"
	head.add_theme_font_size_override("font_size", 13)
	head.add_theme_color_override("font_color", UiTheme.GOLD)
	col.add_child(head)
	chart = CrownChart.new()
	chart.name = "CrownChart"
	chart.custom_minimum_size = Vector2(520, 140)
	col.add_child(chart)
	_stats = Label.new()
	_stats.name = "Stats"
	_stats.add_theme_font_size_override("font_size", 13)
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats.custom_minimum_size.x = 520
	col.add_child(_stats)
	_stats_page = [head, chart, _stats]
	scroll = ChronicleScroll.new()
	scroll.visible = false
	col.add_child(scroll)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	var again := Button.new()
	again.name = "PlayAgain"
	again.theme_type_variation = "GoldButton"
	again.text = "Play again"
	again.pressed.connect(func() -> void:
		Game.new_game(-1, Game.difficulty, Game.ai_count, Game.map_style, Game.map_size)
		Game.paused = false
		get_tree().change_scene_to_file(MAIN_SCENE))
	row.add_child(again)
	continue_button = Button.new()
	continue_button.name = "ContinueWatching"
	continue_button.text = "Continue watching"
	continue_button.tooltip_text = "Close this screen and let the world play on"
	continue_button.pressed.connect(func() -> void:
		Game.continue_watching()
		hide())
	row.add_child(continue_button)
	chronicle_button = Button.new()
	chronicle_button.name = "ChronicleButton"
	chronicle_button.text = "Chronicle"
	chronicle_button.tooltip_text = "Read the chronicle of this match: its great moments and heroes"
	chronicle_button.pressed.connect(func() -> void: show_page(not scroll.visible))
	row.add_child(chronicle_button)
	copy_button = Button.new()
	copy_button.name = "CopyChronicle"
	copy_button.text = "Copy chronicle"
	copy_button.tooltip_text = "Copy the chronicle as text to share"
	copy_button.pressed.connect(copy_chronicle)
	row.add_child(copy_button)
	replay_button = Button.new()
	replay_button.name = "WatchReplay"
	replay_button.text = "Watch replay"
	replay_button.tooltip_text = "Play this match back (1x / 4x / 16x) as a spectator"
	replay_button.pressed.connect(watch_replay)
	row.add_child(replay_button)
	var menu := Button.new()
	menu.name = "MainMenu"
	menu.text = "Main menu"
	menu.pressed.connect(func() -> void:
		Game.stop_replay()
		get_tree().change_scene_to_file(MENU_SCENE))
	row.add_child(menu)
	Game.match_ended.connect(show_result)
	hide()


func _exit_tree() -> void:
	if Game.match_ended.is_connected(show_result):
		Game.match_ended.disconnect(show_result)


func show_result(won: bool) -> void:
	summary = MatchSummary.build(Game)
	_title.text = "Victory!" if won else "Defeat"
	_title.add_theme_color_override("font_color", Color(1, 0.85, 0.3) if won else Color(0.9, 0.3, 0.25))
	var who: String = "You" if won else String(summary.get("winner_name", ""))
	var why: String = MatchSummary.reason_text(String(summary.get("reason", "")))
	_subtitle.text = "%s won: %s" % [who, why] if who != "" and why != "" else ""
	chart.set("series", summary["series"])
	chart.set("target", Crowns.target())
	chart.queue_redraw()
	_stats.text = stats_text(summary)
	copy_button.text = "Copy chronicle"
	scroll.show_chronicle(Game.chronicle, Game.realm_fate())
	show_page(true)
	# Watching on only makes sense while some lord still plays.
	continue_button.visible = Game.arc_enabled
	replay_button.visible = replay_available()
	show()


## Shows the chronicle scroll (true) or the stats page (false).
func show_page(chronicle: bool) -> void:
	scroll.visible = chronicle
	for c: Control in _stats_page:
		c.visible = not chronicle
	chronicle_button.text = "Match stats" if chronicle else "Chronicle"


## Copies the chronicle text to the clipboard. Returns the text.
func copy_chronicle() -> String:
	var text: String = Game.chronicle_text()
	DisplayServer.clipboard_set(text)
	copy_button.text = "Copied!"
	return text
## The finished match's replay file (saved by Game at match end) or the one
## being watched.
func replay_available() -> bool:
	return Replay.exists(Game.match_seed) or Game.is_spectating()


func watch_replay() -> void:
	var r: Replay = Replay.load_file(Replay.path_for(Game.match_seed)) if not Game.is_spectating() else Game.playback
	if r == null:
		return
	Game.start_replay(r)
	get_tree().change_scene_to_file(MAIN_SCENE)


static func stats_text(s: Dictionary) -> String:
	var lines: PackedStringArray = []
	lines.append("Difficulty: %s    Rivals: %d    Match time: %s" % [Difficulty.display_name(String(s.get("difficulty", Game.difficulty))),
		int(s.get("ai_count", Game.ai_count)), Game.format_clock(float(s.get("time", 0.0)))])
	lines.append("Crowns: %s" % _crowns_line(s.get("crowns", {})))
	lines.append("Battles won / lost: %d / %d    Units trained / lost: %d / %d    Gold earned: %d" % [
		int(s["battles_won"]), int(s["battles_lost"]), int(s["units_trained"]), int(s["units_lost"]), int(s["gold_earned"])])
	var bc: Dictionary = s.get("best_commander", {})
	if not bc.is_empty():
		lines.append("Best commander: %s (L%d, %d victories, %d kills%s)" % [String(bc["name"]), int(bc["level"]),
			int(bc["victories"]), int(bc["kills"]), ", fell" if bool(bc["fallen"]) else ""])
	var battles: Array = s.get("key_battles", [])
	if not battles.is_empty():
		lines.append("Key battles:")
		for b: Dictionary in battles:
			lines.append("  [%s] %s (%d units) %s" % [Game.format_clock(float(b["time"])), String(b["title"]), int(b["size"]), String(b["verdict"])])
	var ev: Dictionary = s.get("events", {})
	if not ev.is_empty():
		var parts: PackedStringArray = []
		for k: String in ev:
			parts.append("%s x%d" % [String(WorldEvents.def(k).get("name", k)), int(ev[k])])
		lines.append("World events: " + ", ".join(parts))
	var late: PackedStringArray = s.get("late_game", PackedStringArray())
	if not late.is_empty():
		lines.append("Wonders, titles and crises:")
		for l: String in late:
			lines.append("  " + l)
	if int(s.get("coalitions", 0)) > 0 or int(s.get("oaths", 0)) > 0:
		lines.append("Coalitions formed: %d    Vengeance oaths: %d" % [int(s["coalitions"]), int(s["oaths"])])
	return "\n".join(lines)


static func _crowns_line(c: Dictionary) -> String:
	var parts: PackedStringArray = []
	for o: String in c:
		parts.append("%s %d" % [Game.owner_name(o).trim_prefix("The "), int(c[o])])
	return ", ".join(parts)

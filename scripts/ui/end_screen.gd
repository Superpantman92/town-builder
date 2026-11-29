extends PanelContainer
## Victory / defeat screen with match stats, Play again and Main menu.

const MENU_SCENE := "res://scenes/menu.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"

var _title: Label
var _stats: Label


func _ready() -> void:
	name = "EndScreen"
	process_mode = Node.PROCESS_MODE_ALWAYS
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	add_child(col)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 34)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	_stats = Label.new()
	_stats.add_theme_font_size_override("font_size", 15)
	col.add_child(_stats)
	var row := HBoxContainer.new()
	col.add_child(row)
	var again := Button.new()
	again.name = "PlayAgain"
	again.theme_type_variation = "GoldButton"
	again.text = "Play again"
	again.pressed.connect(func() -> void:
		Game.new_game(-1, Game.difficulty)
		Game.paused = false
		get_tree().change_scene_to_file(MAIN_SCENE))
	row.add_child(again)
	var menu := Button.new()
	menu.name = "MainMenu"
	menu.text = "Main menu"
	menu.pressed.connect(func() -> void: get_tree().change_scene_to_file(MENU_SCENE))
	row.add_child(menu)
	Game.match_ended.connect(show_result)
	hide()


func _exit_tree() -> void:
	if Game.match_ended.is_connected(show_result):
		Game.match_ended.disconnect(show_result)


func show_result(won: bool) -> void:
	_title.text = "Victory!" if won else "Defeat"
	_title.add_theme_color_override("font_color", Color(1, 0.85, 0.3) if won else Color(0.9, 0.3, 0.25))
	var s: Dictionary = Game.stats
	_stats.text = "\n".join([
		"Match time: %s" % Game.format_clock(Game.clock),
		"Towns held: %d of 4" % Game.towns_held(Game.PLAYER_TOWN),
		"Battles won / lost: %d / %d" % [int(s["battles_won"]), int(s["battles_lost"])],
		"Units trained / lost: %d / %d" % [int(s["units_trained"]), int(s["units_lost"])],
		"Resources gathered: %d" % int(s["gathered"]),
	])
	show()

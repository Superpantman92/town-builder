extends Control
## Pause menu (C3): Esc at the end of the Esc chain or the top bar's Menu.
## Dims the map, pauses the game while open (restores the previous pause
## state on Resume) and offers Resume, Settings, How to Play, Restart and
## Quit to Menu as 280x56 buttons.

const MENU_SCENE := "res://scenes/menu.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"

var column: VBoxContainer
var settings: ScreenPanel
var how_to_play: ScreenPanel
## Issue #170: Save / Load screens.
var save_panel: ScreenPanel
var load_panel: ScreenPanel
var _was_paused: bool = false


func _ready() -> void:
	name = "PauseMenu"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.5)
	add_child(dim)
	column = VBoxContainer.new()
	column.name = "Column"
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.add_theme_constant_override("separation", UiTheme.GAP)
	add_child(column)
	var title := Label.new()
	title.text = "Paused"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_button("Resume", "Resume", "Back to the match (Esc)", close)
	_button("SaveButton", "Save", "Save the match to one of 3 slots", func() -> void: _sub(save_panel))
	_button("LoadButton", "Load", "Load a saved match or an autosave", func() -> void: _sub(load_panel))
	_button("SettingsButton", "Settings", "Volume, UI scale, edge scroll, hotkeys", func() -> void: _sub(settings))
	_button("HowToPlayButton", "How to Play", "The rules and every key", func() -> void: _sub(how_to_play))
	_button("Restart", "Restart", "Start this match again (same seed, difficulty and rivals)", restart)
	_button("QuitToMenu", "Quit to Menu", "Leave the match", quit_to_menu)
	settings = preload("res://scripts/ui/settings_panel.gd").new()
	how_to_play = preload("res://scripts/ui/how_to_play.gd").new()
	save_panel = preload("res://scripts/ui/save_load_panel.gd").new("save")
	load_panel = preload("res://scripts/ui/save_load_panel.gd").new("load")
	for p: ScreenPanel in [settings, how_to_play, save_panel, load_panel]:
		p.hide()
		add_child(p)
		p.closed.connect(func() -> void:
			if not UiMotion.is_closing(self):
				UiMotion.reveal(column))
	hide()
	visibility_changed.connect(_on_visibility_changed)


func _button(n: String, text: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.tooltip_text = tip
	b.theme_type_variation = "BigGold" if n in ["NewGame", "Resume"] else "BigButton"
	b.custom_minimum_size = UiTheme.MENU_BUTTON
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	column.add_child(b)
	return b


func _sub(p: ScreenPanel) -> void:
	column.hide()
	p.open()


func _on_visibility_changed() -> void:
	if visible:
		_was_paused = Game.paused
		Game.paused = true
		column.show()
		for p: ScreenPanel in [settings, how_to_play, save_panel, load_panel]:
			p.hide()
	elif not Game.match_over:
		Game.paused = _was_paused
	Game.speed_changed.emit(Game.speed)


func open() -> void:
	UiMotion.reveal(self)


func close() -> void:
	UiMotion.dismiss(self)


## Esc inside the menu: close a sub-screen, else resume.
func back() -> void:
	for p: ScreenPanel in [settings, how_to_play, save_panel, load_panel]:
		if p.visible:
			p.close()
			return
	close()


func restart() -> void:
	Game.new_game(Game.match_seed, Game.difficulty, Game.ai_count, Game.map_style, Game.map_size)
	Game.paused = false
	get_tree().change_scene_to_file(MAIN_SCENE)


func quit_to_menu() -> void:
	Game.paused = false
	get_tree().change_scene_to_file(MENU_SCENE)

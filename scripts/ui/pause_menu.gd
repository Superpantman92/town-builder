extends Control
## Pause menu (C3): Esc at the end of the Esc chain or the top bar's Menu.
## Dims the map, pauses the game while open (restores the previous pause
## state on Resume) and offers match controls, Settings and player reference.

signal photo_requested

const MENU_SCENE := "res://scenes/menu.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"

var column: VBoxContainer
var _scroll: ScrollContainer
var settings: ScreenPanel
var how_to_play: HowToPlay
var encyclopedia: Encyclopedia
## Issue #170: Save / Load screens.
var save_panel: ScreenPanel
var load_panel: ScreenPanel
var _was_paused: bool = false
var _menu_open: bool = false
var _last_button: Control
var _reference_only: bool = false
var _return_to_guide: bool = false
var _reference_focus: Control


func _ready() -> void:
	name = "PauseMenu"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.5)
	add_child(dim)
	_scroll = ScrollContainer.new()
	_scroll.set_anchors_preset(Control.PRESET_CENTER)
	_scroll.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_scroll.grow_vertical = Control.GROW_DIRECTION_BOTH
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_scroll)
	column = VBoxContainer.new()
	column.name = "Column"
	column.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override("separation", UiTheme.GAP)
	_scroll.add_child(column)
	column.minimum_size_changed.connect(_fit)
	resized.connect(_fit)
	var title := Label.new()
	title.text = "Paused"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_button("Resume", "Resume", "Back to the match (Esc)", close)
	_button("SaveButton", "Save", "Save the match to one of 3 slots", func() -> void: _sub(save_panel))
	_button("LoadButton", "Load", "Load a saved match or an autosave", func() -> void: _sub(load_panel))
	_button("PhotoButton", "Photo", "Frame and save a view of your realm", func() -> void: photo_requested.emit())
	_button("SettingsButton", "Settings", "Graphics, audio, controls and accessibility", func() -> void: _sub(settings))
	_button("HowToPlayButton", "How to Play", "Learn the rules and controls", func() -> void: _sub(how_to_play))
	_button("EncyclopediaButton", "Encyclopedia", "Search the reference (?)", open_encyclopedia)
	_button("Restart", "Restart", "Start this match again (same seed, difficulty and rivals)", restart)
	_button("QuitToMenu", "Quit to Menu", "Leave the match", quit_to_menu)
	settings = preload("res://scripts/ui/settings_panel.gd").new()
	how_to_play = HowToPlay.new()
	encyclopedia = Encyclopedia.new()
	save_panel = preload("res://scripts/ui/save_load_panel.gd").new("save")
	load_panel = preload("res://scripts/ui/save_load_panel.gd").new("load")
	for p: ScreenPanel in [settings, how_to_play, save_panel, load_panel]:
		p.hide()
		add_child(p)
		p.closed.connect(func() -> void:
			if visible and not UiMotion.is_closing(self):
				_show_buttons())
	encyclopedia.hide()
	add_child(encyclopedia)
	encyclopedia.closed.connect(_on_encyclopedia_closed)
	how_to_play.article_requested.connect(open_encyclopedia)
	hide()
	visibility_changed.connect(_on_visibility_changed)


func _button(n: String, text: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.tooltip_text = tip
	b.theme_type_variation = "BigGold" if n in ["NewGame", "Resume"] else "BigButton"
	b.custom_minimum_size = UiTheme.MENU_BUTTON
	b.pressed.connect(cb)
	column.add_child(b)
	return b


func _sub(p: ScreenPanel) -> void:
	_last_button = get_viewport().gui_get_focus_owner()
	_scroll.hide()
	p.open()


func _on_visibility_changed() -> void:
	# The camera can hide the entire overlay without opening or closing the menu.
	if visible == _menu_open:
		return
	_menu_open = visible
	if _menu_open:
		_was_paused = Game.paused
		Game.paused = true
		_last_button = column.get_node("Resume")
		for p: ScreenPanel in [settings, how_to_play, save_panel, load_panel, encyclopedia]:
			p.hide()
		_show_buttons()
	else:
		if not Game.match_over:
			Game.paused = _was_paused
		if is_instance_valid(_reference_focus) and _reference_focus.is_visible_in_tree():
			_reference_focus.grab_focus()
		_reference_focus = null
		_reference_only = false
		_return_to_guide = false
	Game.speed_changed.emit(Game.speed)


func _show_buttons() -> void:
	_fit()
	UiMotion.reveal(_scroll)
	if is_instance_valid(_last_button) and column.is_ancestor_of(_last_button):
		_last_button.grab_focus()
	else:
		(column.get_node("Resume") as Button).grab_focus()


func _fit() -> void:
	var desired: Vector2 = column.get_combined_minimum_size()
	var extent := Vector2(minf(size.x - 24.0, desired.x + 20.0), minf(size.y - 12.0, desired.y))
	extent = extent.max(Vector2.ZERO)
	_scroll.offset_left = -extent.x * 0.5
	_scroll.offset_right = extent.x * 0.5
	_scroll.offset_top = -extent.y * 0.5
	_scroll.offset_bottom = extent.y * 0.5


func open() -> void:
	UiMotion.reveal(self)


func close() -> void:
	UiMotion.dismiss(self)


func encyclopedia_shortcut() -> void:
	if encyclopedia.visible and is_visible_in_tree():
		encyclopedia.close()
	elif not visible or _scroll.visible or how_to_play.visible:
		open_encyclopedia()


func open_encyclopedia(id: String = "") -> void:
	if not visible:
		_reference_focus = get_viewport().gui_get_focus_owner()
		open()
		_reference_only = true
	_return_to_guide = how_to_play.visible
	if _return_to_guide:
		how_to_play.hide()
	elif _scroll.visible:
		_last_button = get_viewport().gui_get_focus_owner()
	_scroll.hide()
	encyclopedia.open_article(id)


func _on_encyclopedia_closed() -> void:
	if _reference_only:
		close()
	elif _return_to_guide:
		_return_to_guide = false
		how_to_play.return_from_article()
	else:
		_show_buttons()


## Esc inside the menu: close a sub-screen, else resume.
func back() -> void:
	for p: ScreenPanel in [encyclopedia, settings, how_to_play, save_panel, load_panel]:
		if p.visible:
			p.close()
			return
	close()


func restart() -> void:
	Game.restart_match()
	get_tree().change_scene_to_file(MAIN_SCENE)


func quit_to_menu() -> void:
	Game.paused = false
	get_tree().change_scene_to_file(MENU_SCENE)

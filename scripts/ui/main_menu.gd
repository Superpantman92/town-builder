extends Node3D
## Main menu (docs/PHASE_C_ADDENDUM.md C3): full-screen title over the map
## with a slowly orbiting camera, large stacked 280x56 buttons: New Game,
## How to Play, Settings, Credits, Quit (hidden on web). Issue #170:
## Continue (newest save) and Load sit on top once a save exists. `?stress=1` (web) or `-- --stress` starts
## the stress test straight away; a small debug button starts it too.

const MAIN_SCENE := "res://scenes/main.tscn"
const MapBuilder := preload("res://scripts/world/map_builder.gd")
const StressTest := preload("res://scripts/world/stress_test.gd")

var ui: Control
var menu: VBoxContainer
var new_game: ScreenPanel
var how_to_play: ScreenPanel
var settings: ScreenPanel
var credits: ScreenPanel
var load_panel: ScreenPanel
var continue_button: Button
var load_button: Button
var _camera: Camera3D
var _angle: float = 0.0


func _ready() -> void:
	Game.paused = true
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.68, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 0.95, 0.85)
	env.environment.ambient_light_energy = 0.4
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var world := Node3D.new()
	world.set_script(MapBuilder)
	add_child(world)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_camera.far = 1000.0
	add_child(_camera)
	_camera.current = true
	_place_camera()
	_build_ui()
	if StressTest.should_auto_start():
		start_stress_test.call_deferred()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.name = "MenuUI"
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.theme = UiTheme.get_theme()
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	# Soft vignette so the title and buttons read over the map.
	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.04, 0.06, 0.35)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(shade)
	var col := VBoxContainer.new()
	col.name = "Front"
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	ui.add_child(col)
	var title := Label.new()
	title.name = "Title"
	title.text = "Lumbria"
	title.theme_type_variation = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var sub := Label.new()
	sub.name = "Subtitle"
	sub.text = "Crowns & Roads"
	sub.theme_type_variation = "Heading"
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", UiTheme.TEXT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	col.add_child(gap)
	menu = VBoxContainer.new()
	menu.name = "Menu"
	menu.add_theme_constant_override("separation", UiTheme.GAP)
	menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(menu)
	new_game = preload("res://scripts/ui/new_game_panel.gd").new()
	how_to_play = preload("res://scripts/ui/how_to_play.gd").new()
	settings = preload("res://scripts/ui/settings_panel.gd").new()
	credits = preload("res://scripts/ui/credits_panel.gd").new()
	load_panel = preload("res://scripts/ui/save_load_panel.gd").new("load")
	continue_button = _button("Continue", "Continue", "Resume your newest save", continue_game)
	load_button = _button("LoadButton", "Load", "Load a saved match or an autosave", func() -> void: _open(load_panel))
	refresh_continue()
	_button("NewGame", "New Game", "Pick difficulty, rivals and seed, then start", func() -> void: _open(new_game))
	_button("HowToPlayButton", "How to Play", "The rules and every key on one page", func() -> void: _open(how_to_play))
	_button("SettingsButton", "Settings", "Volume, UI scale, edge scroll, hotkeys", func() -> void: _open(settings))
	_button("CreditsButton", "Credits", "Who made this, fonts and licences", func() -> void: _open(credits))
	var quit := _button("Quit", "Quit", "Close the game", func() -> void: get_tree().quit())
	quit.visible = not OS.has_feature("web")
	for p: ScreenPanel in [new_game, how_to_play, settings, credits, load_panel]:
		p.hide()
		ui.add_child(p)
		p.closed.connect(_show_menu)
	new_game.start_requested.connect(start_game)
	var stress := Button.new()
	stress.name = "StressTest"
	stress.text = "Stress test"
	stress.tooltip_text = "Debug: 300 soldiers fight a wall assault, FPS logged to the console (also ?stress=1)"
	stress.focus_mode = Control.FOCUS_NONE
	stress.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	stress.offset_left = -130
	stress.offset_top = -48
	stress.offset_right = -12
	stress.offset_bottom = -12
	stress.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	stress.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stress.pressed.connect(start_stress_test)
	ui.add_child(stress)
	UiMotion.fade_in(col)


func _button(n: String, text: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.tooltip_text = tip
	b.theme_type_variation = "BigGold" if n in ["NewGame", "Resume"] else "BigButton"
	b.custom_minimum_size = UiTheme.MENU_BUTTON
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	menu.add_child(b)
	return b


func _open(p: ScreenPanel) -> void:
	ui.get_node("Front").hide()
	p.open()


func _show_menu() -> void:
	UiMotion.reveal(ui.get_node("Front"))


## Esc closes the open screen.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		for p: ScreenPanel in [new_game, how_to_play, settings, credits, load_panel]:
			if p.visible:
				p.close()
				get_viewport().set_input_as_handled()
				return


## Continue / Load show only when a readable save exists.
func refresh_continue() -> void:
	var latest: String = SaveGame.latest()
	continue_button.visible = latest != ""
	load_button.visible = latest != ""
	if latest != "":
		continue_button.tooltip_text = "Resume %s (%s)" % [SaveLoadPanel.slot_title(latest), SaveLoadPanel.slot_summary(latest)]


## Loads the newest save and starts the match. Returns "" or the error.
func continue_game() -> String:
	var slot: String = SaveGame.latest()
	if slot == "":
		return "No save"
	var err: String = Game.load_match(slot)
	if err != "":
		continue_button.tooltip_text = err
		continue_button.disabled = true
		return err
	get_tree().change_scene_to_file(MAIN_SCENE)
	return ""


func difficulty() -> String:
	return new_game.call("chosen_difficulty")


func start_game(seed_value: int = -1, p_difficulty: String = "", ai_count: int = 3,
		map_style: String = MapGen.CLASSIC, map_size: String = MapGen.NORMAL) -> void:
	Game.new_game(seed_value, p_difficulty if p_difficulty != "" else difficulty(), ai_count, map_style, map_size)
	# Issue #167: New Game's "Guided match" box replays the objective chain.
	Game.guided_match = bool(new_game.call("guided_chosen"))
	if Game.guided_match:
		Game.tutorial_done = false
	Game.stress_test = false
	Game.paused = false
	get_tree().change_scene_to_file(MAIN_SCENE)


## Debug: a match that opens with a 300-unit battle and logs FPS (docs 1.7).
func start_stress_test() -> void:
	StressTest.consumed = true
	Game.new_game(-1, difficulty(), 3)
	Game.stress_test = true
	Game.paused = false
	get_tree().change_scene_to_file(MAIN_SCENE)


func _process(delta: float) -> void:
	_angle += delta * 0.05
	_place_camera()


func _place_camera() -> void:
	_camera.position = Vector3(cos(_angle) * 170.0, 110.0, sin(_angle) * 170.0)
	_camera.look_at(Vector3.ZERO, Vector3.UP)

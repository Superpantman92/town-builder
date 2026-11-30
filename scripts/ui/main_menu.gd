extends Node3D
## The title screen also routes saved matches and the debug stress shortcut.

const MAIN_SCENE := "res://scenes/main.tscn"
const TitleBackdrop := preload("res://scripts/world/title_backdrop.gd")
const StressTest := preload("res://scripts/world/stress_test.gd")

var ui: Control
var menu: VBoxContainer
var new_game: ScreenPanel
var campaign_panel: CampaignMap
var how_to_play: HowToPlay
var encyclopedia: Encyclopedia
var settings: ScreenPanel
var credits: ScreenPanel
var load_panel: ScreenPanel
var continue_button: Button
var load_button: Button
var backdrop: Node3D
var _front: ScrollContainer
var _columns: BoxContainer
var _title: Label
var _news: PanelContainer
var _last_button: Control


func _ready() -> void:
	TouchMap.configure_view(get_tree().root)
	Game.paused = true
	if StressTest.should_auto_start():
		start_stress_test.call_deferred()
		return
	backdrop = TitleBackdrop.new()
	backdrop.name = "TitleBackdrop"
	add_child(backdrop)
	_build_ui()
	_show_menu()

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.name = "MenuUI"
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.theme = UiTheme.get_theme()
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	var shade := TextureRect.new()
	shade.name = "Shade"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var ramp := GradientTexture2D.new()
	ramp.fill_from = Vector2(0, 0)
	ramp.fill_to = Vector2(1, 0)
	ramp.gradient = Gradient.new()
	ramp.gradient.offsets = PackedFloat32Array([0.0, 0.31, 0.65, 1.0])
	ramp.gradient.colors = PackedColorArray([Color("#111820"), Color(0.06, 0.08, 0.11, 0.88),
		Color(0.06, 0.08, 0.11, 0.04), Color(0.06, 0.08, 0.11, 0.22)])
	shade.texture = ramp
	ui.add_child(shade)
	_front = ScrollContainer.new()
	_front.name = "Front"
	_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_front.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_front.follow_focus = true
	ui.add_child(_front)
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for edge: String in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + edge, 24)
	_front.add_child(inset)
	_columns = BoxContainer.new()
	_columns.add_theme_constant_override("separation", 24)
	inset.add_child(_columns)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", UiTheme.GAP)
	_columns.add_child(col)
	var crest := TextureRect.new()
	crest.texture = UiTheme.icon("crest")
	crest.modulate = UiTheme.GOLD_LIGHT
	crest.custom_minimum_size = Vector2(34, 34)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(crest)
	_title = Label.new()
	_title.name = "Title"
	_title.text = "Lumbria"
	_title.theme_type_variation = "Title"
	_title.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
	col.add_child(_title)
	var sub := Label.new()
	sub.name = "Subtitle"
	sub.text = "Crowns & Roads"
	sub.theme_type_variation = "Heading"
	sub.add_theme_color_override("font_color", UiTheme.TEXT)
	col.add_child(sub)
	var rule := HSeparator.new()
	rule.custom_minimum_size.x = UiTheme.MENU_BUTTON.x
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(rule)
	menu = VBoxContainer.new()
	menu.name = "Menu"
	menu.add_theme_constant_override("separation", UiTheme.GAP)
	menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(menu)
	_build_news()
	new_game = preload("res://scripts/ui/new_game_panel.gd").new()
	campaign_panel = CampaignMap.new()
	how_to_play = HowToPlay.new()
	encyclopedia = Encyclopedia.new()
	settings = preload("res://scripts/ui/settings_panel.gd").new()
	credits = preload("res://scripts/ui/credits_panel.gd").new()
	load_panel = preload("res://scripts/ui/save_load_panel.gd").new("load")
	continue_button = _button("Continue", "Continue", "Resume your newest save", continue_game)
	_button("NewGame", "New Game", "Pick difficulty, rivals and seed, then start", func() -> void: _open(new_game))
	_button("CampaignButton", "Campaign", String(Defs.campaign["title"]), func() -> void: _open(campaign_panel))
	load_button = _button("LoadButton", "Load", "Load a saved match or an autosave", func() -> void: _open(load_panel))
	refresh_continue()
	_button("SettingsButton", "Settings", "Graphics, audio, controls and accessibility", func() -> void: _open(settings))
	_button("HowToPlayButton", "How to Play", "Learn the rules and controls", func() -> void: _open(how_to_play))
	_button("CreditsButton", "Credits", "Who made this, fonts and licences", func() -> void: _open(credits))
	var quit := _button("Quit", "Quit", "Close the game", func() -> void: get_tree().quit())
	quit.visible = not OS.has_feature("web")
	for p: ScreenPanel in [new_game, campaign_panel, how_to_play, settings, credits, load_panel]:
		p.hide()
		ui.add_child(p)
		p.closed.connect(_show_menu)
	encyclopedia.hide()
	ui.add_child(encyclopedia)
	encyclopedia.closed.connect(how_to_play.return_from_article)
	how_to_play.article_requested.connect(_open_article)
	new_game.start_requested.connect(start_game)
	campaign_panel.mission_requested.connect(start_mission)
	var stress := Button.new()
	stress.name = "StressTest"
	stress.text = "Stress test"
	UiAccessibility.set_tip(stress, "Debug: 300 soldiers fight a wall assault, FPS logged to the console (also ?stress=1)")
	stress.focus_mode = Control.FOCUS_ALL
	stress.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	stress.offset_left = -130
	stress.offset_top = -48
	stress.offset_right = -12
	stress.offset_bottom = -12
	stress.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	stress.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stress.pressed.connect(start_stress_test)
	ui.add_child(stress)
	stress.visible = OS.is_debug_build()
	_front.visibility_changed.connect(func() -> void: stress.visible = _front.visible and OS.is_debug_build())
	ui.resized.connect(_fit_front)
	_fit_front()
	UiMotion.fade_in(_front)
	if CampaignMap.title_destination != "":
		var route: String = CampaignMap.title_destination
		CampaignMap.title_destination = ""
		_front.hide()
		campaign_panel.open_from_result(route, Game.campaign.story_skipped)


func _build_news() -> void:
	_news = PanelContainer.new()
	_news.name = "WhatsNew"
	_news.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_news.size_flags_vertical = Control.SIZE_SHRINK_END
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", UiTheme.GAP)
	_news.add_child(stack)
	var heading := Label.new()
	heading.text = "What’s new"
	heading.theme_type_variation = "Heading"
	stack.add_child(heading)
	for feature: String in ["Combat stances & counters", "Commanders and veterancy",
		"Crown victory", "World events", "Diplomacy and treaties", "Save, load and autosave"]:
		var line := Label.new()
		line.text = feature
		line.add_theme_color_override("font_color", UiTheme.TEXT)
		stack.add_child(line)
	_columns.add_child(_news)


func _fit_front() -> void:
	var size: Vector2 = ui.size
	_columns.vertical = size.x < 680.0 or size.x < size.y
	_title.theme_type_variation = "TitleCompact" if _columns.vertical else "Title"
	_news.custom_minimum_size.x = minf(272.0, maxf(0.0, size.x - 64.0))
	for b: Button in menu.get_children():
		b.custom_minimum_size = Vector2(minf(UiTheme.MENU_BUTTON.x, maxf(0.0, size.x - 64.0)),
			60.0 if TouchMap.available() else (48.0 if size.y < 560.0 else UiTheme.MENU_BUTTON.y))


func _button(n: String, text: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	UiAccessibility.set_tip(b, tip)
	b.theme_type_variation = "BigGold" if n == "NewGame" else "BigButton"
	b.custom_minimum_size = UiTheme.MENU_BUTTON
	b.pressed.connect(cb)
	menu.add_child(b)
	return b


func _open(p: ScreenPanel) -> void:
	_last_button = get_viewport().gui_get_focus_owner()
	_front.hide()
	p.open()


func _open_article(id: String) -> void:
	how_to_play.hide()
	encyclopedia.open_article(id)


func _show_menu() -> void:
	UiMotion.reveal(_front)
	if is_instance_valid(_last_button) and _last_button.is_visible_in_tree():
		_last_button.grab_focus()
	else:
		var first: Button = continue_button if continue_button.visible else menu.get_node("NewGame")
		first.grab_focus()


func _process(_delta: float) -> void:
	if backdrop != null:
		Settings.sample_web_graphics(DisplayServer.window_is_focused())


## Esc closes the open screen.
func _unhandled_input(event: InputEvent) -> void:
	if ui != null and event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		for p: ScreenPanel in [encyclopedia, new_game, campaign_panel, how_to_play, settings, credits, load_panel]:
			if p.visible:
				p.close()
				get_viewport().set_input_as_handled()
				return


## Continue uses the newest readable slot; Load can display empty slots.
func refresh_continue() -> void:
	var latest: String = SaveGame.latest()
	continue_button.visible = latest != ""
	continue_button.disabled = false
	continue_button.text = "Continue"
	if latest != "":
		UiAccessibility.set_tip(continue_button, "Resume %s (%s)" % [SaveLoadPanel.slot_title(latest), SaveLoadPanel.slot_summary(latest)])


## Loads the newest save and starts the match. Returns "" or the error.
func continue_game() -> String:
	var slot: String = SaveGame.latest()
	if slot == "":
		return "No save"
	var err: String = Game.load_match(slot)
	if err != "":
		UiAccessibility.set_tip(continue_button, err)
		continue_button.disabled = true
		continue_button.text = "Continue unavailable"
		return err
	Game.set_meta(ContextHints.LOAD_SLOT, slot)
	get_tree().change_scene_to_file(MAIN_SCENE)
	return ""


func difficulty() -> String:
	return new_game.call("chosen_difficulty") if new_game != null else "normal"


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


func start_mission(id: String, skip_story: bool) -> void:
	if CampaignProgress.unlocked(id, CampaignProgress.read()) and Game.start_campaign(id, skip_story):
		get_tree().change_scene_to_file(MAIN_SCENE)


## Debug: a match that opens with a 300-unit battle and logs FPS (docs 1.7).
func start_stress_test() -> void:
	StressTest.consumed = true
	Game.new_game(-1, difficulty(), 3)
	Game.stress_test = true
	Game.paused = false
	get_tree().change_scene_to_file(MAIN_SCENE)

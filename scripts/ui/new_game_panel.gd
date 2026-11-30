extends ScreenPanel
## New Game options and a preview of the exact layout that Start will use.

signal start_requested(seed_value: int, difficulty: String, ai_count: int, map_style: String, map_size: String)

const DIFFICULTIES: Array[String] = ["easy", "normal", "hard"]

var difficulty: OptionButton
var difficulty_blurb: Label
## Issue #167: run the guided objective chain in this match.
var guided: CheckButton
var ai_count: OptionButton
## Issue #164: match time limit (30 / 45 / 60 min / unlimited).
var time_limit: OptionButton
var seed_edit: LineEdit
var start_button: Button
var map_style: OptionButton
var map_size: OptionButton
var preview: Control
var _random_seed: int = randi() % 1000000000


func _init() -> void:
	super("New Game", Vector2(560, 632))
	name = "NewGamePanel"
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	content.add_child(grid)
	difficulty = OptionButton.new()
	difficulty.name = "Difficulty"
	for d: String in DIFFICULTIES:
		difficulty.add_item(Difficulty.display_name(d))
	difficulty.select(1)
	difficulty.item_selected.connect(func(_i: int) -> void: _update_blurb())
	_row(grid, "Difficulty", difficulty)
	# Issue #167: what the chosen difficulty changes, in one line.
	difficulty_blurb = Label.new()
	difficulty_blurb.name = "DifficultyBlurb"
	difficulty_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	difficulty_blurb.custom_minimum_size = Vector2(440, 0)
	difficulty_blurb.add_theme_font_size_override("font_size", 12)
	difficulty_blurb.add_theme_color_override("font_color", UiTheme.MUTED)
	content.add_child(difficulty_blurb)
	_update_blurb()
	ai_count = OptionButton.new()
	ai_count.name = "AiCount"
	for n: int in [1, 2, 3]:
		ai_count.add_item("%d rival%s" % [n, "" if n == 1 else "s"])
	ai_count.select(2)
	ai_count.item_selected.connect(func(_i: int) -> void: _update_preview())
	_row(grid, "AI rivals", ai_count)
	time_limit = OptionButton.new()
	time_limit.name = "TimeLimit"
	for m: int in Crowns.time_limits():
		time_limit.add_item("%d min" % m if m > 0 else "Unlimited")
	time_limit.select(maxi(Crowns.time_limits().find(Game.time_limit_min), 0))
	UiAccessibility.set_tip(time_limit, "First to %d crowns wins. At the time limit the lord with the most crowns wins." % Crowns.target())
	time_limit.item_selected.connect(func(_i: int) -> void: Game.time_limit_min = chosen_time_limit())
	_row(grid, "Time limit", time_limit)
	guided = CheckButton.new()
	guided.name = "Guided"
	guided.text = "Objectives"
	UiAccessibility.set_tip(guided, "Guided match: step-by-step objectives (build, train, stance, raid, report, market, commander, crowns). Skippable at any time.")
	guided.button_pressed = not Settings.guided_done
	_row(grid, "Guided match", guided)
	map_style = OptionButton.new()
	map_style.name = "MapStyle"
	for style: String in MapGen.STYLES:
		map_style.add_item(style.capitalize())
	map_style.set_item_tooltip(0, "The original hand-built map")
	map_style.set_item_tooltip(1, "A river divides the towns. Bridges control crossings.")
	map_style.set_item_tooltip(2, "Hills and narrow approaches to the Exchange")
	map_style.set_item_tooltip(3, "More roads and an extra Market offer slot per lord")
	map_style.item_selected.connect(func(_i: int) -> void: _update_preview())
	_row(grid, "Map style", map_style)
	map_size = OptionButton.new()
	map_size.name = "MapSize"
	for map_size_id: String in MapGen.SIZES:
		map_size.add_item(map_size_id.capitalize())
	map_size.select(MapGen.SIZES.find(MapGen.NORMAL))
	map_size.item_selected.connect(func(_i: int) -> void: _update_preview())
	_row(grid, "Map size", map_size)
	var seed_row := HBoxContainer.new()
	seed_edit = LineEdit.new()
	seed_edit.name = "Seed"
	UiAccessibility.set_tip(seed_edit, "Share the seed, map style, size and rival count to reproduce a layout.")
	seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_row.add_child(seed_edit)
	var random_button := _seed_button("Random", "Generate a new seed")
	random_button.pressed.connect(_randomize_seed)
	seed_row.add_child(random_button)
	var copy_button := _seed_button("Copy", "Copy the numeric seed")
	copy_button.pressed.connect(_copy_seed)
	seed_row.add_child(copy_button)
	_row(grid, "Seed", seed_row)
	seed_row.focus_mode = Control.FOCUS_NONE
	preview = preload("res://scripts/ui/map_preview.gd").new()
	content.add_child(preview)
	seed_edit.text_changed.connect(func(_t: String) -> void: _update_preview())
	_update_preview()
	start_button = Button.new()
	start_button.name = "Start"
	start_button.text = "Start"
	start_button.theme_type_variation = "BigGold"
	start_button.custom_minimum_size = UiTheme.MENU_BUTTON
	start_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UiAccessibility.set_tip(start_button, "Start the match (Enter)")
	start_button.pressed.connect(start)
	seed_edit.text_submitted.connect(func(_t: String) -> void: start())
	scroll.get_parent().add_child(start_button)


func _row(grid: GridContainer, text: String, field: Control) -> void:
	var l := Label.new()
	l.text = text
	grid.add_child(l)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.focus_mode = Control.FOCUS_ALL
	grid.add_child(field)


func _update_blurb() -> void:
	var d: String = chosen_difficulty()
	difficulty_blurb.text = Difficulty.blurb(d)
	UiAccessibility.set_tip(difficulty, Difficulty.blurb(d))


func guided_chosen() -> bool:
	return guided.button_pressed


func open() -> void:
	guided.set_pressed_no_signal(not Settings.guided_done)
	super()


func chosen_difficulty() -> String:
	return DIFFICULTIES[maxi(difficulty.selected, 0)]


func chosen_ai_count() -> int:
	return maxi(ai_count.selected, 0) + 1


## Chosen time limit in minutes (0 = unlimited).
func chosen_time_limit() -> int:
	return Crowns.time_limits()[maxi(time_limit.selected, 0)]


## Seed from the field: digits as a number, other text hashed, blank = -1 (random).
func chosen_seed() -> int:
	var t: String = seed_edit.text.strip_edges()
	if t == "":
		return -1
	if t.is_valid_int():
		return absi(t.to_int() % 1000000000)
	return absi(t.hash()) % 1000000000


func start() -> void:
	Game.time_limit_min = chosen_time_limit()
	start_requested.emit(_effective_seed(), chosen_difficulty(), chosen_ai_count(), chosen_map_style(), chosen_map_size())


func chosen_map_style() -> String:
	return MapGen.STYLES[map_style.selected]


func chosen_map_size() -> String:
	return MapGen.NORMAL if chosen_map_style() == MapGen.CLASSIC else MapGen.SIZES[map_size.selected]


func _seed_button(label: String, tip: String) -> Button:
	var button := Button.new()
	button.name = label + "Seed"
	button.text = label
	UiAccessibility.set_tip(button, tip)
	return button


func _effective_seed() -> int:
	var seed_value: int = chosen_seed()
	return _random_seed if seed_value < 0 else seed_value


func _randomize_seed() -> void:
	_random_seed = randi() % 1000000000
	seed_edit.text = str(_random_seed)
	_update_preview()


func _copy_seed() -> void:
	seed_edit.text = str(_effective_seed())
	seed_edit.grab_focus()
	seed_edit.select_all()
	DisplayServer.clipboard_set(seed_edit.text)


func _update_preview() -> void:
	var classic: bool = chosen_map_style() == MapGen.CLASSIC
	map_size.disabled = classic
	if classic:
		map_size.select(MapGen.SIZES.find(MapGen.NORMAL))
	UiAccessibility.set_tip(map_size, "Classic always has four towns" if classic else "Small has the active lords. Normal has three or four towns. Large adds two neutral towns.")
	UiAccessibility.set_tip(ai_count, "Other capitals stay dormant" if classic else "Baron, then Warlord, then Merchant")
	seed_edit.placeholder_text = str(_random_seed)
	preview.set_map(MapGen.generate(_effective_seed(), chosen_map_style(), chosen_map_size(), chosen_ai_count()))


## "Start (Enter)" in the tooltip is a real binding when the seed field is not
## focused (the LineEdit handles Enter itself through text_submitted).
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if k.pressed and not k.echo and (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER) and not seed_edit.has_focus():
		start()
		get_viewport().set_input_as_handled()

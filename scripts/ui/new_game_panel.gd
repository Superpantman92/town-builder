extends ScreenPanel
## New Game (C3): difficulty Easy / Normal / Hard, AI count 1-3, seed
## (blank = random), Start.

signal start_requested(seed_value: int, difficulty: String, ai_count: int)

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


func _init() -> void:
	super("New Game", Vector2(520, 480))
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
	ai_count.tooltip_text = "Active AI rivals (Baron, then Warlord, then Merchant). The others stay dormant: they grow and hold their walls but never march."
	_row(grid, "AI rivals", ai_count)
	time_limit = OptionButton.new()
	time_limit.name = "TimeLimit"
	for m: int in Crowns.time_limits():
		time_limit.add_item("%d min" % m if m > 0 else "Unlimited")
	time_limit.select(maxi(Crowns.time_limits().find(Game.time_limit_min), 0))
	time_limit.tooltip_text = "First to %d crowns wins. At the time limit the lord with the most crowns wins." % Crowns.target()
	time_limit.item_selected.connect(func(_i: int) -> void: Game.time_limit_min = chosen_time_limit())
	_row(grid, "Time limit", time_limit)
	guided = CheckButton.new()
	guided.name = "Guided"
	guided.text = "Objectives"
	guided.tooltip_text = "Guided match: step-by-step objectives (build, train, stance, raid, report, market, commander, crowns). Skippable at any time."
	guided.button_pressed = not Settings.guided_done
	_row(grid, "Guided match", guided)
	seed_edit = LineEdit.new()
	seed_edit.name = "Seed"
	seed_edit.placeholder_text = "Random"
	seed_edit.tooltip_text = "Same seed = same match (blank for a random one)"
	seed_edit.custom_minimum_size = Vector2(220, 36)
	_row(grid, "Seed", seed_edit)
	start_button = Button.new()
	start_button.name = "Start"
	start_button.text = "Start"
	start_button.theme_type_variation = "BigGold"
	start_button.custom_minimum_size = UiTheme.MENU_BUTTON
	start_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start_button.tooltip_text = "Start the match (Enter)"
	start_button.focus_mode = Control.FOCUS_NONE
	start_button.pressed.connect(start)
	seed_edit.text_submitted.connect(func(_t: String) -> void: start())
	scroll.get_parent().add_child(start_button)


func _row(grid: GridContainer, text: String, field: Control) -> void:
	var l := Label.new()
	l.text = text
	grid.add_child(l)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.focus_mode = Control.FOCUS_CLICK
	grid.add_child(field)


func _update_blurb() -> void:
	var d: String = chosen_difficulty()
	difficulty_blurb.text = Difficulty.blurb(d)
	difficulty.tooltip_text = Difficulty.blurb(d)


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
		return absi(t.to_int()) % 1000000000
	return absi(t.hash()) % 1000000000


func start() -> void:
	Game.time_limit_min = chosen_time_limit()
	start_requested.emit(chosen_seed(), chosen_difficulty(), chosen_ai_count())


## "Start (Enter)" in the tooltip is a real binding when the seed field is not
## focused (the LineEdit handles Enter itself through text_submitted).
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if k.pressed and not k.echo and (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER) and not seed_edit.has_focus():
		start()
		get_viewport().set_input_as_handled()

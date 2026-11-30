class_name CampaignGoals
extends PanelContainer

var _toggle: Button
var _list: VBoxContainer
var _clock: Label
var _rows: Array[HBoxContainer] = []


func _ready() -> void:
	name = "CampaignGoals"
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	add_child(column)
	_toggle = Button.new()
	_toggle.name = "ToggleObjectives"
	_toggle.toggle_mode = true
	_toggle.button_pressed = true
	_toggle.toggled.connect(func(on: bool) -> void: _list.visible = on)
	column.add_child(_toggle)
	_clock = Label.new()
	_clock.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
	column.add_child(_clock)
	_list = VBoxContainer.new()
	column.add_child(_list)
	_list.add_theme_constant_override("separation", 4)
	for row: Dictionary in Game.campaign.rows:
		_rows.append(add_row(_list, row, 13))
	Game.campaign_goals_changed.connect(refresh)
	Game.campaign_goal_completed.connect(_celebrate)
	refresh()


func _process(_delta: float) -> void:
	var left: float = Game.time_left()
	_clock.visible = left >= 0.0
	if _clock.visible:
		_clock.text = "%s left" % Game.format_clock(ceilf(left))


func refresh() -> void:
	var required: int = 0
	var done: int = 0
	for i: int in Game.campaign.rows.size():
		var row: Dictionary = Game.campaign.rows[i]
		_update_row(_rows[i], row)
		if not bool(row["bonus"]):
			required += 1
			done += int(bool(row["done"]))
	_toggle.text = "Mission objectives  %d/%d" % [done, required]


func _celebrate(_goal: Dictionary) -> void:
	Sfx.confirm()


static func add_row(parent: VBoxContainer, row: Dictionary, font_size: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	parent.add_child(line)
	var mark := GoalMark.new()
	mark.custom_minimum_size = Vector2(14, 16)
	mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(mark)
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", font_size)
	line.add_child(label)
	_update_row(line, row)
	return line


static func _update_row(line: HBoxContainer, row: Dictionary) -> void:
	var mark: GoalMark = line.get_child(0)
	mark.done = bool(row["done"])
	mark.queue_redraw()
	var label: Label = line.get_child(1)
	var prefix: String = "Bonus · " if bool(row["bonus"]) else ""
	var progress: String = "  %d/%d" % [row["value"], row["target"]] if int(row["target"]) > 1 else ""
	label.text = "%s%s%s" % [prefix, String(row["text"]), progress]
	label.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT if mark.done else UiTheme.TEXT)


class GoalMark extends Control:
	var done: bool = false

	func _draw() -> void:
		draw_rect(Rect2(1, 3, 11, 11), UiTheme.GOLD if done else UiTheme.TEXT, false)
		if done:
			draw_polyline(PackedVector2Array([Vector2(3, 8), Vector2(6, 11), Vector2(12, 4)]), UiTheme.GOLD_LIGHT, 2.0, true)

class_name ReplayBar
extends PanelContainer
## Issue #217: spectator bar shown while a replay plays. The HUD is read-only
## (main.gd disables its input); this bar picks 1x / 4x / 16x, pauses, shows
## the replay clock and, at the end, whether the end-state hash matched.

var _clock: Label
var _status: Label
var speed_buttons: Array[Button] = []


func _ready() -> void:
	name = "ReplayBar"
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = 64.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	var title := Label.new()
	title.text = "REPLAY  seed %d" % Game.match_seed
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	row.add_child(title)
	_clock = Label.new()
	_clock.custom_minimum_size.x = 64
	row.add_child(_clock)
	var pause := Button.new()
	pause.name = "Pause"
	pause.text = "Pause"
	pause.pressed.connect(func() -> void:
		Game.paused = not Game.paused
		pause.text = "Play" if Game.paused else "Pause")
	row.add_child(pause)
	for s: float in Game.REPLAY_SPEEDS:
		var b := Button.new()
		b.name = "Speed%d" % int(s)
		b.text = "%dx" % int(s)
		b.toggle_mode = true
		b.button_pressed = is_equal_approx(Game.speed, s)
		b.pressed.connect(set_speed.bind(s))
		row.add_child(b)
		speed_buttons.append(b)
	_status = Label.new()
	_status.name = "Status"
	row.add_child(_status)
	Game.replay_finished.connect(_on_finished)


func _exit_tree() -> void:
	if Game.replay_finished.is_connected(_on_finished):
		Game.replay_finished.disconnect(_on_finished)


func set_speed(s: float) -> void:
	Game.speed = s
	for b: Button in speed_buttons:
		b.button_pressed = b.name == "Speed%d" % int(s)


func _process(_delta: float) -> void:
	_clock.text = Game.format_clock(Game.clock)


func _on_finished(matched: bool) -> void:
	_status.text = "Replay ended: same end state" if matched else "Replay ended: DESYNC (end state differs)"
	_status.add_theme_color_override("font_color", Color(0.5, 0.9, 0.5) if matched else Color(0.95, 0.35, 0.3))

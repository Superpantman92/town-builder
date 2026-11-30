extends VBoxContainer
## Toasts in the map HUD (C1): each event-log line pops in and
## fades after a few seconds. The top bar's Log button opens the full log.

const LIFETIME := 5.0
const MAX_SHOWN := 4
## Battle report toasts stay a little longer and open the report on click.
const REPORT_LIFETIME := 9.0

signal report_clicked(report: Dictionary)


func _ready() -> void:
	name = "Toasts"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_BEGIN
	add_theme_constant_override("separation", 4)
	Game.event_logged.connect(push)


func _exit_tree() -> void:
	if Game.event_logged.is_connected(push):
		Game.event_logged.disconnect(push)


func push(line: String) -> void:
	var p: PanelContainer = _toast(line)
	_add_toast(p, LIFETIME)


func _toast(line: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border: StyleBoxFlat = UiTheme.panel_box()
	border.set_content_margin_all(6)
	border.content_margin_top = 4
	border.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", border)
	var label := Label.new()
	label.text = line.replace("\r", " ").replace("\n", " ").strip_edges()
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", 12)
	panel.add_child(label)
	return panel


func _add_toast(panel: PanelContainer, lifetime: float) -> void:
	panel.set_meta("age", LIFETIME - lifetime)
	add_child(panel)
	while get_child_count() > MAX_SHOWN:
		var old: Node = get_child(0)
		remove_child(old)
		old.queue_free()


## Combat v2: a clickable battle report toast (gold edge for a win, red
## for a defeat).
func push_report(report: Dictionary) -> PanelContainer:
	var result: String = "Battle report"
	var color: Color = UiTheme.TEXT
	match int(report.get("won", -1)):
		1:
			result = "Victory"
			color = UiTheme.GOLD
		0:
			result = "Defeat"
			color = UiTheme.RED
	var p: PanelContainer = _toast("%s · %s" % [result, String(report.get("title", "Battle"))])
	p.name = "ReportToast"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.tooltip_text = "Open the battle report"
	var label: Label = p.get_child(0)
	label.add_theme_color_override("font_color", color)
	var border: StyleBoxFlat = p.get_theme_stylebox("panel")
	border.border_color = color
	p.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			report_clicked.emit(report))
	_add_toast(p, REPORT_LIFETIME)
	return p


func _process(delta: float) -> void:
	# A modal hides the stack; freezing the ages keeps short-lived events
	# (training done, outbid, attack warning) readable when it closes.
	if not is_visible_in_tree():
		return
	for c: Node in get_children():
		var p := c as Control
		var age: float = float(p.get_meta("age", 0.0)) + delta
		p.set_meta("age", age)
		p.modulate.a = clampf((LIFETIME - age) / 1.0, 0.0, 1.0)
		if age >= LIFETIME:
			remove_child(p)
			p.queue_free()

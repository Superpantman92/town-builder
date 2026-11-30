extends VBoxContainer
## Toasts top-right below the top bar (C1): each event-log line pops in and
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
	Game.event_logged.connect(push)


func _exit_tree() -> void:
	if Game.event_logged.is_connected(push):
		Game.event_logged.disconnect(push)


func push(line: String) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = line
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 300
	l.add_theme_font_size_override("font_size", 12)
	p.add_child(l)
	p.set_meta("age", 0.0)
	add_child(p)
	while get_child_count() > MAX_SHOWN:
		var old: Node = get_child(0)
		remove_child(old)
		old.queue_free()


## Combat v2: a clickable battle report toast (gold edge for a win, red
## for a defeat).
func push_report(report: Dictionary) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "ReportToast"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.tooltip_text = "Open the battle report"
	var l := Label.new()
	l.text = BattleReport.toast_text(report) + "  [Open report]"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 300
	l.add_theme_font_size_override("font_size", 12)
	match int(report.get("won", -1)):
		1:
			l.add_theme_color_override("font_color", UiTheme.GOLD)
		0:
			l.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	p.add_child(l)
	p.set_meta("age", LIFETIME - REPORT_LIFETIME)
	p.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			report_clicked.emit(report))
	add_child(p)
	while get_child_count() > MAX_SHOWN:
		var old: Node = get_child(0)
		remove_child(old)
		old.queue_free()
	return p


func _process(delta: float) -> void:
	# A modal hides the stack; freezing the ages keeps short-lived events
	# (training done, outbid, attack warning) readable when it closes.
	if not visible:
		return
	for c: Node in get_children():
		var p := c as Control
		var age: float = float(p.get_meta("age", 0.0)) + delta
		p.set_meta("age", age)
		p.modulate.a = clampf((LIFETIME - age) / 1.0, 0.0, 1.0)
		if age >= LIFETIME:
			remove_child(p)
			p.queue_free()

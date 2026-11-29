extends VBoxContainer
## Toasts top-right below the top bar (C1): each event-log line pops in and
## fades after a few seconds. The top bar's Log button opens the full log.

const LIFETIME := 5.0
const MAX_SHOWN := 4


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

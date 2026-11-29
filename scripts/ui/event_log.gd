extends PanelContainer
## Bottom-left event log: "Training complete", "Raid on X: looted ...".

const SHOWN := 7

var _label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate = Color(1, 1, 1, 0.9)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 12)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	Game.event_logged.connect(func(_line: String) -> void: refresh())
	refresh()


func refresh() -> void:
	var lines: Array[String] = Game.events.slice(maxi(Game.events.size() - SHOWN, 0))
	_label.text = "\n".join(lines) if not lines.is_empty() else "Event log"
	visible = true

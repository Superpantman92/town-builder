extends ScreenPanel
## Combat v2 battle reports (issue #153): the last ~20 reports (Game.battle_reports)
## on the left, the picked one on the right. Opened from a report toast, the
## Military tab ("Battle Reports") through the group call
## `get_tree().call_group("battle_reports", "open_list")`.

var _list: VBoxContainer
var _body: RichTextLabel
var _empty: Label
var shown_id: int = -1


func _init() -> void:
	super("Battle Reports", Vector2(760, 460))
	name = "BattleReports"
	add_to_group("battle_reports")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.GAP)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.custom_minimum_size.x = 230
	row.add_child(_list)
	_body = RichTextLabel.new()
	_body.name = "Body"
	_body.bbcode_enabled = true
	_body.fit_content = true
	_body.scroll_active = false
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_size_override("normal_font_size", 13)
	_body.add_theme_font_size_override("bold_font_size", 14)
	row.add_child(_body)
	_empty = add_text("No battles yet. Fights you take part in or can see through intel are reported here.")
	hide()


## Opens on the newest report.
func open_list() -> void:
	var all: Array[Dictionary] = Game.battle_reports
	show_report(all[all.size() - 1] if not all.is_empty() else {})


func show_report(report: Dictionary) -> void:
	shown_id = int(report.get("id", -1))
	_refresh_list()
	_empty.visible = Game.battle_reports.is_empty()
	_body.text = BattleReport.bbcode(report, UiTheme.icon_bb) if not report.is_empty() else ""
	if not report.is_empty():
		Game.ui_milestone.emit("report_read")
	scroll.scroll_vertical = 0
	if not visible:
		open()


func _refresh_list() -> void:
	for c: Node in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var all: Array[Dictionary] = Game.battle_reports
	for i: int in range(all.size() - 1, -1, -1):
		var r: Dictionary = all[i]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size.x = 230
		var head: String = "Seen"
		if int(r.get("won", -1)) == 1:
			head = "Won"
		elif int(r.get("won", -1)) == 0:
			head = "Lost"
		b.text = "%s %s · %s" % [Game.format_clock(float(r.get("time", 0.0))), head, String(r.get("title", "Battle"))]
		b.tooltip_text = String(r.get("verdict", ""))
		b.button_pressed = int(r.get("id", -2)) == shown_id
		b.toggle_mode = true
		b.pressed.connect(show_report.bind(r))
		_list.add_child(b)

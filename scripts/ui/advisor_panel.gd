extends ScreenPanel
## Displays the advisor's archived report using the match theme.

var _timestamp: Label
var _boards: HBoxContainer
var _alliances: VBoxContainer


func _init() -> void:
	super("Advisor Report", Vector2(620, 300))
	name = "AdvisorReport"
	_timestamp = add_text("")
	_timestamp.add_theme_color_override("font_color", UiTheme.GOLD)
	_boards = HBoxContainer.new()
	_boards.add_theme_constant_override("separation", UiTheme.GAP)
	content.add_child(_boards)
	_alliances = VBoxContainer.new()
	content.add_child(_alliances)
	hide()


func show_report(report: Dictionary) -> void:
	for box: Control in [_boards, _alliances]:
		for child: Node in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_boards.visible = not report.is_empty()
	_alliances.visible = report.has("alliances")
	if report.is_empty():
		_timestamp.text = "First report arrives at %s." % Game.format_clock(float(Intel.config()["report_interval_s"]))
	else:
		_timestamp.text = "%s · Data from %s · Intel L%d" % [
			Game.format_clock(report["at"]), Game.format_clock(report["sample_at"]), int(report["level"])]
		_add_board("Economic Power", report["economy"], int(report["level"]))
		_add_board("Military Power", report["military"], int(report["level"]))
		if _alliances.visible:
			_add_alliances(report["alliances"])
	scroll.scroll_vertical = 0
	open()


func _add_board(title: String, board: Dictionary, level: int) -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boards.add_child(card)
	var rows := VBoxContainer.new()
	card.add_child(rows)
	_add_label(rows, title, true)
	for row: Dictionary in board["rows"]:
		var rank: int = row["rank"]
		if level == 0:
			_add_label(rows, "You rank %s of %d" % [Game.ORDINALS[rank - 1], int(board["total"])])
			continue
		var line := HBoxContainer.new()
		rows.add_child(line)
		var who: Label = _add_label(line, "%d. %s" % [rank, Game.owner_name(row["owner"])])
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if row.has("band"):
			_add_label(line, row["band"])
		elif row.has("score"):
			var trend: int = row["trend"]
			var arrow: String = ["↓", "→", "↑"][trend + 1]
			var score: Label = _add_label(line, "%s %s" % [String.num(float(row["score"]), 2), arrow])
			score.add_theme_color_override("font_color", [UiTheme.RED, UiTheme.TEXT, UiTheme.GREEN][trend + 1])
			score.tooltip_text = ["Falling", "Steady", "Rising"][trend + 1]


func _add_alliances(pairs: Array) -> void:
	_add_label(_alliances, "Diplomacy Web", true)
	if pairs.is_empty():
		_add_label(_alliances, "No alliances at the time of this report.")
	for pair: String in pairs:
		var owners: PackedStringArray = pair.split("|")
		_add_label(_alliances, "%s and %s are allied" % [Game.owner_name(owners[0]), Game.owner_name(owners[1])])


func _add_label(parent: Control, text: String, heading: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	if heading:
		label.theme_type_variation = "Heading"
		label.add_theme_font_size_override("font_size", 16)
	parent.add_child(label)
	return label

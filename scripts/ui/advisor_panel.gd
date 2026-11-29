extends ScreenPanel
## Displays the advisor's archived report using the match theme.

var _timestamp: Label
var _boards: HBoxContainer
var _alliances: VBoxContainer
## L4 town intel and L5 intent lines.
var _intel: VBoxContainer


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
	_intel = VBoxContainer.new()
	_intel.name = "TownIntel"
	content.add_child(_intel)
	hide()


func show_report(report: Dictionary) -> void:
	for box: Control in [_boards, _alliances, _intel]:
		for child: Node in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_boards.visible = not report.is_empty()
	_alliances.visible = report.has("alliances")
	_intel.visible = report.has("towns") or report.has("intents")
	if report.is_empty():
		_timestamp.text = "First report arrives at %s." % Game.format_clock(float(Intel.config()["report_interval_s"]))
	else:
		_timestamp.text = "%s · %s · Intel L%d" % [Game.format_clock(report["at"]),
			"Live data" if bool(report.get("live", false)) else "Data from %s" % Game.format_clock(report["sample_at"]),
			int(report["level"])]
		_add_board("Economic Power", report["economy"], int(report["level"]))
		_add_board("Military Power", report["military"], int(report["level"]))
		if _alliances.visible:
			_add_alliances(report["alliances"])
		if report.has("intents"):
			_add_label(_intel, "Intent (Royal Cartographers)", true)
			if (report["intents"] as Array).is_empty():
				_add_label(_intel, "No rival is planning an attack.")
			for line: String in report["intents"]:
				_add_label(_intel, line)
		if report.has("towns"):
			_add_label(_intel, "Spy Network", true)
			for d: Dictionary in report["towns"]:
				_add_label(_intel, "%s (%s)" % [d["name"], Game.owner_name(d["owner"])]).add_theme_color_override("font_color", UiTheme.GOLD)
				for line: String in Intel.inspect_lines(d):
					var l: Label = _add_label(_intel, line)
					l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
		if row.has("units") and not (row["units"] as Dictionary).is_empty():
			var u: Label = _add_label(rows, "   " + MilitaryTab.units_text(row["units"]))
			u.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			u.add_theme_font_size_override("font_size", 12)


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

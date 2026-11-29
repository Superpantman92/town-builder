class_name MilitaryTab
extends ScrollContainer
## Train and Research tabs of the sub-screen modal: train buttons per
## building, training queues with progress and cancel, Blacksmith research
## and the garrison. `section` picks "train", "research" or "all".

const QUEUE_ROWS := 5

var section: String = "all"
var train_box: VBoxContainer
var research_box: VBoxContainer

var town_id: String = Game.PLAYER_TOWN
## unit id -> {"label": Label, "count": SpinBox, "button": Button}
var _unit_rows: Dictionary = {}
## building id -> Array of {"box": HBoxContainer, "label": Label, "bar": ProgressBar, "cancel": Button}
var _queue_rows: Dictionary = {}
## research line -> {"label": Label, "button": Button}
var _research_rows: Dictionary = {}
var _research_progress: Label
var _garrison: Label
var _away: Label


func _ready() -> void:
	name = "Military"
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(outer)
	train_box = VBoxContainer.new()
	train_box.name = "TrainBox"
	outer.add_child(train_box)
	research_box = VBoxContainer.new()
	research_box.name = "ResearchBox"
	outer.add_child(research_box)
	train_box.visible = section != "research"
	research_box.visible = section != "train"
	var list: VBoxContainer = train_box
	_garrison = Label.new()
	_garrison.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_garrison.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(_garrison)
	_away = Label.new()
	_away.add_theme_font_size_override("font_size", 12)
	list.add_child(_away)
	for b: String in (Defs.mil("training_buildings") as Array):
		list.add_child(HSeparator.new())
		var head := Label.new()
		head.text = Defs.building(b)["name"]
		head.add_theme_font_size_override("font_size", 16)
		list.add_child(head)
		for u: String in Military.units_for(b):
			list.add_child(_make_unit_row(u))
		var rows: Array = []
		for i: int in QUEUE_ROWS:
			var box := HBoxContainer.new()
			var l := Label.new()
			l.custom_minimum_size = Vector2(200, 0)
			l.add_theme_font_size_override("font_size", 12)
			box.add_child(l)
			var bar := ProgressBar.new()
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.max_value = 1.0
			bar.show_percentage = false
			box.add_child(bar)
			var cancel := Button.new()
			cancel.text = "Cancel"
			cancel.focus_mode = Control.FOCUS_NONE
			cancel.pressed.connect(_on_cancel.bind(b, i))
			box.add_child(cancel)
			list.add_child(box)
			rows.append({"box": box, "label": l, "bar": bar, "cancel": cancel})
		_queue_rows[b] = rows
	list = research_box
	var bs := Label.new()
	bs.text = "Blacksmith research"
	bs.add_theme_font_size_override("font_size", 16)
	list.add_child(bs)
	for line: String in (Defs.research["lines"] as Array):
		var row := HBoxContainer.new()
		var l := Label.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", 12)
		row.add_child(l)
		var button := Button.new()
		button.custom_minimum_size = Vector2(130, 0)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_research.bind(line))
		row.add_child(button)
		list.add_child(row)
		_research_rows[line] = {"label": l, "button": button}
	_research_progress = Label.new()
	_research_progress.add_theme_font_size_override("font_size", 12)
	list.add_child(_research_progress)


func _make_unit_row(u: String) -> Control:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 12)
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(l)
	var count := SpinBox.new()
	count.min_value = 1
	count.max_value = float(Defs.mil("max_batch_size"))
	count.value = 5
	count.custom_minimum_size = Vector2(80, 0)
	row.add_child(count)
	var button := Button.new()
	button.custom_minimum_size = Vector2(130, 0)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_on_train.bind(u))
	row.add_child(button)
	_unit_rows[u] = {"label": l, "count": count, "button": button}
	return row


func _on_train(u: String) -> void:
	Game.request_training(town_id, u, int((_unit_rows[u]["count"] as SpinBox).value))
	refresh()


func _on_cancel(b: String, index: int) -> void:
	Game.cancel_training(town_id, b, index)
	refresh()


func _on_research(line: String) -> void:
	Game.request_research(town_id, line)
	refresh()


func refresh() -> void:
	var t: Town = Game.town(town_id)
	if t == null:
		return
	_garrison.text = "Garrison: %s" % units_text(t.units)
	_away.text = "Out marching: %s" % units_text(t.away)
	for u: String in _unit_rows:
		var row: Dictionary = _unit_rows[u]
		var d: Dictionary = Defs.unit(u)
		var req: String = Military.requirement_reason(t, u)
		var n: int = int((row["count"] as SpinBox).value)
		(row["label"] as Label).text = "%s  (%d)  %s each" % [d["name"], int(t.units.get(u, 0)), cost_short(Military.batch_cost(u, 1))]
		(row["label"] as Label).tooltip_text = unit_tooltip(t, u)
		(row["label"] as Label).modulate = Color(1, 1, 1, 0.5) if req != "" else Color.WHITE
		var reason: String = Military.train_block_reason(t, u, n)
		var b: Button = row["button"]
		b.disabled = reason != ""
		b.text = "Train %d" % n if reason == "" else reason
		b.tooltip_text = unit_tooltip(t, u)
	for b: String in _queue_rows:
		var q: Array = Military.queue_of(t, b)
		var rows: Array = _queue_rows[b]
		for i: int in rows.size():
			var r: Dictionary = rows[i]
			(r["box"] as Control).visible = i < q.size()
			if i >= q.size():
				continue
			var batch: Dictionary = q[i]
			(r["label"] as Label).text = "%d/%d %s  %s" % [int(batch["count"]), int(batch["total"]), Defs.unit(batch["unit"])["name"], Game.format_clock(ceilf(float(batch["time_left"])))]
			(r["bar"] as ProgressBar).value = (1.0 - float(batch["time_left"]) / maxf(float(batch["unit_time"]), 0.001)) if i == 0 else 0.0
	for line: String in _research_rows:
		var row: Dictionary = _research_rows[line]
		var tier: int = Military.tier(t, line)
		var next: int = tier + 1
		var desc: String = "%s tier %d/3" % [Defs.research["names"][line], tier]
		if next <= int(Defs.research["max_tier"]):
			desc += "  |  next: %s, %s" % [cost_short(Military.research_cost(next)), Game.format_clock(Military.research_time(next))]
		(row["label"] as Label).text = desc
		var reason: String = Military.research_block_reason(t, line)
		(row["button"] as Button).disabled = reason != ""
		(row["button"] as Button).text = "Research" if reason == "" else reason
	if t.research_queue.is_empty():
		_research_progress.text = "Research idle"
	else:
		var r: Dictionary = t.research_queue[0]
		_research_progress.text = "Researching %s %d: %s left" % [Defs.research["names"][r["line"]], int(r["to_tier"]), Game.format_clock(ceilf(float(r["time_left"])))]


static func units_text(d: Dictionary) -> String:
	if d.is_empty():
		return "none"
	var parts: PackedStringArray = []
	for u: String in Defs.unit_order:
		if int(d.get(u, 0)) > 0:
			parts.append("%d %s" % [int(d[u]), Defs.unit(u)["name"]])
	return ", ".join(parts)


static func cost_short(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for r: String in Defs.RESOURCE_IDS:
		if float(cost.get(r, 0.0)) > 0.0:
			parts.append("%d%s" % [int(cost[r]), r.substr(0, 1).to_upper()])
	return "/".join(parts)


static func unit_tooltip(t: Town, u: String) -> String:
	var s: Dictionary = Military.combatant_stats(u, t)
	var d: Dictionary = Defs.unit(u)
	var lines: PackedStringArray = [
		d["name"],
		"HP %d  Armour %d" % [int(s["hp"]), int(s["armour"])],
		"Damage %d-%d every %.1f s" % [roundi(float(s["damage_min"])), roundi(float(s["damage_max"])), float(s["attack_interval"])],
		"Range %s  Accuracy %d%%" % ["melee" if float(s["range"]) <= 2.0 else "%d m" % int(s["range"]), roundi(float(s["accuracy"]) * 100.0)],
		"Speed %.1f m/s  Carry %d  Upkeep %d grain/min" % [float(s["speed"]), int(s["carry"]), int(s["upkeep"])],
		"Cost %s  Time %s" % [cost_short(Military.batch_cost(u, 1)), Game.format_clock(Military.unit_train_time(t, u))],
	]
	var req: String = Military.requirement_reason(t, u)
	if req != "":
		lines.append("Locked: %s" % req)
	return "\n".join(lines)

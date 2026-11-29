extends HBoxContainer
## Queue chips above the command panel (C1): every build, training batch and
## research in progress, each with a progress fill and a cancel (close icon) button.

var _timer: float = 0.0


func _ready() -> void:
	name = "QueueChips"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	refresh()


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= 0.25:
		_timer = 0.0
		refresh()


## Includes the original job dictionary so views can detect a new job in a slot.
static func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t: Town = Game.player_town()
	if t == null:
		return out
	for i: int in t.queue.size():
		var q: Dictionary = t.queue[i]
		out.append({"job": q, "icon": "upgrade", "text": "%s L%d %s" % [t.queue_label(q), int(q["to_level"]), Game.format_clock(ceilf(float(q["time_left"])))],
			"progress": 1.0 - float(q["time_left"]) / maxf(float(q["time_total"]), 0.001),
			"cancel": Game.cancel_upgrade.bind(t.id, i), "tip": "Cancel and refund the build"})
	for b: String in (Defs.mil("training_buildings") as Array):
		var q: Array = Military.queue_of(t, b)
		for i: int in q.size():
			var batch: Dictionary = q[i]
			out.append({"job": batch, "icon": "train", "text": "%d %s %s" % [int(batch["count"]), Defs.unit(batch["unit"])["name"], Game.format_clock(ceilf(float(batch["time_left"])))],
				"progress": 1.0 - float(batch["time_left"]) / maxf(float(batch["unit_time"]), 0.001),
				"cancel": Game.cancel_training.bind(t.id, b, i), "tip": "Cancel the batch (refunds what is not trained yet)"})
	for i: int in t.research_queue.size():
		var r: Dictionary = t.research_queue[i]
		out.append({"job": r, "icon": "research", "text": "%s %d %s" % [Defs.research["names"][r["line"]], int(r["to_tier"]), Game.format_clock(ceilf(float(r["time_left"])))],
			"progress": 1.0 - float(r["time_left"]) / maxf(float(r["time_total"]), 0.001),
			"cancel": Game.cancel_research.bind(t.id, i), "tip": "Cancel and refund the research"})
	return out


func refresh() -> void:
	var list: Array[Dictionary] = entries()
	while get_child_count() < list.size():
		add_child(_make_chip())
	for i: int in list.size():
		var chip: PanelContainer = get_child(i)
		var e: Dictionary = list[i]
		var changed: bool = not is_same(chip.get_meta("job", false), e["job"])
		chip.set_meta("job", e["job"])
		(chip.get_node("Row/Icon") as TextureRect).texture = UiTheme.icon(String(e.get("icon", "")))
		(chip.get_node("Row/Text") as Label).text = String(e["text"])
		UiMotion.set_progress(chip.get_node("Row/Text/Bar"), float(e["progress"]), changed)
		var x: Button = chip.get_node("Row/Cancel")
		x.disabled = false
		x.tooltip_text = String(e["tip"])
		chip.set_meta("cancel", e["cancel"])
		if changed and chip.visible and not UiMotion.is_closing(chip):
			UiMotion.fade_in(chip, 0.55)
		UiMotion.reveal(chip)
	for i: int in range(list.size(), get_child_count()):
		var chip: PanelContainer = get_child(i)
		(chip.get_node("Row/Cancel") as Button).disabled = true
		chip.remove_meta("job")
		UiMotion.dismiss(chip)


func _make_chip() -> PanelContainer:
	var chip := PanelContainer.new()
	chip.name = "Chip"
	chip.hide()
	var row := HBoxContainer.new()
	row.name = "Row"
	chip.add_child(row)
	var ic := TextureRect.new()
	ic.name = "Icon"
	ic.custom_minimum_size = Vector2(16, 16)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)
	var l := Label.new()
	l.name = "Text"
	l.add_theme_font_size_override("font_size", 12)
	row.add_child(l)
	var bar := ProgressBar.new()
	bar.name = "Bar"
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -3
	l.add_child(bar)
	var x := Button.new()
	x.name = "Cancel"
	UiTheme.set_button_icon(x, "close", 12)
	x.focus_mode = Control.FOCUS_NONE
	x.add_theme_font_size_override("font_size", 11)
	x.custom_minimum_size = Vector2(22, 22)
	x.pressed.connect(func() -> void:
		var cb: Callable = chip.get_meta("cancel")
		cb.call()
		refresh())
	row.add_child(x)
	return chip

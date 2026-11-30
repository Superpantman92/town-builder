class_name MilitaryTab
extends ScrollContainer
## Train and Research tabs of the sub-screen modal: train buttons per
## building, training queues with progress and cancel, Blacksmith research
## and the garrison. `section` picks "train", "research" or "all".

const QUEUE_ROWS := 5

var section: String = "all"
## Training building the Train screen was opened from ("military", ...). Only
## its units are shown and queued (issue #144); "" shows every building.
var building_filter: String = ""
## building id -> VBoxContainer with its heading, unit rows and queue rows.
var _sections: Dictionary = {}
var _army_label: Label
## Combat v3 (issue #161): the player's commanders.
var _commanders: CommandersList
var train_box: VBoxContainer
var research_box: VBoxContainer

## The town this tab manages: always the player's selected, owned town
## (Game.player_town_id()). Setting it selects that town if the player owns it.
var town_id: String:
	get:
		return Game.player_town_id()
	set(value):
		Game.select_player_town(value)
## unit id -> {"row": HBoxContainer, "label": Label, "button": Button, "five": Button, "max": Button}
var _unit_rows: Dictionary = {}
## building id -> Array of {"box": HBoxContainer, "label": Label, "bars": HBoxContainer, "cancel": Button}
var _queue_rows: Dictionary = {}
## research line -> {"label": Label, "button": Button}
var _research_rows: Dictionary = {}
var _research_progress: Label
var _garrison: Label
var _away: Label
var _spawn_row: HBoxContainer
var _spawn_label: Label
var _spawn_option: OptionButton
var _spawn_sig: String = ""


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
	_army_label = Label.new()
	_army_label.name = "ArmyLine"
	_army_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_army_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_army_label.add_theme_color_override("font_color", UiTheme.GOLD)
	list.add_child(_army_label)
	# Combat v2 (issue #153): the last battle reports.
	var reports := Button.new()
	reports.name = "BattleReports"
	reports.text = "Battle Reports"
	reports.theme_type_variation = "TextLink"
	reports.focus_mode = Control.FOCUS_NONE
	reports.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reports.tooltip_text = "Your last battles: units before and after, stances, the counters that decided them"
	reports.pressed.connect(func() -> void: get_tree().call_group("battle_reports", "open_list"))
	list.add_child(reports)
	_commanders = CommandersList.new()
	list.add_child(_commanders)
	_spawn_row = HBoxContainer.new()
	_spawn_row.name = "SpawnTo"
	_spawn_label = Label.new()
	_spawn_label.text = "Spawn to"
	_spawn_label.add_theme_color_override("font_color", UiTheme.GOLD)
	_spawn_label.add_theme_font_size_override("font_size", 12)
	_spawn_row.add_child(_spawn_label)
	_spawn_option = OptionButton.new()
	_spawn_option.name = "SpawnOption"
	_spawn_option.focus_mode = Control.FOCUS_NONE
	_spawn_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spawn_option.tooltip_text = "Which army finished recruits join. Garrison keeps them in town."
	_spawn_option.item_selected.connect(_on_spawn_selected)
	_spawn_row.add_child(_spawn_option)
	_spawn_row.visible = false
	list.add_child(_spawn_row)
	_garrison = Label.new()
	_garrison.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_garrison.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(_garrison)
	_away = Label.new()
	_away.add_theme_font_size_override("font_size", 12)
	list.add_child(_away)
	for b: String in (Defs.mil("training_buildings") as Array):
		list = VBoxContainer.new()
		list.name = "Section_" + b
		train_box.add_child(list)
		_sections[b] = list
		list.add_child(HSeparator.new())
		var head := Label.new()
		head.text = Defs.building(b)["name"]
		head.add_theme_font_size_override("font_size", 16)
		list.add_child(head)
		for group: Array in unit_groups(b):
			if String(group[0]) != "":
				var sub := Label.new()
				sub.name = "Group_" + String(group[0])
				sub.text = String(group[0])
				sub.add_theme_color_override("font_color", UiTheme.GOLD)
				sub.add_theme_font_size_override("font_size", 13)
				list.add_child(sub)
			for u: String in (group[1] as Array):
				list.add_child(_make_unit_row(u))
		var rows: Array = []
		for i: int in QUEUE_ROWS:
			var box := HBoxContainer.new()
			var l := Label.new()
			l.custom_minimum_size = Vector2(220, 0)
			l.add_theme_font_size_override("font_size", 12)
			box.add_child(l)
			var bars := HBoxContainer.new()
			bars.name = "Bars"
			bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bars.add_theme_constant_override("separation", 2)
			box.add_child(bars)
			var cancel := Button.new()
			cancel.text = "Cancel"
			cancel.focus_mode = Control.FOCUS_NONE
			cancel.pressed.connect(_on_cancel.bind(b, i))
			box.add_child(cancel)
			box.hide()
			list.add_child(box)
			rows.append({"box": box, "label": l, "bars": bars, "cancel": cancel})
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
		button.theme_type_variation = "GoldButton"
		button.custom_minimum_size = Vector2(130, 0)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_research.bind(line))
		row.add_child(button)
		list.add_child(row)
		_research_rows[line] = {"label": l, "button": button}
	var research_heads: Array = [["military", "Military research"], ["watchtower", "Watchtower intel"]]
	for head_def: Array in research_heads:
		var lines: Array[String] = Intel.research_at(String(head_def[0]))
		if lines.is_empty():
			continue
		var wt := Label.new()
		wt.name = "ResearchHead_" + String(head_def[0])
		wt.text = String(head_def[1])
		wt.add_theme_font_size_override("font_size", 16)
		list.add_child(wt)
		for line: String in lines:
			_add_intel_research_row(list, line)
	_research_progress = Label.new()
	_research_progress.add_theme_font_size_override("font_size", 12)
	list.add_child(_research_progress)


func _add_intel_research_row(list: VBoxContainer, line: String) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 12)
	row.add_child(l)
	var button := Button.new()
	button.theme_type_variation = "GoldButton"
	button.custom_minimum_size = Vector2(130, 0)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_on_research.bind(line))
	row.add_child(button)
	list.add_child(row)
	_research_rows[line] = {"label": l, "button": button}


## Unit rows of a training building grouped by class, in data order:
## [["Infantry", [ids]], ["Ranged", [ids]], ...]. A building with one class
## gets one group with an empty title (no sub-heading).
static func unit_groups(building_id: String) -> Array:
	var order: Array[String] = ["infantry", "ranged", "siege"]
	var by_class: Dictionary = {}
	for u: String in Military.units_for(building_id):
		var klass: String = Intel.unit_class(u)
		if not by_class.has(klass):
			by_class[klass] = []
		(by_class[klass] as Array).append(u)
	var out: Array = []
	for klass: String in order:
		if by_class.has(klass):
			out.append([klass.capitalize() if by_class.size() > 1 else "", by_class[klass]])
	return out


## One-line card text: "Footman  (3)  10W/20S/1g · 0:12 · Strong vs archers,
## slingers · weak vs spearmen" (cost, train time, Combat v2 counters).
static func unit_card_text(t: Town, u: String) -> String:
	var d: Dictionary = Defs.unit(u)
	var text: String = "%s  (%d)  %s · %s" % [d["name"], owned_count(t, u), cost_short(Military.batch_cost(u, 1)),
		Game.format_clock(Military.unit_train_time(t, u))]
	var hint: String = Combat.counter_hint(u)
	if hint != "":
		text += "\n" + hint
	return text


func _make_unit_row(u: String) -> Control:
	var row := HBoxContainer.new()
	row.name = "Unit_" + u
	row.add_child(UiTheme.icon_rect(u, 40))
	var l := Label.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 12)
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	UiTheme.illustrate_tooltip(l, u)
	row.add_child(l)
	var button := Button.new()
	button.name = "Train"
	UiTheme.illustrate_tooltip(button, u)
	button.theme_type_variation = "GoldButton"
	button.custom_minimum_size = Vector2(150, 32)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void:
		var n: int = batch_size(Input.is_key_pressed(KEY_SHIFT), Input.is_key_pressed(KEY_CTRL), max_affordable(u))
		train(u, n, button))
	row.add_child(button)
	var five := Button.new()
	five.name = "Train5"
	five.text = "+5"
	five.tooltip_text = "Train 5 (Shift-click Train)"
	five.custom_minimum_size = Vector2(44, 32)
	five.focus_mode = Control.FOCUS_NONE
	five.pressed.connect(func() -> void: train(u, 5, five))
	row.add_child(five)
	var most := Button.new()
	most.name = "TrainMax"
	most.text = "Max"
	most.custom_minimum_size = Vector2(56, 32)
	most.focus_mode = Control.FOCUS_NONE
	most.pressed.connect(func() -> void: train(u, max_affordable(u), most))
	row.add_child(most)
	_unit_rows[u] = {"row": row, "label": l, "button": button, "five": five, "max": most}
	return row


func animate_units() -> void:
	var index: int = 0
	for entry: Dictionary in _unit_rows.values():
		UiMotion.fade_in_item(entry["row"], index)
		index += 1


## Train card batch: click = 1, Shift = 5, Ctrl = as many as you can afford.
static func batch_size(shift: bool, ctrl: bool, max_n: int) -> int:
	if ctrl:
		return maxi(max_n, 1)
	return 5 if shift else 1


## Units of type `u` the town owns: garrison plus those out with its armies.
static func owned_count(t: Town, u: String) -> int:
	return int(t.units.get(u, 0)) + int(t.away.get(u, 0))


## Largest batch the town can queue right now (0 when even 1 is blocked).
func max_affordable(u: String) -> int:
	var t: Town = Game.town(town_id)
	if t == null:
		return 0
	var lo: int = 0
	var hi: int = int(Defs.mil("max_batch_size"))
	while lo < hi:
		var mid: int = (lo + hi + 1) / 2
		if Military.train_block_reason(t, u, mid) == "":
			lo = mid
		else:
			hi = mid - 1
	return lo


func train(u: String, n: int, source: Button = null) -> bool:
	if source == null:
		source = _unit_rows.get(u, {}).get("button")
	var ok: bool = Game.request_training(town_id, u, n, spawn_choice(), building_filter)
	if ok:
		Sfx.confirm()
		if source != null:
			PurchaseFeedback.play(self, PurchaseFeedback.center(source))
	else:
		Sfx.error()
	refresh()
	return ok


## Selected "Spawn to" army id / "garrison"; auto when the selector is hidden.
func spawn_choice() -> String:
	if _spawn_sig != "" and _spawn_option.selected >= 0:
		return String(_spawn_option.get_item_metadata(_spawn_option.selected))
	return Game.default_spawn_to(town_id)


func _on_spawn_selected(index: int) -> void:
	var t: Town = Game.town(town_id)
	if t != null and _spawn_option != null and index >= 0:
		t.train_spawn_to = String(_spawn_option.get_item_metadata(index))
		UiMotion.select_button(_spawn_option)


## Shows the army picker only after Military Intelligence, once the town has
## split into 2+ formed armies. Early game every recruit joins the one army.
func _refresh_spawn(t: Town) -> void:
	var formed: Array[Army] = Game.armies_of_town(town_id)
	_spawn_option.disabled = formed.size() < 2 or not Game.multi_army_unlocked(town_id)
	if _spawn_option.disabled:
		_spawn_sig = ""
		UiMotion.dismiss(_spawn_row)
		return
	UiMotion.reveal(_spawn_row)
	var sig: String = ""
	for a: Army in formed:
		sig += "%d:%s|" % [a.id, a.name]
	if sig != _spawn_sig:
		_spawn_sig = sig
		_spawn_option.clear()
		_spawn_option.add_item("Garrison")
		_spawn_option.set_item_metadata(0, "garrison")
		for a: Army in formed:
			_spawn_option.add_item(a.name)
			_spawn_option.set_item_metadata(_spawn_option.item_count - 1, str(a.id))
	var want: String = t.train_spawn_to
	if want == "":
		want = str(formed[0].id)
	var idx: int = -1
	for i: int in _spawn_option.item_count:
		if String(_spawn_option.get_item_metadata(i)) == want:
			idx = i
			break
	if idx < 0:
		idx = 1
	_spawn_option.select(idx)


func _on_cancel(b: String, index: int) -> void:
	if not Game.cancel_training(town_id, b, index):
		Sfx.error()
	refresh()


func _on_research(line: String) -> void:
	if Game.request_research(town_id, line):
		Sfx.confirm()
		var source: Control = _research_rows[line]["button"]
		PurchaseFeedback.play(self, PurchaseFeedback.center(source))
	else:
		Sfx.error()
	refresh()


func refresh() -> void:
	var t: Town = Game.town(town_id)
	if t == null:
		return
	_garrison.text = "Garrison: %s" % units_text(t.units)
	_away.text = "Out marching: %s" % units_text(t.away)
	_army_label.text = army_line(town_id)
	_commanders.refresh()
	for b: String in _sections:
		(_sections[b] as Control).visible = building_filter == "" or b == building_filter
	_refresh_spawn(t)
	for u: String in _unit_rows:
		var row: Dictionary = _unit_rows[u]
		var req: String = Military.requirement_reason(t, u)
		var most: int = max_affordable(u)
		# Issue #150: recruits join the army, so show every one this town owns
		# (garrison + out with its armies), not just the garrison (always 0).
		(row["label"] as Label).text = unit_card_text(t, u)
		(row["label"] as Label).tooltip_text = unit_tooltip(t, u)
		(row["label"] as Label).modulate = Color(1, 1, 1, 0.5) if req != "" else Color.WHITE
		var reason: String = Military.train_block_reason(t, u, 1)
		var b: Button = row["button"]
		b.disabled = reason != ""
		b.text = "Train"
		b.tooltip_text = UiTheme.action_tooltip(reason, "Click: train 1 · Shift: 5 · Ctrl: max (%d)\n%s" % [most, unit_tooltip(t, u)])
		var five: Button = row["five"]
		var five_reason: String = Military.train_block_reason(t, u, 5)
		five.disabled = five_reason != ""
		five.tooltip_text = UiTheme.action_tooltip(five_reason, "Train 5 (Shift-click Train)")
		var max_button: Button = row["max"]
		max_button.disabled = most <= 0
		max_button.tooltip_text = UiTheme.action_tooltip(reason if most <= 0 else "", "Train up to %d (Ctrl-click Train)" % most)
	for b: String in _queue_rows:
		var q: Array = Military.queue_of(t, b)
		var rows: Array = _queue_rows[b]
		for i: int in rows.size():
			var r: Dictionary = rows[i]
			var box: Control = r["box"]
			var cancel: Button = r["cancel"]
			cancel.disabled = i >= q.size()
			if i >= q.size():
				r.erase("batch")
				UiMotion.dismiss(box)
				continue
			var batch: Dictionary = q[i]
			var changed: bool = not is_same(r.get("batch"), batch)
			r["batch"] = batch
			if changed and box.visible and not UiMotion.is_closing(box):
				UiMotion.fade_in(box, 0.55)
			UiMotion.reveal(box)
			var timers: Array = batch.get("timers", [])
			var active: int = 0
			var waiting: int = 0
			for timer: float in timers:
				if float(timer) > 0.0:
					active += 1
				else:
					waiting += 1
			var left_text: String = "next %s" % Game.format_clock(ceilf(float(batch["time_left"])))
			if active == 0:
				left_text = "waiting for a slot"
			var parts: PackedStringArray = ["%d/%d %s" % [int(batch["count"]), int(batch["total"]), Defs.unit(batch["unit"])["name"]], "%d training" % active]
			if waiting > 0:
				parts.append("%d waiting" % waiting)
			parts.append(left_text)
			(r["label"] as Label).text = " · ".join(parts)
			_refresh_training_bars(r["bars"], batch, changed)
	for line: String in _research_rows:
		var row: Dictionary = _research_rows[line]
		if Intel.is_research(line):
			var d: Dictionary = Intel.research_def(line)
			var at_name: String = String(Defs.building(Intel.research_building(line)).get("name", ""))
			var tag: String = "intel L%d" % int(d["level"]) if int(d["level"]) > 0 else "%s %d" % [at_name, Intel.research_needs_level(line)]
			(row["label"] as Label).text = "%s (%s)%s  |  %s, %s" % [d["name"], tag,
				" · done" if Intel.has_research(t, line) else "", cost_short(Intel.research_cost(line)),
				Game.format_clock(Intel.research_time(line))]
			var why: String = Intel.research_block_reason(t, line)
			(row["button"] as Button).disabled = why != ""
			(row["button"] as Button).text = "Research"
			(row["button"] as Button).tooltip_text = why
			continue
		var tier: int = Military.tier(t, line)
		var next: int = tier + 1
		var desc: String = "%s tier %d/3" % [Defs.research["names"][line], tier]
		if next <= int(Defs.research["max_tier"]):
			desc += "  |  next: %s, %s" % [cost_short(Military.research_cost(next)), Game.format_clock(Military.research_time(next))]
		(row["label"] as Label).text = desc
		var reason: String = Military.research_block_reason(t, line)
		(row["button"] as Button).disabled = reason != ""
		(row["button"] as Button).text = "Research"
		(row["button"] as Button).tooltip_text = reason
	if t.research_queue.is_empty():
		_research_progress.text = "Research idle"
	else:
		var r: Dictionary = t.research_queue[0]
		_research_progress.text = "Researching %s %d: %s left" % [Military.research_name(r["line"]), int(r["to_tier"]), Game.format_clock(ceilf(float(r["time_left"])))]


func _refresh_training_bars(bars: HBoxContainer, batch: Dictionary, batch_changed: bool) -> void:
	var unit_name: String = Defs.unit(batch["unit"])["name"]
	var unit_time: float = maxf(float(batch["unit_time"]), 0.001)
	var index: int = 0
	for timer: float in batch.get("timers", []):
		if timer <= 0.0:
			continue
		if index == bars.get_child_count():
			var slot := Control.new()
			slot.custom_minimum_size = Vector2(18, 10)
			slot.hide()
			bars.add_child(slot)
			var progress := ProgressBar.new()
			progress.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			progress.max_value = 1.0
			progress.show_percentage = false
			slot.add_child(progress)
		var slot: Control = bars.get_child(index)
		var bar: ProgressBar = slot.get_child(0)
		var progress: float = 1.0 - timer / unit_time
		UiMotion.set_progress(bar, progress, batch_changed)
		bar.tooltip_text = "%s: %s left" % [unit_name, Game.format_clock(ceilf(timer))]
		UiMotion.reveal(slot)
		index += 1
	for i: int in range(index, bars.get_child_count()):
		UiMotion.dismiss(bars.get_child(i))


## "Your army: 1st Army · 12 units · Raiding" (recruits walk to it), or how
## the first army forms.
static func army_line(p_town_id: String) -> String:
	var formed: Array[Army] = Game.armies_of_town(p_town_id)
	if formed.is_empty():
		return "No army yet: your first recruits form it."
	var parts: PackedStringArray = []
	for a: Army in formed:
		parts.append("%s · %d units · %s · %s%s" % [a.name, a.size(), Army.STATE_NAMES[a.state], Combat.stance_name(a.stance), army_v3_tail(a)])
	var tail: String = " New recruits join it wherever it is." if formed.size() == 1 else ""
	return "Your army: " + "; ".join(parts) + "." + tail


## Combat v3: " · Sir Aldric · Seasoned ^" (commander and veterancy).
static func army_v3_tail(a: Army) -> String:
	var tail: String = ""
	if a.commander != null:
		tail += " · " + a.commander.name + (" (wounded)" if not a.commander.is_ready() else "")
	tail += " · %s %s" % [a.veterancy_name(), Commander.chevrons(a.veterancy)]
	return tail.strip_edges()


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
	for r: String in ["wood", "stone", "iron", "grain"]:
		if float(cost.get(r, 0.0)) > 0.0:
			parts.append("%d%s" % [int(cost[r]), r.substr(0, 1).to_upper()])
	var coin: String = Treasury.format_cost(cost)
	if coin != "free":
		parts.append(coin)
	return "/".join(parts)


static func unit_tooltip(t: Town, u: String) -> String:
	var s: Dictionary = Military.combatant_stats(u, t)
	var d: Dictionary = Defs.unit(u)
	var lines: PackedStringArray = [
		d["name"],
		"HP %d  Armour %d" % [int(s["hp"]), int(s["armour"])],
		"Damage %d-%d every %.1f s" % [roundi(float(s["damage_min"])), roundi(float(s["damage_max"])), float(s["attack_interval"])],
		"Range %s  Accuracy %d%%" % ["melee" if float(s["range"]) <= 2.0 else "%d m" % int(s["range"]), roundi(float(s["accuracy"]) * 100.0)],
		"Speed %.1f m/s  Carry %d  Upkeep %.1f grain/min%s" % [float(s["speed"]), int(s["carry"]), float(s["upkeep"]),
			(" + %s/min" % Currency.format_amount(float(s["gold_upkeep"]))) if float(s["gold_upkeep"]) > 0.0 else ""],
		"Cost %s  Time %s" % [cost_short(Military.batch_cost(u, 1)), Game.format_clock(Military.unit_train_time(t, u))],
	]
	var hint: String = Combat.counter_hint(u, 3)
	lines.append("Role: %s%s" % [Combat.role_name(Combat.role_of(u)), (" · " + hint) if hint != "" else ""])
	var req: String = Military.requirement_reason(t, u)
	if req != "":
		lines.append("Locked: %s" % req)
	return "\n".join(lines)

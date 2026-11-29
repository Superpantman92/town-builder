extends PanelContainer
## Town panel for the player's town: "Inside the walls" building slots,
## "Outskirts" field plots (with repair for burned ones), the "Military" tab,
## and the build queue with progress bars.

signal send_army_requested

const MilitaryTabScript: GDScript = preload("res://scripts/ui/military_tab.gd")

var town_id: String = Game.PLAYER_TOWN
## target -> {"title": Label, "info": Label, "cost": Label, "button": Button}
var _rows: Dictionary = {}
var _queue_box: VBoxContainer
var _title: Label
var _tabs: TabContainer
var military: MilitaryTab


func _ready() -> void:
	custom_minimum_size = Vector2(460, 0)
	var root := VBoxContainer.new()
	add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 20)
	header.add_child(_title)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	header.add_child(close)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs)
	var inner_targets: Array[String] = Defs.inner_building_ids()
	_tabs.add_child(_make_tab("Inside the walls", inner_targets))
	var outer_targets: Array[String] = []
	for i: int in Game.town(town_id).fields.size():
		outer_targets.append(Town.field_target(i))
	_tabs.add_child(_make_tab("Outskirts", outer_targets))
	military = MilitaryTabScript.new()
	military.name = "Military"
	military.send_army_requested.connect(func() -> void: send_army_requested.emit())
	_tabs.add_child(military)
	var qtitle := Label.new()
	qtitle.text = "Build queue"
	root.add_child(qtitle)
	_queue_box = VBoxContainer.new()
	root.add_child(_queue_box)
	Game.resources_changed.connect(_on_changed)
	refresh()


func _make_tab(tab_name: String, targets: Array[String]) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = tab_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for target: String in targets:
		var row := HBoxContainer.new()
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var title := Label.new()
		title.add_theme_font_size_override("font_size", 16)
		var info := Label.new()
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_font_size_override("font_size", 12)
		var cost := Label.new()
		cost.add_theme_font_size_override("font_size", 12)
		cost.modulate = Color(0.9, 0.85, 0.7)
		text.add_child(title)
		text.add_child(info)
		text.add_child(cost)
		var button := Button.new()
		button.custom_minimum_size = Vector2(130, 0)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_upgrade.bind(target))
		row.add_child(button)
		list.add_child(row)
		list.add_child(HSeparator.new())
		_rows[target] = {"title": title, "info": info, "cost": cost, "button": button}
	return scroll


func _on_upgrade(target: String) -> void:
	var t: Town = Game.town(town_id)
	if Town.is_field_target(target) and bool(t.fields[Town.field_index(target)]["burned"]):
		Game.request_repair(town_id, Town.field_index(target))
	else:
		Game.request_upgrade(town_id, target)
	refresh()


func _on_changed(id: String) -> void:
	if id == town_id and visible:
		refresh()


func refresh() -> void:
	var t: Town = Game.town(town_id)
	if t == null:
		return
	_title.text = "%s — your town" % t.display_name
	for target: String in _rows:
		var row: Dictionary = _rows[target]
		var d: Dictionary = t.def_of(target)
		var lv: int = t.target_level(target)
		(row["title"] as Label).text = "%s  L%d/%d" % [d["name"], lv, int(d["max_level"])]
		(row["info"] as Label).text = effect_text(t, target)
		var reason: String = t.upgrade_block_reason(target)
		var maxed: bool = reason == "Max level"
		(row["cost"] as Label).text = "" if maxed else "Next: %s  |  %s" % [cost_text(t.upgrade_cost(target)), Game.format_clock(t.upgrade_time(target))]
		var b: Button = row["button"]
		b.disabled = reason != ""
		b.text = "Upgrade" if reason == "" else reason
		b.tooltip_text = reason
		if reason == "Burned":
			var repair: Dictionary = t.repair_cost(Town.field_index(target))
			b.disabled = not t.can_afford(repair)
			b.text = "Repair"
			b.tooltip_text = "Repair: %s" % cost_text(repair)
			(row["cost"] as Label).text = "Repair: %s" % cost_text(repair)
	if military.visible:
		military.refresh()
	_refresh_queue(t)


func _refresh_queue(t: Town) -> void:
	for c: Node in _queue_box.get_children():
		c.queue_free()
	if t.queue.is_empty():
		var idle := Label.new()
		idle.text = "Idle (%d slot%s)" % [t.queue_slots(), "" if t.queue_slots() == 1 else "s"]
		_queue_box.add_child(idle)
		return
	for entry: Dictionary in t.queue:
		var line := HBoxContainer.new()
		var l := Label.new()
		l.text = "%s → L%d  %s" % [t.def_of(entry["target"])["name"], int(entry["to_level"]), Game.format_clock(ceilf(float(entry["time_left"])))]
		l.custom_minimum_size = Vector2(220, 0)
		line.add_child(l)
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.max_value = 1.0
		bar.show_percentage = false
		bar.value = 1.0 - float(entry["time_left"]) / maxf(float(entry["time_total"]), 0.001)
		line.add_child(bar)
		_queue_box.add_child(line)


static func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for r: String in Defs.RESOURCE_IDS:
		if cost.has(r):
			parts.append("%d %s" % [int(cost[r]), r])
	return ", ".join(parts)


static func effect_text(t: Town, target: String) -> String:
	var d: Dictionary = t.def_of(target)
	var lv: int = t.target_level(target)
	match d["kind"]:
		"field":
			var plot: Dictionary = t.fields[Town.field_index(target)]
			var rate: float = Economy.field_rate(lv, bool(plot["burned"])) * Economy.tool_multiplier(t, d["resource"])
			return "%s+%.1f %s/min" % ["BURNED  " if plot["burned"] else "", rate, d["resource"]]
		"workshop":
			var rate: float = Economy.workshop_rate(lv, Economy.field_rates_for(t, d["resource"])) * Economy.tool_multiplier(t, d["resource"])
			return "+%.1f %s/min. %s" % [rate, d["resource"], d["description"]]
	match target:
		"houses":
			return "Pop cap %d. %s" % [Economy.pop_cap(t), d["description"]]
		"warehouse", "granary":
			return "Cap %d. %s" % [int(Economy.storage_cap(lv)), d["description"]]
		"wall":
			return "HP %d. %s" % [int(d["effects"]["hp"][lv]), d["description"]]
	return d["description"]

class_name BuildTab
extends ScrollContainer
## Build tab of the sub-screen modal (the build grid): every inner building
## slot and outer field plot as a card with level, effect, next cost and an
## Upgrade / Build / Repair button that shows its block reason.

var town_id: String = Game.PLAYER_TOWN
## target -> {"title": Label, "info": Label, "cost": Label, "button": Button}
var _rows: Dictionary = {}
var _grid: GridContainer


func _ready() -> void:
	name = "Build"
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	add_child(_grid)
	var targets: Array[String] = Defs.inner_building_ids()
	for i: int in Game.town(town_id).fields.size():
		targets.append(Town.field_target(i))
	for target: String in targets:
		_grid.add_child(_make_card(target))
	Game.resources_changed.connect(_on_changed)
	refresh()


func _make_card(target: String) -> Control:
	# Mockup card: "Name  Lx/y", short effect, muted "Next: cost | time" and a
	# gold Upgrade / Build button, or a greyed requirement ("Needs Warehouse 3").
	var card := PanelContainer.new()
	card.name = target.replace(":", "_")
	card.theme_type_variation = "Card"
	card.custom_minimum_size = Vector2(212, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 4)
	card.add_child(text)
	var title := Label.new()
	title.name = "Title"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", UiTheme.TEXT)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var info := Label.new()
	info.name = "Info"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 11)
	info.custom_minimum_size = Vector2(180, 30)
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var cost := Label.new()
	cost.name = "Cost"
	cost.add_theme_font_size_override("font_size", 11)
	cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cost.add_theme_color_override("font_color", Color("#D9B97A"))
	text.add_child(title)
	text.add_child(info)
	text.add_child(cost)
	var button := Button.new()
	button.name = "Action"
	button.theme_type_variation = "GoldButton"
	button.custom_minimum_size = Vector2(0, 32)
	button.focus_mode = Control.FOCUS_NONE
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(_on_upgrade.bind(target))
	text.add_child(button)
	_rows[target] = {"title": title, "info": info, "cost": cost, "button": button}
	return card


func _on_upgrade(target: String) -> void:
	var t: Town = Game.town(town_id)
	if Town.is_field_target(target) and bool(t.fields[Town.field_index(target)]["burned"]):
		Game.request_repair(town_id, Town.field_index(target))
	else:
		Game.request_upgrade(town_id, target)
	refresh()


func _on_changed(id: String) -> void:
	if id == town_id and is_visible_in_tree():
		refresh()


func refresh() -> void:
	var t: Town = Game.town(town_id)
	if t == null:
		return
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
		var sel: Dictionary = ActionCatalog.sel_building(town_id, target)
		if sel["kind"] == "own_town":
			sel = {"kind": "building", "site": town_id, "target": target, "army": -1}
		var shown: String = ActionCatalog.disabled_reason(sel, "upgrade")
		b.text = ("Build" if lv == 0 else "Upgrade") if reason == "" else shown
		b.tooltip_text = ActionCatalog.tooltip_text(sel, "upgrade")
		if reason == "Burned":
			var repair: Dictionary = t.repair_cost(Town.field_index(target))
			b.disabled = not t.can_afford(repair)
			b.text = "Repair"
			b.tooltip_text = "Repair: %s" % cost_text(repair)
			(row["cost"] as Label).text = "Repair: %s" % cost_text(repair)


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

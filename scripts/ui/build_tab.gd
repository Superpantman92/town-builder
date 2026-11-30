class_name BuildTab
extends ScrollContainer
## Build tab of the sub-screen modal. Two views (docs/REDESIGN_ECONOMY_SLOTS.md):
## - Plot build grid (`plot_index` >= 0 on an empty plot): one card per
##   building allowed on that plot's side (raw production outside, economic
##   and civic inside the walls; Town.zone_allows), with output, L1 cost and
##   time and a Build button with any block reason in its tooltip. Build mode on the map (MatchUI) opens this view.
## - Town overview (otherwise): Town Hall, Wall and every plot with level,
##   effect, next cost and Upgrade / Repair, or "Build here" on empty plots.

## A building was queued on `index` from the grid (MatchUI closes the modal
## and stays in build mode).
signal placed(index: int, building_id: String)

## The town this tab manages: always the player's selected, owned town
## (Game.player_town_id()). Setting it selects that town if the player owns it.
var town_id: String:
	get:
		return Game.player_town_id()
	set(value):
		Game.select_player_town(value)
## Plot the build grid is for, or -1 for the town overview.
var plot_index: int = -1
## key -> {"card": PanelContainer, "title": Label, "info": Label, "cost": Label, "button": Button}.
## Keys: "town_hall" / "wall" / "plot:N" in the overview, building ids in the grid.
var _rows: Dictionary = {}
var _grid: GridContainer
var _header: Label
var _zone_note: Label
var _mode: String = ""


func _ready() -> void:
	name = "Build"
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	_header = Label.new()
	_header.name = "Header"
	_header.add_theme_font_size_override("font_size", 13)
	_header.add_theme_color_override("font_color", Color("#D9B97A"))
	box.add_child(_header)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	box.add_child(_grid)
	_zone_note = Label.new()
	_zone_note.name = "ZoneNote"
	_zone_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_zone_note.add_theme_font_size_override("font_size", 11)
	_zone_note.add_theme_color_override("font_color", UiTheme.MUTED)
	box.add_child(_zone_note)
	Game.resources_changed.connect(_on_changed)
	Game.build_started.connect(_on_build_changed)
	Game.build_finished.connect(func(id: String, target: String, _level: int) -> void:
		_on_build_changed(id, target))
	refresh()


## Shows the build grid for empty plot `index`, or the overview for -1.
func show_plot(index: int) -> void:
	plot_index = index
	refresh()


## Picks the view from a selection (an empty plot opens its build grid).
func set_selection(sel: Dictionary) -> void:
	var target: String = String(sel.get("target", ""))
	var t: Town = Game.town(town_id)
	if t != null and sel.get("kind", "") == "plot" and Town.is_plot_target(target):
		show_plot(Town.plot_index(target))
	else:
		show_plot(-1)


func _grid_mode() -> bool:
	var t: Town = Game.town(town_id)
	return t != null and plot_index >= 0 and plot_index < t.plots.size() and t.plots[plot_index]["building"] == ""


func _rebuild(mode: String) -> void:
	_mode = mode
	for c: Node in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_rows.clear()
	var t: Town = Game.town(town_id)
	if t == null:
		return
	var keys: Array[String] = []
	if mode != "overview":
		keys = zone_building_ids(bool(t.plots[plot_index]["inside"])).filter(
			func(id: String) -> bool: return Game.campaign_build_allowed(t, id))
	else:
		keys = ["town_hall", "wall"]
		for i: int in t.plots.size():
			keys.append(Town.plot_target(i))
	for k: String in keys:
		_grid.add_child(_make_card(k))
	if is_visible_in_tree():
		animate_cards()


func animate_cards() -> void:
	for i: int in _grid.get_child_count():
		UiMotion.fade_in_item(_grid.get_child(i), i)


func _make_card(key: String) -> Control:
	# Mockup card: "Name  Lx/y", short effect, muted "Next: cost | time" and a
	# gold Upgrade / Build button, or a greyed requirement ("Needs Town Hall 2").
	var card := PanelContainer.new()
	card.name = key.replace(":", "_")
	card.theme_type_variation = "Card"
	card.custom_minimum_size = Vector2(212, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 4)
	card.add_child(text)
	var head := HBoxContainer.new()
	var picture: TextureRect = UiTheme.icon_rect(key, 32)
	head.add_child(picture)
	var title := Label.new()
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	var info := Label.new()
	info.name = "Info"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", UiTheme.CAPTION_TEXT)
	info.custom_minimum_size = Vector2(180, 30)
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var cost := Label.new()
	cost.name = "Cost"
	cost.add_theme_font_size_override("font_size", 11)
	cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cost.add_theme_color_override("font_color", Color("#D9B97A"))
	head.add_child(title)
	text.add_child(head)
	text.add_child(info)
	text.add_child(cost)
	var progress: ProgressBar = null
	if key == "wall":
		# The town-centre wall row shows its build progress in place.
		progress = ProgressBar.new()
		progress.name = "Progress"
		progress.min_value = 0.0
		progress.max_value = 1.0
		progress.show_percentage = false
		progress.custom_minimum_size = Vector2(0, 5)
		progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
		progress.visible = false
		text.add_child(progress)
	var button := Button.new()
	button.name = "Action"
	UiTheme.illustrate_tooltip(button, key)
	button.theme_type_variation = "GoldButton"
	button.custom_minimum_size = Vector2(0, 32)
	button.focus_mode = Control.FOCUS_NONE
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(_on_pressed.bind(key))
	text.add_child(button)
	_rows[key] = {"card": card, "picture": picture, "title": title, "info": info, "cost": cost, "button": button,
		"progress": progress, "bar": progress}
	return card


func _on_pressed(key: String) -> void:
	var t: Town = Game.town(town_id)
	if t == null:
		Sfx.error()
		return
	var source: Control = _rows.get(key, {}).get("button", self)
	var origin: Vector2 = PurchaseFeedback.center(source)
	if _mode != "overview":
		var at: int = plot_index
		if Game.request_build(town_id, at, key):
			PurchaseFeedback.play(self, origin)
			show_plot(-1)
			placed.emit(at, key)
		else:
			Sfx.error()
		return
	if Town.is_plot_target(key) and t.building_of(key) == "":
		show_plot(Town.plot_index(key))
		return
	var ok: bool
	if key == "wall":
		# Exactly the same action as selecting the Wall and pressing Upgrade.
		var sel: Dictionary = {"kind": "building", "site": town_id, "target": "wall", "army": -1}
		ok = ActionCatalog.run(sel, "upgrade") == ""
	else:
		ok = Game.request_repair(town_id, Town.plot_index(key)) if t.is_burned(key) else Game.request_upgrade(town_id, key)
	if ok:
		PurchaseFeedback.play(self, origin)
	else:
		Sfx.error()
	refresh()


func _on_changed(id: String) -> void:
	if id == town_id and is_visible_in_tree():
		refresh()


func _on_build_changed(id: String, target: String) -> void:
	if id == town_id and is_visible_in_tree() and _mode == "overview" and _rows.has(target):
		UiMotion.fade_in(_rows[target]["card"], 0.60)


func refresh() -> void:
	var t: Town = Game.town(town_id)
	if t == null or _grid == null:
		return
	# The grid is per zone: switching between an inside and an outside plot
	# rebuilds it with that side's buildings.
	var mode: String = "overview"
	if _grid_mode():
		mode = "grid_in" if bool(t.plots[plot_index]["inside"]) else "grid_out"
	if mode != _mode:
		_rebuild(mode)
	if mode != "overview":
		var inside: bool = bool(t.plots[plot_index]["inside"])
		_header.text = "%s  ·  Plot %d  ·  Plots %d/%d" % [
			"Inside the walls (safe until captured)" if inside else "Outside the walls (+25% output, raidable)",
			plot_index + 1, t.plots_used(), t.plot_cap()]
		_header.add_theme_color_override("font_color", UiTheme.ZONE_INSIDE if inside else UiTheme.ZONE_OUTSIDE)
		_zone_note.text = zone_note(inside)
		_zone_note.show()
		_refresh_grid(t)
	else:
		_header.add_theme_color_override("font_color", Color("#D9B97A"))
		_zone_note.hide()
		_header.text = "Town Hall L%d  ·  Plots %d/%d  ·  Storage %d" % [t.level("town_hall"), t.plots_used(), t.plot_cap(), int(Economy.storage_cap(t))]
		_refresh_overview(t)


func _refresh_grid(t: Town) -> void:
	for b: String in _rows:
		var row: Dictionary = _rows[b]
		var d: Dictionary = Defs.building(b)
		var title: Label = row["title"]
		title.text = "%s (max L%d)" % [d["name"], int(d["max_level"])]
		UiAccessibility.set_tip(title, title.text)
		(row["info"] as Label).text = output_text(b, 1, not bool(t.plots[plot_index]["inside"])) + String(d["description"])
		(row["cost"] as Label).text = "Cost: %s  |  %s" % [cost_text(Town.level_cost(b, 1)), Game.format_clock(Town.level_time(b, 1))]
		var reason: String = t.build_block_reason(plot_index, b)
		var btn: Button = row["button"]
		btn.disabled = reason != ""
		btn.text = "Build"
		if reason == "Not enough resources":
			reason = ActionCatalog.short_text(t, Town.level_cost(b, 1))
		btn.tooltip_text = UiTheme.action_tooltip(reason, title.text + "\n" + String(d["description"]))


func _refresh_overview(t: Town) -> void:
	for key: String in _rows:
		var row: Dictionary = _rows[key]
		var btn: Button = row["button"]
		var id: String = t.building_of(key)
		var picture: TextureRect = row["picture"]
		picture.texture = UiTheme.icon(id)
		picture.visible = picture.texture != null
		btn.set("icon_id", id)
		if Town.is_plot_target(key) and t.building_of(key) == "":
			var i: int = Town.plot_index(key)
			(row["title"] as Label).text = "Empty plot %d" % (i + 1)
			(row["info"] as Label).text = "Inside the walls: safe until a capture." if bool(t.plots[i]["inside"]) else "Outside: +25% output, can be raided and burned."
			(row["cost"] as Label).text = ""
			var full: bool = t.plots_used() >= t.plot_cap()
			btn.disabled = full
			btn.text = "Build here"
			btn.tooltip_text = UiTheme.action_tooltip("Plots %d/%d" % [t.plots_used(), t.plot_cap()] if full else "",
				"Open the build grid for this plot")
			continue
		var d: Dictionary = t.def_of(key)
		var lv: int = t.target_level(key)
		(row["title"] as Label).text = "%s  L%d/%d" % [d["name"], lv, int(d["max_level"])]
		(row["info"] as Label).text = effect_text(t, key)
		var reason: String = t.upgrade_block_reason(key)
		var maxed: bool = reason == "Max level"
		(row["cost"] as Label).text = "" if maxed else "Next: %s  |  %s" % [cost_text(t.upgrade_cost(key)), Game.format_clock(t.upgrade_time(key))]
		btn.disabled = reason != ""
		var sel: Dictionary = {"kind": "building", "site": town_id, "target": key, "army": -1}
		if key == "town_hall":
			sel = {"kind": "own_town", "site": town_id, "target": "", "army": -1}
		# Short action label; the block reason lives in the tooltip (#148).
		if key == "wall":
			btn.text = "Upgrade Wall"
		else:
			btn.text = "Build" if lv == 0 else "Upgrade"
		btn.tooltip_text = ActionCatalog.tooltip_text(sel, "upgrade")
		if key == "wall":
			var bar: ProgressBar = row.get("progress") as ProgressBar
			var queued: bool = is_queued(t, key)
			if bar != null:
				bar.visible = queued
				bar.value = queue_progress(t, key)
				bar.tooltip_text = "Wall upgrading" if queued else ""
		if reason == "Burned":
			var i: int = Town.plot_index(key)
			var repair: Dictionary = t.repair_cost(i)
			var r: String = t.repair_block_reason(i)
			btn.disabled = r != ""
			btn.text = "Repair"
			var detail: String = "Repair: %s  |  %s" % [cost_text(repair), Game.format_clock(t.repair_time(i))]
			btn.tooltip_text = UiTheme.action_tooltip(r, detail)
			(row["cost"] as Label).text = detail


## True while a build or upgrade for `target` is in the queue.
static func is_queued(t: Town, target: String) -> bool:
	for entry: Dictionary in t.queue:
		if String(entry.get("target", "")) == target and not bool(entry.get("repair", false)):
			return true
	return false


## 0..1 progress of a queued upgrade on `target`, or 0 when not queued.
static func queue_progress(t: Town, target: String) -> float:
	for entry: Dictionary in t.queue:
		if String(entry.get("target", "")) != target or bool(entry.get("repair", false)):
			continue
		return clampf(1.0 - float(entry.get("time_left", 0.0)) / maxf(float(entry.get("time_total", 1.0)), 0.001), 0.0, 1.0)
	return 0.0


## Plot buildings allowed on a plot on that side, in data order.
static func zone_building_ids(inside: bool) -> Array[String]:
	var out: Array[String] = []
	for b: String in Defs.plot_building_ids():
		if Town.zone_allows(b, inside):
			out.append(b)
	return out


## One line naming what goes on the other side.
static func zone_note(inside: bool) -> String:
	var names: PackedStringArray = []
	for b: String in zone_building_ids(not inside):
		names.append(String(Defs.building(b)["name"]))
	return ("Outside only: %s." if inside else "Inside the walls only: %s.") % ", ".join(names)


static func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for r: String in ["wood", "stone", "iron", "grain"]:
		if float(cost.get(r, 0.0)) > 0.0:
			parts.append("%d %s" % [int(cost[r]), r])
	var coin: String = Treasury.format_cost(cost)
	if coin != "free":
		parts.append(coin)
	return ", ".join(parts) if not parts.is_empty() else "free"


## "+7.5 wood/min. " for a producer at `lv` (outside bonus when `outside`), else "".
static func output_text(building_id: String, lv: int, outside: bool) -> String:
	var o: Dictionary = Economy.base_output(building_id, lv)
	if o.is_empty():
		return ""
	var mult: float = 1.0 + (float(Defs.econ("outside_bonus")) if outside else 0.0)
	var parts: PackedStringArray = []
	for r: String in o:
		if r == "gold":
			parts.append("+%s/min" % Currency.format(Currency.round_half_up(float(o[r]) * mult)))
		else:
			parts.append("+%s %s" % [String.num(float(o[r]) * mult, 1), r])
	return "%s/min. " % ", ".join(parts)


static func effect_text(t: Town, target: String) -> String:
	var d: Dictionary = t.def_of(target)
	if d.is_empty():
		return "Empty plot"
	var lv: int = t.target_level(target)
	var b: String = t.building_of(target)
	if Town.is_plot_target(target):
		var i: int = Town.plot_index(target)
		var burned: String = "BURNED: produces nothing until repaired. " if t.is_burned(target) else ""
		if lv <= 0:
			return "Under construction. " + String(d["description"])
		if Economy.is_producer(b):
			var o: Dictionary = Economy.plot_output(t, i)
			var parts: PackedStringArray = []
			for r: String in o:
				var rate: float = float(o[r]) * Economy.tool_multiplier(t, r)
				if r == "gold":
					parts.append("+%s/min" % Currency.format(Currency.round_half_up(rate)))
				else:
					parts.append("+%s %s" % [String.num(rate, 1), r])
			return "%s%s/min%s" % [burned, ", ".join(parts) if not parts.is_empty() else "0", "" if bool(t.plots[i]["inside"]) else " (outside +25%)"]
		if b == "storehouse":
			return "%sStorage %d. %s" % [burned, int(Economy.storage_cap(t)), d["description"]]
		return burned + String(d["description"])
	match target:
		"town_hall":
			return "Plots %d/%d · Storage %d · Taxes %s/min" % [t.plots_used(), t.plot_cap(), int(Economy.storage_cap(t)), Currency.format(Currency.round_half_up(Economy.taxes(t)))]
		"wall":
			var hp: Array = d["effects"]["hp"]
			var bonus: float = Military.wall_defence_bonus(lv)
			return "HP %d · defender +%d%% · archer damage +%d%%/level. %s" % [
				int(hp[clampi(lv, 0, hp.size() - 1)]), roundi(bonus * 100.0),
				roundi(float(Defs.econ("wall_archer_damage_per_level")) * 100.0), d["description"]]
	return String(d["description"])

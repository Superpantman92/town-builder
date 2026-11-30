class_name BuildTab
extends VBoxContainer
## Paged build choices for an empty plot, or upgrades for the current town.

const CARD_GAP := 8
const COST_RESOURCES: Array[String] = ["wood", "stone", "iron", "grain", "gold"]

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
## Building ids for an empty plot, or Town Hall, Wall and plot targets.
var _rows: Dictionary = {}
var _grid: GridContainer
var _header: Label
var _pager: HBoxContainer
var _previous: Button
var _next: Button
var _page_label: Label
var _page: int = 0
var _mode: String = ""


func _ready() -> void:
	name = "Build"
	add_theme_constant_override("separation", CARD_GAP)
	_header = Label.new()
	_header.name = "Header"
	_header.add_theme_font_size_override("font_size", 13)
	_header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_header.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_header)
	# The host lets the tab shrink before deciding how many full rows fit.
	var cards := Control.new()
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cards)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_grid.add_theme_constant_override("h_separation", CARD_GAP)
	_grid.add_theme_constant_override("v_separation", CARD_GAP)
	cards.add_child(_grid)
	_pager = HBoxContainer.new()
	_pager.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_pager)
	_previous = _page_button("Previous", -1)
	_page_label = Label.new()
	_page_label.name = "BuildPage"
	_pager.add_child(_page_label)
	_next = _page_button("Next", 1)
	resized.connect(_layout_page)
	Game.resources_changed.connect(_on_changed)
	Game.build_started.connect(_on_build_changed)
	Game.build_finished.connect(func(id: String, target: String, _level: int) -> void:
		_on_build_changed(id, target))
	refresh()


func _page_button(caption: String, direction: int) -> Button:
	var button := Button.new()
	button.name = caption + "BuildPage"
	button.text = caption
	button.theme_type_variation = "BarButton"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void:
		_page += direction
		_layout_page()
		animate_cards())
	_pager.add_child(button)
	return button


func _layout_page() -> void:
	var cards: Array[Node] = _grid.get_children()
	var maximum := Vector2.ZERO
	for card: Control in cards:
		maximum = maximum.max(card.get_combined_minimum_size())
	_grid.columns = clampi(floori((size.x + CARD_GAP) / (maximum.x + CARD_GAP)), 1, 3)
	var row_height: float = maximum.y + CARD_GAP
	var available: float = size.y - _header.get_combined_minimum_size().y
	var unpaged: int = maxi(1, floori(available / row_height)) * _grid.columns
	_pager.visible = cards.size() > unpaged
	if _pager.visible:
		available -= _pager.get_combined_minimum_size().y + CARD_GAP
	var per_page: int = maxi(1, floori(available / row_height)) * _grid.columns
	var pages: int = maxi(1, ceili(float(cards.size()) / per_page))
	_page = clampi(_page, 0, pages - 1)
	var start: int = _page * per_page
	for i: int in cards.size():
		(cards[i] as Control).visible = i >= start and i < start + per_page
	_previous.disabled = _page == 0
	_next.disabled = _page == pages - 1
	_page_label.text = "%d / %d" % [_page + 1, pages]
	_grid.offset_bottom = _grid.get_combined_minimum_size().y


## Shows the build grid for empty plot `index`, or the overview for -1.
func show_plot(index: int) -> void:
	if plot_index != index:
		_page = 0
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
	_page = 0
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


func animate_cards() -> void:
	var shown: int = 0
	for card: Control in _grid.get_children():
		if card.visible:
			UiMotion.fade_in_item(card, shown)
			shown += 1


func _make_card(key: String) -> Control:
	var card := PanelContainer.new()
	card.name = key.replace(":", "_")
	card.theme_type_variation = "Card"
	card.custom_minimum_size.x = 186
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	UiTheme.illustrate_tooltip(card, key)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 4)
	card.add_child(text)
	var head := HBoxContainer.new()
	text.add_child(head)
	var picture: TextureRect = UiTheme.icon_rect(key, 23)
	head.add_child(picture)
	var title := Label.new()
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 14)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(title)
	var badge_frame := PanelContainer.new()
	badge_frame.name = "LevelBadge"
	badge_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var badge_style: StyleBoxFlat = UiTheme.box(Color(UiTheme.GOLD, 0.12), UiTheme.FRAME, 1, 4)
	badge_style.set_content_margin_all(2)
	badge_style.content_margin_left = 5
	badge_style.content_margin_right = 5
	badge_frame.add_theme_stylebox_override("panel", badge_style)
	head.add_child(badge_frame)
	var badge := Label.new()
	badge.add_theme_font_size_override("font_size", 11)
	badge.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
	badge_frame.add_child(badge)
	var cost := HBoxContainer.new()
	cost.name = "Cost"
	cost.add_theme_constant_override("separation", 5)
	text.add_child(cost)
	var prices: Dictionary[String, Label] = {}
	for resource: String in COST_RESOURCES:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 2)
		cost.add_child(chip)
		chip.add_child(UiTheme.icon_rect(resource, 12))
		prices[resource] = _cost_label(chip)
	var time: Label = _cost_label(cost)
	time.name = "BuildTime"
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
	_rows[key] = {"card": card, "picture": picture, "title": title, "badge": badge,
		"cost": cost, "prices": prices, "time": time, "button": button, "progress": progress}
	return card


func _cost_label(parent: Control) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", UiTheme.CAPTION_TEXT)
	label.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
	parent.add_child(label)
	return label


func _set_identity(row: Dictionary, building_name: String, level: int, details: String) -> void:
	var title: Label = row["title"]
	title.text = building_name
	var badge: Label = row["badge"]
	badge.text = "L%d" % level
	(badge.get_parent() as Control).visible = level >= 0
	var card: Control = row["card"]
	card.tooltip_text = "%s\n%s" % [building_name, details]


func _set_price(row: Dictionary, costs: Dictionary, seconds: float, note: String = "") -> void:
	for resource: String in COST_RESOURCES:
		var label: Label = row["prices"][resource]
		var amount: int = roundi(float(costs.get(resource, 0)))
		(label.get_parent() as Control).visible = amount > 0
		label.text = str(amount)
	var time: Label = row["time"]
	time.text = note if note != "" else Game.format_clock(seconds)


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
	var rebuilt: bool = mode != _mode
	if rebuilt:
		_rebuild(mode)
	if mode != "overview":
		var inside: bool = bool(t.plots[plot_index]["inside"])
		var zone: String = "Inside the walls" if inside else "Outside the walls"
		_header.text = "%s · Plot %d · Plots %d/%d" % [zone, plot_index + 1, t.plots_used(), t.plot_cap()]
		_header.tooltip_text = "Protected until capture" if inside else "25% more output · Can be raided"
		_header.add_theme_color_override("font_color", UiTheme.ZONE_INSIDE if inside else UiTheme.ZONE_OUTSIDE)
		_refresh_grid(t)
	else:
		_header.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
		_header.text = "Plots %d/%d · Storage %d" % [t.plots_used(), t.plot_cap(), int(Economy.storage_cap(t))]
		_header.tooltip_text = ""
		_refresh_overview(t)
	_layout_page()
	if rebuilt and is_visible_in_tree():
		animate_cards()


func _refresh_grid(t: Town) -> void:
	for building: String in _rows:
		var row: Dictionary = _rows[building]
		var def: Dictionary = Defs.building(building)
		var costs: Dictionary = Town.level_cost(building, 1)
		var duration: float = Town.level_time(building, 1)
		var details: String = String(def["description"])
		_set_identity(row, def["name"], 1, details)
		_set_price(row, costs, duration)
		var reason: String = t.build_block_reason(plot_index, building)
		var button: Button = row["button"]
		button.disabled = reason != ""
		button.text = "Build"
		if reason == "Not enough resources":
			reason = ActionCatalog.short_text(t, costs)
		button.tooltip_text = UiTheme.action_tooltip(reason, "%s\n%s\n%s · %s" % [
			def["name"], details, cost_text(costs), Game.format_clock(duration)])


func _refresh_overview(t: Town) -> void:
	for key: String in _rows:
		var row: Dictionary = _rows[key]
		var btn: Button = row["button"]
		var id: String = t.building_of(key)
		var picture: TextureRect = row["picture"]
		picture.texture = UiTheme.icon(id)
		picture.visible = picture.texture != null
		btn.set("icon_id", id)
		(row["card"] as Control).set("icon_id", id)
		if Town.is_plot_target(key) and id == "":
			var i: int = Town.plot_index(key)
			var inside: bool = bool(t.plots[i]["inside"])
			_set_identity(row, "Empty plot %d" % (i + 1), -1,
				"Protected until capture" if inside else "25% more output · Can be raided")
			_set_price(row, {}, 0.0, "Inside the walls" if inside else "Outside the walls")
			var full: bool = t.plots_used() >= t.plot_cap()
			btn.disabled = full
			btn.text = "Build here"
			btn.tooltip_text = UiTheme.action_tooltip("Plots %d/%d" % [t.plots_used(), t.plot_cap()] if full else "",
				"Open the build grid for this plot")
			continue
		var d: Dictionary = t.def_of(key)
		var lv: int = t.target_level(key)
		var details: String = effect_text(t, key)
		_set_identity(row, d["name"], lv, details)
		var reason: String = t.upgrade_block_reason(key)
		if reason == "Max level":
			_set_price(row, {}, 0.0, "Fully upgraded")
		else:
			_set_price(row, t.upgrade_cost(key), t.upgrade_time(key))
		btn.disabled = reason != ""
		var sel: Dictionary = {"kind": "building", "site": town_id, "target": key, "army": -1}
		if key == "town_hall":
			sel = {"kind": "own_town", "site": town_id, "target": "", "army": -1}
		# Short action label; the block reason lives in the tooltip (#148).
		if key == "wall":
			btn.text = "Upgrade Wall"
		else:
			btn.text = "Build" if lv == 0 else "Upgrade"
		btn.tooltip_text = ActionCatalog.tooltip_text(sel, "upgrade") + "\n" + details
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
			var duration: float = t.repair_time(i)
			btn.tooltip_text = UiTheme.action_tooltip(r, "Repair %s\n%s · %s" % [
				d["name"], cost_text(repair), Game.format_clock(duration)])
			_set_price(row, repair, duration)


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


static func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for r: String in ["wood", "stone", "iron", "grain"]:
		if float(cost.get(r, 0.0)) > 0.0:
			parts.append("%d %s" % [int(cost[r]), r])
	var coin: String = Treasury.format_cost(cost)
	if coin != "free":
		parts.append(coin)
	return ", ".join(parts) if not parts.is_empty() else "free"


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

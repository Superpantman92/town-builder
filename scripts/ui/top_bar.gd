extends PanelContainer
## Civ-style top bar (C1), 40 px: resource chips (icon, amount/cap, +rate;
## red when negative, amber above 90% of cap), day and clock with pause and
## speed in the centre, and Armies / Diplomacy / Log / Menu on the right.
##
## Issue #232: clicking any resource chip opens the one Market screen.

signal armies_pressed
signal diplomacy_pressed
signal log_pressed
signal menu_pressed
## Issue #232: a resource chip was clicked; open the Market.
signal market_pressed

const SHOWN: Array[String] = ["wood", "stone", "iron", "grain", "gold"]
const CoinStacks := preload("res://scripts/ui/coin_stacks.gd")

var chips: Dictionary = {}
## Produced resource -> the small market-price label under its chip.
var prices: Dictionary = {}
var row: BoxContainer
## True when narrow: chips drop the storage cap.
var compact: bool = false
var _coin_stacks: CoinStacks
var _plots: Label
var _pop: Label
var _food: Label
var _clock: Label
var _pause: Button
var _speed_buttons: Dictionary = {}
var _timer: float = 0.0

## Top-bar chip cell per resource, so the pointer can rest below the icon.
var _chip_cells: Dictionary = {}



func _ready() -> void:
	name = "TopBar"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var touch: bool = TouchMap.available()
	var bar_height: float = UiTheme.TOP_BAR_H + TouchMap.CONTROL_TARGET if touch else UiTheme.TOP_BAR_H
	offset_bottom = bar_height
	custom_minimum_size.y = bar_height
	var sb := UiTheme.panel_box()
	sb.set_corner_radius_all(0)
	sb.bg_color = Color(0.03, 0.035, 0.04, 0.9)
	sb.set_border_width_all(0)
	sb.border_width_bottom = 1
	sb.shadow_size = 4
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	add_theme_stylebox_override("panel", sb)
	# The row lives in a plain holder (not a container) so it can shrink to
	# fit when the scaled view is narrow (UI scale 150% at 16:9 = 853 px).
	var holder := Control.new()
	holder.name = "Holder"
	holder.clip_contents = true
	holder.custom_minimum_size.y = bar_height - 4.0
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	holder.resized.connect(fit_row)
	row = BoxContainer.new()
	row.vertical = touch
	row.name = "Row"
	row.minimum_size_changed.connect(fit_row, CONNECT_DEFERRED)
	row.add_theme_constant_override("separation", 3 if touch else UiTheme.GAP)
	holder.add_child(row)
	var left := HBoxContainer.new()
	left.name = "Resources"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER if touch else BoxContainer.ALIGNMENT_BEGIN
	left.add_theme_constant_override("separation", 6)
	row.add_child(left)
	for r: String in SHOWN:
		var cell := VBoxContainer.new()
		cell.name = "Cell_" + r
		cell.add_theme_constant_override("separation", -3)
		cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		if touch:
			cell.custom_minimum_size = Vector2(TouchMap.CONTROL_TARGET, 32)
		_chip_cells[r] = cell
		if not Game.campaign.allows("market"):
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			cell.tooltip_text = "Click to open the Market"
		cell.gui_input.connect(func(e: InputEvent) -> void: _chip_input(e, r))
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 3)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(top)
		var icon: TextureRect = _chip_icon(r)
		top.add_child(icon)
		if r == "gold":
			# Coin pile that grows with the treasury (#146, gold only).
			_coin_stacks = CoinStacks.new()
			top.add_child(_coin_stacks)
		var l := ResourceChip.new()
		l.configure(r, icon)
		l.name = r.capitalize()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.custom_minimum_size.x = 0
		l.tooltip_text = "Gold on hand and net per minute" if r == "gold" else "%s: stock / storage cap, net per minute" % r.capitalize()
		top.add_child(l)
		chips[r] = l
		if r != "gold":
			var price := Label.new()
			price.name = "Price_" + r
			price.mouse_filter = Control.MOUSE_FILTER_IGNORE
			price.add_theme_font_size_override("font_size", 9)
			price.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.65))
			price.tooltip_text = "Current order-book rate for %s (N units for 1g)" % r
			cell.add_child(price)
			price.visible = Game.campaign.allows("market")
			prices[r] = price
		left.add_child(cell)
	# One-click grain sale without opening the Bank (PR #141).
	left.add_child(_chip_icon("build"))
	_plots = Label.new()
	_plots.name = "Plots"
	_plots.mouse_filter = Control.MOUSE_FILTER_PASS
	_plots.tooltip_text = "Plots used / buildable (Town Hall 1: 7, 2: 11, 3: 15). 8 inside the walls, 12 outside."
	left.add_child(_plots)
	# Population: citizens, applied production bonus and food in vs needed.
	var pop_cell := VBoxContainer.new()
	pop_cell.name = "Cell_population"
	pop_cell.add_theme_constant_override("separation", -3)
	pop_cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pop_cell.mouse_filter = Control.MOUSE_FILTER_PASS
	var pop_top := HBoxContainer.new()
	pop_top.add_theme_constant_override("separation", 3)
	pop_cell.add_child(pop_top)
	pop_top.add_child(_chip_icon("build_population"))
	_pop = Label.new()
	_pop.name = "Population"
	_pop.mouse_filter = Control.MOUSE_FILTER_PASS
	_pop.add_theme_font_size_override("font_size", 13)
	pop_top.add_child(_pop)
	_food = Label.new()
	_food.name = "Food"
	_food.mouse_filter = Control.MOUSE_FILTER_PASS
	_food.add_theme_font_size_override("font_size", 9)
	pop_cell.add_child(_food)
	left.add_child(pop_cell)
	var nav: BoxContainer = row
	if touch:
		nav = HBoxContainer.new()
		row.add_child(nav)
	var mid := HBoxContainer.new()
	mid.name = "Clock"
	mid.add_theme_constant_override("separation", 6)
	nav.add_child(mid)
	_clock = Label.new()
	_clock.name = "Time"
	_clock.custom_minimum_size.x = 110
	_clock.add_theme_font_size_override("font_size", 14)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.mouse_filter = Control.MOUSE_FILTER_PASS
	_clock.tooltip_text = "Day and match time. Rates are per minute."
	mid.add_child(_clock)
	_pause = _text_button(mid, "PauseButton", "", "Pause (P). Orders still work while paused.")
	UiTheme.set_button_icon(_pause, "pause", 16)
	_pause.toggle_mode = true
	_pause.pressed.connect(func() -> void:
		Game.paused = _pause.button_pressed
		Game.speed_changed.emit(Game.speed))
	for s: float in Game.SPEEDS:
		var b := _text_button(mid, "Speed%d" % int(s), "%dx" % int(s), "Game speed %dx (%d)" % [int(s), Game.SPEEDS.find(s) + 1])
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			Game.paused = false
			Game.set_speed(s))
		_speed_buttons[s] = b
	var right := HBoxContainer.new()
	right.name = "Menus"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_END
	nav.add_child(right)
	right.add_theme_constant_override("separation", 4)
	# Mockup: plain text links split by thin gold rules.
	if Game.campaign.allows("military"):
		_link(right, "ArmiesButton", "Armies", "Your armies: click one to select it").pressed.connect(func() -> void: armies_pressed.emit())
		_rule(right)
	if Game.campaign.allows("diplomacy"):
		_link(right, "DiplomacyButton", "Diplomacy", "Relations, gifts and alliances").pressed.connect(func() -> void: diplomacy_pressed.emit())
		_rule(right)
	_link(right, "LogButton", "Log", "Full event log").pressed.connect(func() -> void: log_pressed.emit())
	_rule(right)
	_link(right, "MenuButton", "Menu", "Pause menu (Esc with nothing selected)").pressed.connect(func() -> void: menu_pressed.emit())
	Game.match_started.connect(refresh)
	Game.player_town_changed.connect(func(_id: String) -> void: refresh())
	Game.speed_changed.connect(func(_s: float) -> void: _refresh_speed())
	Settings.changed.connect(_refresh_speed)
	refresh()
	_refresh_speed()
	fit_row.call_deferred()


## Issue #232: every resource chip opens the one Market screen.
func _chip_input(event: InputEvent, _resource: String) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		market_pressed.emit()


## Old popover hooks: the chip popovers are gone (issue #232), so nothing
## sits under the bar any more.
func sell_popover_rect() -> Rect2:
	return Rect2()


func close_popovers() -> bool:
	return false


func handle_key(_keycode: int) -> bool:
	return false


func fit_row() -> void:
	var holder: Control = row.get_parent()
	var avail: Vector2 = holder.size
	if avail.x <= 0.0:
		return
	var want_compact: bool = avail.x < 1180.0
	if want_compact != compact:
		compact = want_compact
		refresh()
	var need: float = row.get_combined_minimum_size().x
	var s: float = minf(1.0, avail.x / maxf(need, 1.0))
	row.scale = Vector2(s, s)
	row.size = Vector2(avail.x / s, avail.y / s)
	row.position = Vector2.ZERO


func _chip_icon(r: String) -> TextureRect:
	var ic := TextureRect.new()
	ic.name = "Icon_" + r
	ic.texture = UiTheme.icon(r)
	ic.custom_minimum_size = Vector2(20, 20)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


func _text_button(parent: Control, p_name: String, text: String, tip: String) -> Button:
	var b := Button.new()
	b.name = p_name
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = "BarButton"
	if TouchMap.available():
		b.custom_minimum_size = Vector2.ONE * TouchMap.CONTROL_TARGET
	parent.add_child(b)
	return b


func _link(parent: Control, p_name: String, text: String, tip: String) -> Button:
	var b := _text_button(parent, p_name, text, tip)
	b.theme_type_variation = "TextLink"
	return b


func _rule(parent: Control) -> void:
	var r := ColorRect.new()
	r.color = Color(UiTheme.FRAME, 0.9)
	r.custom_minimum_size = Vector2(1, 16)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= 0.25:
		_timer = 0.0
		refresh()


func refresh() -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var net: Dictionary = Economy.net_rates(t)
	for r: String in SHOWN:
		var chip: ResourceChip = chips[r]
		var cap: float = Economy.cap(t, r) if r != "gold" else INF
		chip.update_stock(float(t.stock[r]), float(net.get(r, 0.0)), cap, compact, t.get_instance_id())
		if r == "gold" and _coin_stacks != null:
			_coin_stacks.set_amount(int(t.stock[r]))
		if prices.has(r):
			var mr: Dictionary = Game.market_rate(r)
			var ratio: int = int(mr["ratio"])
			(prices[r] as Label).text = ("mkt %d:1" % ratio) if ratio > 0 else "mkt -"
	_plots.text = "Plots %d/%d" % [t.plots_used(), t.plot_cap()]
	_refresh_population(t)
	_clock.text = "Day %d  %s" % [int(Game.clock / 600.0) + 1, Game.format_clock(Game.clock)]


## Population chip: amber while the bonus is cut by a food shortage, red when
## the citizens get no food at all (or grain is falling).
func _refresh_population(t: Town) -> void:
	var pr: Dictionary = InfoText.population_readout(t)
	var bonus_pct: int = roundi(float(pr["bonus"]) * 100.0)
	if compact:
		_pop.text = "%d +%d%%" % [int(pr["pop"]), bonus_pct]
	else:
		_pop.text = "Pop %d/%d +%d%%" % [int(pr["pop"]), int(pr["max"]), bonus_pct]
	_food.text = "food +%.0f / -%.0f" % [float(pr["grain_in"]), float(pr["units_eat"]) + float(pr["citizens_eat"])]
	_pop.tooltip_text = String(pr["tip"])
	_food.tooltip_text = String(pr["tip"])
	match String(pr["status"]):
		"starving":
			_pop.add_theme_color_override("font_color", UiTheme.RED)
			_food.add_theme_color_override("font_color", UiTheme.RED)
		"short":
			_pop.add_theme_color_override("font_color", UiTheme.AMBER)
			_food.add_theme_color_override("font_color", UiTheme.AMBER)
		_:
			_pop.remove_theme_color_override("font_color")
			if float(pr["net"]) < 0.0:
				_food.add_theme_color_override("font_color", UiTheme.AMBER)
			else:
				_food.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.65))


func _refresh_speed() -> void:
	_pause.set_pressed_no_signal(Game.paused)
	_pause.icon = UiTheme.icon("play" if Game.paused else "pause")
	var pause_key: String = OS.get_keycode_string(Keybinds.code_for("toggle_pause", KEY_P))
	_pause.tooltip_text = ("Resume (%s)" if Game.paused else "Pause (%s). Orders still work while paused.") % pause_key
	for s: float in _speed_buttons:
		var button: Button = _speed_buttons[s]
		var index: int = Game.SPEEDS.find(s)
		var key: String = OS.get_keycode_string(Keybinds.code_for("speed_%d" % (index + 1), KEY_1 + index))
		button.tooltip_text = "%s speed (%s)" % [button.text, key]
		button.set_pressed_no_signal(not Game.paused and is_equal_approx(s, Game.speed))

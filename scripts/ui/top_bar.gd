extends PanelContainer
## Civ-style top bar (C1), 40 px: resource chips (icon, amount/cap, +rate;
## red when negative, amber above 90% of cap), day and clock with pause and
## speed in the centre, and Armies / Diplomacy / Log / Menu on the right.

signal armies_pressed
signal diplomacy_pressed
signal log_pressed
signal menu_pressed

const SHOWN: Array[String] = ["wood", "stone", "iron", "grain"]

var chips: Dictionary = {}
## Produced resource -> the small market-price label under its chip.
var prices: Dictionary = {}
var row: HBoxContainer
## True when narrow: chips drop the storage cap.
var compact: bool = false
var _plots: Label
var _gold_label: Label
var _silver_label: Label
var _net_label: Label
var _sell_grain: Button
var _clock: Label
var _pause: Button
var _speed_buttons: Dictionary = {}
var _timer: float = 0.0


func _ready() -> void:
	name = "TopBar"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_bottom = UiTheme.TOP_BAR_H
	custom_minimum_size.y = UiTheme.TOP_BAR_H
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
	holder.custom_minimum_size.y = UiTheme.TOP_BAR_H - 4.0
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	holder.resized.connect(fit_row)
	row = HBoxContainer.new()
	row.name = "Row"
	holder.add_child(row)
	var left := HBoxContainer.new()
	left.name = "Resources"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	row.add_child(left)
	for r: String in SHOWN:
		var cell := VBoxContainer.new()
		cell.name = "Cell_" + r
		cell.add_theme_constant_override("separation", -3)
		cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 3)
		cell.add_child(top)
		top.add_child(_chip_icon(r))
		var l := Label.new()
		l.name = r.capitalize()
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.add_theme_font_size_override("font_size", 13)
		l.custom_minimum_size.x = 0
		l.tooltip_text = "%s: stock / storage cap, net per minute" % r.capitalize()
		top.add_child(l)
		chips[r] = l
		if r != "gold":
			var price := Label.new()
			price.name = "Price_" + r
			price.mouse_filter = Control.MOUSE_FILTER_PASS
			price.add_theme_font_size_override("font_size", 9)
			price.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.65))
			price.tooltip_text = "Market price per %s in silver (10 silver = 1 gold)" % r
			cell.add_child(price)
			prices[r] = price
		left.add_child(cell)
	# One-click grain sale without opening the Bank (next to the grain chip).
	_sell_grain = Button.new()
	_sell_grain.name = "SellSurplusGrain"
	_sell_grain.text = "Sell grain"
	_sell_grain.theme_type_variation = "BarButton"
	_sell_grain.focus_mode = Control.FOCUS_NONE
	_sell_grain.custom_minimum_size = Vector2(72, 24)
	_sell_grain.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sell_grain.tooltip_text = "Sell surplus grain to the Bank, keeping max(50, 25% of storage) and 2 minutes of upkeep"
	_sell_grain.pressed.connect(_sell_surplus_grain)
	left.add_child(_sell_grain)
	# Two coin balances: whole gold and the 0..100 silver stack, plus the net rate.
	var gold_cell := HBoxContainer.new()
	gold_cell.name = "GoldCell"
	gold_cell.add_theme_constant_override("separation", 3)
	gold_cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left.add_child(gold_cell)
	_coin_icon(gold_cell, "gold")
	_gold_label = Label.new()
	_gold_label.name = "Gold"
	_gold_label.add_theme_font_size_override("font_size", 13)
	_gold_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_gold_label.tooltip_text = "Gold coins (10 silver = 1 gold). Gold is unbounded."
	gold_cell.add_child(_gold_label)
	var silver_cell := HBoxContainer.new()
	silver_cell.name = "SilverCell"
	silver_cell.add_theme_constant_override("separation", 3)
	silver_cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left.add_child(silver_cell)
	_coin_icon(silver_cell, "silver")
	_silver_label = Label.new()
	_silver_label.name = "Silver"
	_silver_label.add_theme_font_size_override("font_size", 13)
	_silver_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_silver_label.tooltip_text = "Silver coins (0..100). Above 100 the excess auto-converts 10s -> 1g."
	silver_cell.add_child(_silver_label)
	_net_label = Label.new()
	_net_label.name = "NetRate"
	_net_label.add_theme_font_size_override("font_size", 10)
	_net_label.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.7))
	_net_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_net_label.tooltip_text = "Net treasury change per minute, in silver value."
	silver_cell.add_child(_net_label)
	left.add_child(_chip_icon("build"))
	_plots = Label.new()
	_plots.name = "Plots"
	_plots.mouse_filter = Control.MOUSE_FILTER_PASS
	_plots.tooltip_text = "Plots used / buildable (Town Hall 1: 7, 2: 11, 3: 15). 8 inside the walls, 12 outside."
	left.add_child(_plots)
	var mid := HBoxContainer.new()
	mid.name = "Clock"
	mid.add_theme_constant_override("separation", 6)
	row.add_child(mid)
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
	row.add_child(right)
	right.add_theme_constant_override("separation", 4)
	# Mockup: plain text links split by thin gold rules.
	_link(right, "ArmiesButton", "Armies", "Your armies: click one to select it").pressed.connect(func() -> void: armies_pressed.emit())
	_rule(right)
	_link(right, "DiplomacyButton", "Diplomacy", "Relations, gifts and alliances (D with your town selected)").pressed.connect(func() -> void: diplomacy_pressed.emit())
	_rule(right)
	_link(right, "LogButton", "Log", "Full event log").pressed.connect(func() -> void: log_pressed.emit())
	_rule(right)
	_link(right, "MenuButton", "Menu", "Pause menu (Esc with nothing selected)").pressed.connect(func() -> void: menu_pressed.emit())
	Game.speed_changed.connect(func(_s: float) -> void: _refresh_speed())
	refresh()
	_refresh_speed()
	fit_row.call_deferred()


## Lay the row out at full width, or scale it down to fit a narrow bar.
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
	row.position = Vector2(0, 0)


func _coin_icon(parent: Control, coin: String) -> void:
	var ic := _chip_icon("gold")
	ic.name = "Icon_" + coin
	if coin == "silver":
		ic.modulate = Color(0.82, 0.86, 0.92)
	parent.add_child(ic)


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
	var gold: int = Treasury.gold(t)
	var silver: int = Treasury.silver(t)
	_gold_label.text = "Gold %d" % gold
	_silver_label.text = "Silver %d" % silver
	var coin_rate: float = float(net.get("gold", 0.0))
	var rate_text: String = Currency.format_rate(coin_rate)
	_net_label.text = rate_text
	_net_label.add_theme_color_override("font_color", UiTheme.RED if coin_rate < 0.0 else Color(UiTheme.TEXT, 0.7))
	for r: String in SHOWN:
		var l: Label = chips[r]
		var amount: float = float(t.stock[r])
		var rate: float = float(net.get(r, 0.0))
		var cap: float = Economy.cap(t, r)
		if compact:
			l.text = "%d %s" % [int(amount), _signed(rate)]
		else:
			l.text = "%d/%d %s" % [int(amount), int(cap), _signed(rate)]
		if prices.has(r):
			var price_text: String = Game.market.price_text(r)
			if t.level("market") >= 2:
				var trend: float = Game.market.trend(r)
				if absf(trend) >= 0.05:
					price_text += " %s%.0f%%" % ["+" if trend > 0.0 else "", trend]
			(prices[r] as Label).text = price_text
		if amount >= cap * 0.9:
			l.add_theme_color_override("font_color", UiTheme.AMBER)
			continue
		if rate < 0.0:
			l.add_theme_color_override("font_color", UiTheme.RED)
		else:
			l.remove_theme_color_override("font_color")
	_plots.text = "Plots %d/%d" % [t.plots_used(), t.plot_cap()]
	_sell_grain.disabled = t.level("market") < 1 or Game.bank_surplus_amount(t.id, "grain") < 1.0
	_clock.text = "Day %d  %s" % [int(Game.clock / 600.0) + 1, Game.format_clock(Game.clock)]


## Quick one-click grain sale from the top bar (same reserve rules as the Bank).
func _sell_surplus_grain() -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var sold: int = Game.bank_sell_surplus_grain_units(t.id)
	if sold > 0:
		Game.log_event("Sold %d surplus grain to the Bank" % sold)
	else:
		Game.log_event("No surplus grain above the reserve to sell")
	refresh()


func _refresh_speed() -> void:
	_pause.set_pressed_no_signal(Game.paused)
	_pause.icon = UiTheme.icon("play" if Game.paused else "pause")
	_pause.tooltip_text = "Resume (P)" if Game.paused else "Pause (P). Orders still work while paused."
	for s: float in _speed_buttons:
		(_speed_buttons[s] as Button).set_pressed_no_signal(not Game.paused and is_equal_approx(s, Game.speed))


static func _signed(v: float) -> String:
	return ("+%.0f" % v) if v >= 0.0 else ("%.0f" % v)

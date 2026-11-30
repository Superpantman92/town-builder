extends PanelContainer
## Civ-style top bar (C1), 40 px: resource chips (icon, amount/cap, +rate;
## red when negative, amber above 90% of cap), day and clock with pause and
## speed in the centre, and Armies / Diplomacy / Log / Menu on the right.
##
## Resource chips open the sell popover on click. The Gold chip opens the
## buy popover on hover or click.

signal armies_pressed
signal diplomacy_pressed
signal log_pressed
signal menu_pressed

const SHOWN: Array[String] = ["wood", "stone", "iron", "grain", "gold"]
const CoinStacks := preload("res://scripts/ui/coin_stacks.gd")
const SELL_WIDTH := 250.0
## Grace after the pointer leaves a chip/popover before it closes, so moving
## from the chip onto the popover does not flicker it shut.
const POP_GRACE := 0.35

var chips: Dictionary = {}
## Produced resource -> the small market-price label under its chip.
var prices: Dictionary = {}
var row: BoxContainer
## True when narrow: chips drop the storage cap.
var compact: bool = false
var _coin_stacks: CoinStacks
var _plots: Label
var _sell_grain: Button
var _pop: Label
var _food: Label
var _clock: Label
var _pause: Button
var _speed_buttons: Dictionary = {}
var _timer: float = 0.0

# --- Market v3 popovers -----------------------------------------------------
var _popover_host: Control
var _sell_pop: PanelContainer
var _sell_res: String = "wood"
var _sell_controls: VBoxContainer
var _sell_gate: Label
var _sell_title: Label
var _sell_ratio: int
var _sell_price: Label
var _sell_minus: Button
var _sell_plus: Button
var _sell_amount: SpinBox
var _sell_market: Label
var _sell_submit: Button
var _sell_quick: Array[Button] = []
var _buy_pop: PanelContainer
var _buy_rows: Dictionary = {}
var _buy_status: Label
## Top-bar chip cell per resource, so the pointer can rest below the icon.
var _chip_cells: Dictionary = {}
var _active_pop: PanelContainer
var _pop_anchor: Control
var _pop_grace: float = 0.0
var _pop_pinned: bool = false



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
		elif r == "gold":
			cell.tooltip_text = "Gold: hover or click to buy resources from the order book"
		else:
			cell.tooltip_text = "Click to sell %s at the Market" % r
		if r == "gold":
			cell.mouse_entered.connect(_hover_buy)
			cell.mouse_exited.connect(_start_pop_grace)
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
	_sell_grain = Button.new()
	_sell_grain.name = "SellSurplusGrain"
	_sell_grain.text = "Sell grain"
	_sell_grain.theme_type_variation = "BarButton"
	_sell_grain.focus_mode = Control.FOCUS_NONE
	_sell_grain.custom_minimum_size = Vector2(72, 32 if touch else 24)
	_sell_grain.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sell_grain.tooltip_text = "Sell surplus grain to the Bank at 1g per 8 units, keeping max(50, 25% of storage) and 2 minutes of upkeep"
	_sell_grain.pressed.connect(_sell_surplus_grain)
	left.add_child(_sell_grain)
	_sell_grain.visible = Game.campaign.allows("market")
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
	# A plain host keeps both popovers out of the bar's container layout.
	_popover_host = Control.new()
	_popover_host.name = "ResourcePopovers"
	_popover_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_popover_host)
	_build_sell_pop()
	_build_buy_pop()
	refresh()
	_refresh_speed()
	fit_row.call_deferred()


func _open_sell(resource: String) -> void:
	if not Game.campaign.allows("market") or not OrderBook.RESOURCES.has(resource):
		return
	_sell_res = resource
	var town: Town = Game.player_town()
	if town != null and town.level("market") >= 1:
		_sell_ratio = int(Game.ask_of(town.id, resource)["ratio"])
	_sell_title.text = resource.capitalize()
	_sell_amount.set_value_no_signal(0.0)
	_refresh_sell_pop()
	_present_popover(_sell_pop, _chip_cells[resource], SELL_WIDTH, true)


func _hover_buy() -> void:
	if not _pop_pinned:
		_open_buy()


## Shows one popover at a time and remembers the chip it hangs from.
func _present_popover(pop: PanelContainer, anchor: Control, width: float, pinned: bool) -> void:
	if _active_pop != null and _active_pop != pop:
		_active_pop.hide()
	_active_pop = pop
	_pop_anchor = anchor
	_pop_pinned = pinned
	_pop_grace = POP_GRACE
	pop.z_index = 50
	pop.show()
	_place_popover(pop, anchor, width)


func sell_popover_rect() -> Rect2:
	if _sell_pop != null and _sell_pop.is_visible_in_tree():
		return _sell_pop.get_global_rect()
	return Rect2()


func _start_pop_grace() -> void:
	_pop_grace = POP_GRACE


## Closes either resource popover. Returns true when one was open.
func close_popovers() -> bool:
	var was_open: bool = (_sell_pop != null and _sell_pop.visible) or (_buy_pop != null and _buy_pop.visible)
	if _sell_pop != null:
		_sell_pop.hide()
	if _buy_pop != null:
		_buy_pop.hide()
	_active_pop = null
	_pop_anchor = null
	_pop_pinned = false
	_pop_grace = 0.0
	return was_open


## Keeps a hovered popover open while the pointer is over the chip or card;
## otherwise a small grace delay lets the pointer cross the gap.
func _tick_popover_grace(delta: float) -> void:
	if _active_pop == null or _pop_pinned or not _active_pop.visible:
		return
	var mouse: Vector2 = get_global_mouse_position()
	var over: bool = _active_pop.get_global_rect().has_point(mouse)
	if not over and _pop_anchor != null and is_instance_valid(_pop_anchor):
		over = _pop_anchor.get_global_rect().has_point(mouse)
	if over:
		_pop_grace = POP_GRACE
		return
	_pop_grace -= delta
	if _pop_grace <= 0.0:
		close_popovers()


func _input(event: InputEvent) -> void:
	if _active_pop == null or not _active_pop.is_visible_in_tree() or not event.is_pressed():
		return
	if event is InputEventKey and event.keycode == KEY_ESCAPE and not event.echo:
		close_popovers()
		get_viewport().set_input_as_handled()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		if not _active_pop.get_global_rect().has_point(click.position) \
				and not _pop_anchor.get_global_rect().has_point(click.position):
			close_popovers()


func handle_key(keycode: int) -> bool:
	return close_popovers() if keycode == KEY_ESCAPE else false


func _refresh_sell_pop(reset: bool = false) -> void:
	var town: Town = Game.player_town()
	var can_trade: bool = town != null and town.level("market") >= 1
	var changed: bool = _sell_controls.visible != can_trade
	_sell_controls.visible = can_trade
	_sell_gate.visible = not can_trade
	if changed and _active_pop == _sell_pop:
		_place_popover(_sell_pop, _pop_anchor, SELL_WIDTH)
	if not can_trade:
		return
	var surplus: int = _sell_surplus(town)
	if _sell_amount.max_value != surplus:
		_sell_amount.max_value = surplus
	_sell_amount.tooltip_text = "%d units above the Market reserve" % surplus
	if reset or changed:
		_sell_ratio = int(Game.ask_of(town.id, _sell_res)["ratio"])
		_sell_title.text = _sell_res.capitalize()
		_sell_amount.set_value_no_signal(mini(1, surplus))
	for quick: Button in _sell_quick:
		quick.disabled = surplus == 0
	_refresh_sell_price()
	_sell_submit.disabled = surplus == 0
	var ratio: int = int(Game.market_rate(_sell_res)["ratio"])
	_sell_market.text = "Market rate · %d:1" % ratio if ratio > 0 else "No market rate"


func _sell_surplus(town: Town) -> int:
	var reserve: int = Game.list_reserve(town, _sell_res)
	var keep: float = Bank.surplus_reserve(town, _sell_res) if reserve < 0 else float(reserve)
	return maxi(0, floori(float(town.stock[_sell_res]) - keep))


func _step_sell_price(step: int) -> void:
	_sell_ratio = OrderBook.clamp_ratio(_sell_ratio + step)
	_refresh_sell_price()


func _refresh_sell_price() -> void:
	_sell_price.text = "%d:1" % _sell_ratio
	_sell_price.tooltip_text = "%d %s per gold" % [_sell_ratio, _sell_res]
	_sell_minus.disabled = _sell_ratio <= OrderBook.ratio_min()
	_sell_plus.disabled = _sell_ratio >= OrderBook.ratio_max()


func _quick_sell_amount(share: float) -> void:
	var town: Town = Game.player_town()
	if town == null or town.level("market") < 1:
		return
	_refresh_sell_pop()
	var surplus: int = _sell_surplus(town)
	_sell_amount.value = mini(surplus, maxi(1, floori(surplus * share)))


func _sell_selected_amount() -> void:
	var town: Town = Game.player_town()
	if town == null or town.level("market") < 1 or not Game.campaign.allows("market"):
		return
	if _sell_amount.get_line_edit().has_focus():
		_sell_amount.apply()
	var amount: int = mini(int(_sell_amount.value), _sell_surplus(town))
	if amount < 1:
		_refresh_sell_pop()
		return
	var reserve: int = floori(float(town.stock[_sell_res])) - amount
	# List surplus applies its own suggested price and reserve. Set the
	# player's chosen terms last so exactly the selected amount is available.
	if Game.list_surplus(town.id, _sell_res) > 0:
		Game.set_ask(town.id, _sell_res, _sell_ratio, reserve)
		close_popovers()


func _build_sell_pop() -> void:
	_sell_pop = PanelContainer.new()
	_sell_pop.name = "SellPopover"
	_sell_pop.custom_minimum_size.x = SELL_WIDTH
	_sell_pop.hide()
	var sb := UiTheme.panel_box()
	sb.set_content_margin_all(10)
	_sell_pop.add_theme_stylebox_override("panel", sb)
	_popover_host.add_child(_sell_pop)
	_sell_gate = Label.new()
	_sell_gate.text = "Build a Market to trade"
	_sell_gate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sell_pop.add_child(_sell_gate)
	_sell_controls = VBoxContainer.new()
	_sell_controls.name = "SellControls"
	_sell_controls.add_theme_constant_override("separation", 6)
	_sell_pop.add_child(_sell_controls)
	_sell_title = Label.new()
	_sell_title.theme_type_variation = "Heading"
	_sell_title.add_theme_font_size_override("font_size", 15)
	_sell_controls.add_child(_sell_title)
	var price_row := HBoxContainer.new()
	_sell_controls.add_child(price_row)
	_sell_minus = _text_button(price_row, "LowerSellRatio", "−", "One fewer unit per gold")
	_sell_minus.pressed.connect(_step_sell_price.bind(-1))
	_sell_price = Label.new()
	_sell_price.name = "SellPrice"
	_sell_price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sell_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sell_price.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
	_sell_price.mouse_filter = Control.MOUSE_FILTER_PASS
	price_row.add_child(_sell_price)
	_sell_plus = _text_button(price_row, "RaiseSellRatio", "+", "One more unit per gold")
	_sell_plus.pressed.connect(_step_sell_price.bind(1))
	_sell_market = Label.new()
	_sell_market.name = "MarketRate"
	_sell_market.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sell_market.add_theme_font_size_override("font_size", 11)
	_sell_market.add_theme_color_override("font_color", UiTheme.MUTED)
	_sell_controls.add_child(_sell_market)
	var amount_row := HBoxContainer.new()
	_sell_controls.add_child(amount_row)
	var amount_label := Label.new()
	amount_label.text = "Amount"
	amount_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	amount_row.add_child(amount_label)
	_sell_amount = SpinBox.new()
	_sell_amount.name = "SellAmount"
	_sell_amount.step = 1
	_sell_amount.custom_minimum_size.x = 94
	amount_row.add_child(_sell_amount)
	var quick_row := HBoxContainer.new()
	_sell_controls.add_child(quick_row)
	var labels: Array[String] = ["25%", "50%", "All surplus"]
	var shares: Array[float] = [0.25, 0.5, 1.0]
	for i: int in labels.size():
		var quick: Button = _text_button(quick_row, "QuickSell%d" % roundi(shares[i] * 100), labels[i], "")
		quick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quick.add_theme_font_size_override("font_size", 11)
		quick.pressed.connect(_quick_sell_amount.bind(shares[i]))
		_sell_quick.append(quick)
	_sell_submit = _text_button(_sell_controls, "Sell", "Sell", "List this amount on the Market")
	_sell_submit.theme_type_variation = "GoldButton"
	_sell_submit.pressed.connect(_sell_selected_amount)


## Opens the Gold buy popover.
func _open_buy(pinned: bool = false) -> void:
	if _buy_pop == null or not Game.campaign.allows("market"):
		return
	_refresh_buy_pop()
	_present_popover(_buy_pop, _chip_cells.get("gold") as Control, 430.0, pinned)


func _build_buy_pop() -> void:
	_buy_pop = PanelContainer.new()
	_buy_pop.name = "BuyPopover"
	_buy_pop.custom_minimum_size.x = 430.0
	_buy_pop.z_index = 50
	_buy_pop.visible = false
	var sb := UiTheme.panel_box()
	sb.set_content_margin_all(10)
	_buy_pop.add_theme_stylebox_override("panel", sb)
	_popover_host.add_child(_buy_pop)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_buy_pop.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := Label.new()
	title.text = "Buy resources"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 15)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.name = "CloseBuy"
	UiTheme.set_button_icon(close, "close", 12)
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(24, 22)
	close.pressed.connect(close_popovers)
	head.add_child(close)
	for r: String in SHOWN:
		var row := VBoxContainer.new()
		row.name = "BuyRow_" + r
		row.add_theme_constant_override("separation", 1)
		col.add_child(row)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 4)
		row.add_child(top)
		top.add_child(_chip_icon(r))
		var name_label := Label.new()
		name_label.text = r.capitalize()
		name_label.add_theme_font_size_override("font_size", 12)
		name_label.custom_minimum_size.x = 52
		top.add_child(name_label)
		var rate_label := Label.new()
		rate_label.name = "Rate_" + r
		rate_label.add_theme_font_size_override("font_size", 10)
		rate_label.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.72))
		rate_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rate_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		top.add_child(rate_label)
		# One-click buy from the cheapest standing ask (shows its ratio).
		var market := Button.new()
		market.name = "BuyAtMarket_" + r
		market.text = "Buy at market"
		market.focus_mode = Control.FOCUS_NONE
		market.theme_type_variation = "BarButton"
		market.custom_minimum_size = Vector2(118, 22)
		market.add_theme_font_size_override("font_size", 9)
		market.tooltip_text = "Buy the amount above from the cheapest current ask"
		market.pressed.connect(_buy_at_market.bind(r))
		top.add_child(market)
		var controls := HBoxContainer.new()
		controls.add_theme_constant_override("separation", 3)
		row.add_child(controls)
		var spin := SpinBox.new()
		spin.name = "Amount_" + r
		spin.min_value = 1
		spin.max_value = 100000
		spin.step = 1
		spin.value = 1
		spin.custom_minimum_size = Vector2(70, 24)
		controls.add_child(spin)
		for amount: int in [1, 5, 10, 25]:
			var q := Button.new()
			q.name = "Quick_%s_%d" % [r, amount]
			q.text = str(amount)
			q.focus_mode = Control.FOCUS_NONE
			q.theme_type_variation = "BarButton"
			q.custom_minimum_size = Vector2(28, 22)
			q.add_theme_font_size_override("font_size", 9)
			q.pressed.connect(func() -> void: spin.value = float(amount))
			controls.add_child(q)
		var bid_label := Label.new()
		bid_label.text = "Bid"
		bid_label.add_theme_font_size_override("font_size", 10)
		bid_label.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.65))
		controls.add_child(bid_label)
		var slider := HSlider.new()
		slider.name = "Bid_" + r
		slider.min_value = 1
		slider.max_value = 5
		slider.step = 1
		slider.value = 3
		slider.custom_minimum_size = Vector2(80, 20)
		slider.tooltip_text = "Bid: accept sellers at K units for 1g or better"
		controls.add_child(slider)
		var any := CheckBox.new()
		any.name = "Any_" + r
		any.text = "Any"
		any.focus_mode = Control.FOCUS_NONE
		any.add_theme_font_size_override("font_size", 9)
		any.tooltip_text = "Any price: allows the Bank's 1.5g/unit fallback"
		any.toggled.connect(func(on: bool) -> void: slider.editable = not on)
		controls.add_child(any)
		var buy := Button.new()
		buy.name = "Buy_" + r
		buy.text = "Buy"
		buy.focus_mode = Control.FOCUS_NONE
		buy.theme_type_variation = "BarButton"
		buy.custom_minimum_size = Vector2(44, 24)
		buy.pressed.connect(_buy_resource.bind(r))
		controls.add_child(buy)
		_buy_rows[r] = {"rate": rate_label, "amount": spin, "bid": slider, "any": any,
			"market": market, "buy_market": market, "at_market": market}
	_buy_status = Label.new()
	_buy_status.name = "BuyStatus"
	_buy_status.add_theme_font_size_override("font_size", 10)
	_buy_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_buy_status)


func _refresh_buy_pop() -> void:
	if _buy_pop == null:
		return
	for r: String in _buy_rows:
		var row: Dictionary = _buy_rows[r]
		var rate: Dictionary = Game.market_rate(r)
		var market: Button = row["market"]
		if int(rate["ratio"]) > 0:
			(row["rate"] as Label).text = "%d:1 · %s · %d available" % [
				int(rate["ratio"]), String(rate["seller_name"]), int(rate["available"])]
			market.disabled = false
			market.text = "Buy at market %d:1" % int(rate["ratio"])
			market.tooltip_text = "Buy the amount above from %s at %d:1 (%d available)" % [
				String(rate["seller_name"]), int(rate["ratio"]), int(rate["available"])]
		else:
			(row["rate"] as Label).text = "no asks · Bank %.1fg/unit" % Bank.fallback_sell_gold_per_unit()
			market.disabled = true
			market.text = "Buy at market"
			market.tooltip_text = "No standing ask with stock; use Bid with Any price for the Bank fallback"


func _buy_resource(resource: String) -> void:
	if not _buy_rows.has(resource):
		return
	var row: Dictionary = _buy_rows[resource]
	var amount: float = (row["amount"] as SpinBox).value
	var any: bool = (row["any"] as CheckBox).button_pressed
	var bid: int = 0 if any else int((row["bid"] as HSlider).value)
	_run_buy(resource, amount, bid)


## One-click purchase from the cheapest current ask (its ratio is the bid
## ceiling, so the best ask is always acceptable).
func _buy_at_market(resource: String) -> void:
	if not _buy_rows.has(resource):
		return
	var rate: Dictionary = Game.market_rate(resource)
	var ratio: int = int(rate["ratio"])
	if ratio <= 0:
		_set_buy_status("No %s ask with stock; use Bid with Any price" % resource, false)
		return
	var amount: float = (_buy_rows[resource]["amount"] as SpinBox).value
	_run_buy(resource, amount, ratio)


func _run_buy(resource: String, amount: float, bid: int) -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var result: Dictionary = Game.buy_resource(t.id, resource, amount, bid)
	var bought: int = int(result.get("bought", 0))
	var spent: int = int(result.get("gold_spent", 0))
	if bought > 0:
		_set_buy_status("Bought %d %s for %s" % [bought, resource, Currency.format(spent)], true)
	else:
		_set_buy_status("Nothing bought: no acceptable seller", false)
		Game.log_event("No %s seller at that bid" % resource)
	_refresh_buy_pop()
	refresh()


func _set_buy_status(text: String, success: bool) -> void:
	_buy_status.text = text
	_buy_status.add_theme_color_override("font_color", UiTheme.GREEN if success else UiTheme.RED)


## A left click toggles the popover for this resource.
func _chip_input(event: InputEvent, resource: String) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if resource == "gold":
			if _buy_pop != null and _buy_pop.visible and _pop_pinned:
				close_popovers()
			else:
				_open_buy(true)
		else:
			if _sell_pop != null and _sell_pop.visible and _pop_pinned and _sell_res == resource:
				close_popovers()
			else:
				_open_sell(resource)


## Places a popover under the given chip, clamped to the viewport.
func _place_popover(pop: PanelContainer, anchor: Control, width: float) -> void:
	var minimum: Vector2 = pop.get_combined_minimum_size()
	pop.size = Vector2(maxf(width, minimum.x), minimum.y)
	var vp: Rect2 = get_viewport_rect()
	var x: float = clampf(anchor.get_global_rect().position.x, vp.position.x + 6.0,
		maxf(vp.position.x + 6.0, vp.end.x - pop.size.x - 6.0))
	pop.global_position = Vector2(x, get_global_rect().end.y + 4.0)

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
	row.position = Vector2.ZERO
	if _active_pop != null:
		_place_popover(_active_pop, _pop_anchor, SELL_WIDTH if _active_pop == _sell_pop else 430.0)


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
	_tick_popover_grace(delta)
	_timer += delta
	if _timer >= 0.25:
		_timer = 0.0
		refresh()
		if not Game.campaign.allows("market"):
			close_popovers()
			return
		if _sell_pop.visible:
			_refresh_sell_pop()
		if _buy_pop.visible:
			_refresh_buy_pop()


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
	_sell_grain.disabled = Game.bank_surplus_amount(t.id, "grain") < 1.0
	_refresh_population(t)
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

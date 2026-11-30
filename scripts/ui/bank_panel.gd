extends PanelContainer
## Bank panel (docs/REDESIGN_ECONOMY_SLOTS.md section 13). The Bank is the
## town-centre service unlocked by Market L1. It BUYS wood / stone / iron /
## grain from you at 45% of the market mid and SELLS every one of them back at
## 130% (whole total rounded up), paid in gold. Both directions share the
## Exchange volume cap. The price board shows both prices, your stock and the
## one-click sell / buy buttons; both surplus buttons keep the reserve rule and
## every quick-sell amount yields at least 1g.

var _prices: Dictionary = {}
var _buy_prices: Dictionary = {}
var _stock: Dictionary = {}
var _sell_buttons: Dictionary = {}
var _buy_buttons: Dictionary = {}
var _status: Label
var _surplus: Button
var _grain: Button


func _ready() -> void:
	name = "Bank"
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var outer := VBoxContainer.new()
	outer.name = "BankBody"
	outer.add_theme_constant_override("separation", 8)
	add_child(outer)
	var head := HBoxContainer.new()
	head.name = "Header"
	outer.add_child(head)
	var title := Label.new()
	title.text = "Bank"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 18)
	head.add_child(title)
	var hint := Label.new()
	hint.name = "Hint"
	hint.text = "We buy at 45% of market; we sell at 130% (whole total rounded up). Market L1 unlocks it and the Exchange volume cap applies."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.7))
	head.add_child(hint)
	_grain = Button.new()
	_grain.name = "SellSurplusGrain"
	_grain.text = "Sell surplus grain"
	_grain.theme_type_variation = "GoldButton"
	_grain.custom_minimum_size = Vector2(150, 30)
	_grain.tooltip_text = "Sell grain above the reserve: max(50, 25% of storage), and at least 2 minutes of upkeep"
	_grain.pressed.connect(_sell_surplus_grain)
	head.add_child(_grain)
	_surplus = Button.new()
	_surplus.name = "SellSurplus"
	_surplus.text = "Sell surplus"
	_surplus.custom_minimum_size = Vector2(120, 30)
	_surplus.tooltip_text = "Sell every resource above max(50, 25% of storage), stopping at the Exchange volume cap"
	_surplus.pressed.connect(_sell_surplus)
	head.add_child(_surplus)
	_build_board(outer)
	_status = Label.new()
	_status.name = "BankStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 11)
	outer.add_child(_status)
	Game.resources_changed.connect(func(_id: String) -> void: refresh())
	refresh()


## Price board: one row per resource, with both prices and quick actions.
func _build_board(outer: VBoxContainer) -> void:
	var board := VBoxContainer.new()
	board.name = "PriceBoard"
	board.add_theme_constant_override("separation", 3)
	outer.add_child(board)
	var header := HBoxContainer.new()
	header.name = "BoardHeader"
	header.add_theme_constant_override("separation", 6)
	board.add_child(header)
	_header_label(header, "Resource", 94)
	_header_label(header, "We buy at", 66)
	_header_label(header, "We sell at", 66)
	_header_label(header, "Stock", 52)
	_header_label(header, "Sell", 162)
	_header_label(header, "Buy", 118)
	for r: String in Bank.RESOURCES:
		var row := HBoxContainer.new()
		row.name = "Row_" + r
		row.add_theme_constant_override("separation", 6)
		board.add_child(row)
		var icon := TextureRect.new()
		icon.name = "Icon_" + r
		icon.texture = UiTheme.icon(r)
		icon.custom_minimum_size = Vector2(20, 20)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
		var name_label := Label.new()
		name_label.name = "Resource_" + r
		name_label.text = r.capitalize()
		name_label.custom_minimum_size = Vector2(68, 0)
		row.add_child(name_label)
		var sell_price := Label.new()
		sell_price.name = "Price_" + r
		sell_price.custom_minimum_size = Vector2(66, 0)
		sell_price.add_theme_color_override("font_color", UiTheme.GOLD)
		sell_price.tooltip_text = "We buy at: 45%% of the market mid per %s, floored" % r
		row.add_child(sell_price)
		_prices[r] = sell_price
		var buy_price := Label.new()
		buy_price.name = "BuyPrice_" + r
		buy_price.custom_minimum_size = Vector2(66, 0)
		buy_price.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.9))
		buy_price.tooltip_text = "We sell at: 130%% of the market mid per %s, rounded up" % r
		row.add_child(buy_price)
		_buy_prices[r] = buy_price
		var stock := Label.new()
		stock.name = "Stock_" + r
		stock.custom_minimum_size = Vector2(52, 0)
		stock.add_theme_font_size_override("font_size", 11)
		stock.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.75))
		row.add_child(stock)
		_stock[r] = stock
		var sell_group := HBoxContainer.new()
		sell_group.name = "SellButtons_" + r
		sell_group.add_theme_constant_override("separation", 2)
		row.add_child(sell_group)
		var sell_row: Array[Button] = []
		for amount: int in [5, 10, 25, -1, -2]:
			var b := Button.new()
			b.name = "Sell_%s_%s" % [r, "all" if amount == -2 else ("max" if amount < 0 else str(amount))]
			b.text = "All" if amount == -2 else ("Max" if amount < 0 else str(amount))
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(30, 26)
			b.tooltip_text = "Sell %s %s to the Bank" % ["everything of" if amount == -2 else ("as much as the volume cap allows of" if amount < 0 else str(amount)), r]
			b.pressed.connect(_sell.bind(r, amount))
			sell_group.add_child(b)
			sell_row.append(b)
		_sell_buttons[r] = sell_row
		var buy_group := HBoxContainer.new()
		buy_group.name = "BuyButtons_" + r
		buy_group.add_theme_constant_override("separation", 2)
		row.add_child(buy_group)
		var buy_row: Array[Button] = []
		for amount: int in [1, 5, 10]:
			var b := Button.new()
			b.name = "Buy_%s_%d" % [r, amount]
			b.text = str(amount)
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(34, 26)
			b.tooltip_text = "Buy %d %s from the Bank at 130%% of market" % [amount, r]
			b.pressed.connect(_buy.bind(r, amount))
			buy_group.add_child(b)
			buy_row.append(b)
		_buy_buttons[r] = buy_row


func _header_label(parent: Control, text: String, width: float) -> void:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(width, 0)
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.6))
	parent.add_child(l)


func _process(_delta: float) -> void:
	if visible:
		refresh()


func _sell(resource: String, amount: int) -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var count: float = float(amount) if amount > 0 else Game.bank_max_sell(t.id, resource)
	if amount == -2:
		count = float(t.stock.get(resource, 0.0))
	if count < 1.0:
		_status.text = "Nothing to sell"
		return
	var reason: String = Game.bank_block_reason(t.id, resource, count)
	if reason == "" and Game.bank_sell(t.id, resource, count):
		_status.text = "Sold %d %s for %s" % [int(count), resource, Currency.format(Game.bank_gain(t.id, resource, count))]
	else:
		_status.text = reason if reason != "" else "Not sold"
	refresh()


func _buy(resource: String, amount: int) -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var units: float = minf(float(amount), Game.bank_max_buy(t.id, resource))
	if units < 1.0:
		_status.text = Game.bank_buy_block_reason(t.id, resource, float(amount))
		if _status.text == "":
			_status.text = "Can't buy that now"
		return
	var cost: int = Bank.buy_cost(resource, units)
	var reason: String = Game.bank_buy_block_reason(t.id, resource, units)
	if reason == "" and Game.bank_buy(t.id, resource, units):
		_status.text = "Bought %d %s for %s" % [int(units), resource, Currency.format(cost)]
	else:
		_status.text = reason if reason != "" else "Not bought"
	refresh()


func _sell_surplus() -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var sold: int = Game.bank_sell_surplus_units(t.id)
	if sold > 0:
		_status.text = "Sold %d surplus units to the Bank" % sold
	else:
		_status.text = "Nothing above the reserve to sell"
	refresh()


func _sell_surplus_grain() -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var sold: int = Game.bank_sell_surplus_grain_units(t.id)
	if sold > 0:
		_status.text = "Sold %d surplus grain to the Bank" % sold
	else:
		_status.text = "Nothing above the grain reserve to sell"
	refresh()


func refresh() -> void:
	var t: Town = Game.player_town()
	var level: int = t.level("market") if t != null else 0
	var any_surplus: bool = false
	var grain_surplus: bool = false
	for r: String in Bank.RESOURCES:
		var have: float = float(t.stock.get(r, 0.0)) if t != null else 0.0
		(_stock[r] as Label).text = "%d" % int(have)
		if level >= 1:
			(_prices[r] as Label).text = Currency.format_price(Game.bank_sell_price(r))
			(_buy_prices[r] as Label).text = Currency.format_price(Game.bank_buy_price(r))
		else:
			(_prices[r] as Label).text = "-"
			(_buy_prices[r] as Label).text = "-"
		var max_now: float = Game.bank_max_sell(t.id, r) if t != null else 0.0
		var max_buy: float = Game.bank_max_buy(t.id, r) if t != null else 0.0
		var sell_buttons: Array = _sell_buttons[r]
		var amounts: Array[int] = [5, 10, 25]
		for i: int in sell_buttons.size():
			var b: Button = sell_buttons[i]
			var amount: float = float(amounts[i]) if i < amounts.size() else (have if i == 4 else max_now)
			var yields: bool = t != null and Game.bank_gain(t.id, r, amount) >= 1
			if i == 4:
				b.disabled = level < 1 or have < 1.0 or not yields
			elif i == 3:
				b.disabled = level < 1 or max_now < 1.0 or not yields
			else:
				b.disabled = level < 1 or have < amount or not yields
		for b: Button in _buy_buttons[r]:
			b.disabled = level < 1 or max_buy < 1.0
		if t != null and Game.bank_surplus_amount(t.id, r) >= 1.0:
			any_surplus = true
			if r == "grain":
				grain_surplus = true
	_grain.disabled = level < 1 or not grain_surplus
	_surplus.disabled = level < 1 or not any_surplus
	if level < 1:
		_status.text = "Build a Market to unlock the Bank"

extends PanelContainer
## Minimal Bank panel (docs/REDESIGN_ECONOMY_SLOTS.md section 13). The Bank is
## the town-centre service unlocked by Market L1 and is the Exchange's cheap
## BUY side: 45% of the market mid per resource, paid in silver/gold. It also
## offers one-click Sell surplus / Sell all per resource. Kept deliberately
## plain; the coin-stack art pass owns the visual polish.

var _prices: Dictionary = {}
var _stock: Dictionary = {}
var _buttons: Dictionary = {}
var _status: Label
var _surplus: Button


func _ready() -> void:
	name = "Bank"
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var outer := VBoxContainer.new()
	outer.name = "BankBody"
	outer.add_theme_constant_override("separation", 8)
	add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	var title := Label.new()
	title.text = "Bank"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 18)
	head.add_child(title)
	var hint := Label.new()
	hint.text = "Buys resources at 45% of the market price in silver/gold. Market L1 unlocks it; the Exchange volume cap applies."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.7))
	head.add_child(hint)
	_surplus = Button.new()
	_surplus.name = "SellSurplus"
	_surplus.text = "Sell surplus"
	_surplus.custom_minimum_size = Vector2(120, 30)
	_surplus.tooltip_text = "Sell every resource above max(50, 25% of storage) to the Bank"
	_surplus.pressed.connect(_sell_surplus)
	head.add_child(_surplus)
	var grid := GridContainer.new()
	grid.name = "BankGrid"
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	outer.add_child(grid)
	for r: String in Bank.RESOURCES:
		var name_label := Label.new()
		name_label.name = "Resource_" + r
		name_label.text = r.capitalize()
		name_label.custom_minimum_size = Vector2(70, 0)
		grid.add_child(name_label)
		var stock := Label.new()
		stock.name = "Stock_" + r
		stock.custom_minimum_size = Vector2(70, 0)
		stock.add_theme_font_size_override("font_size", 11)
		stock.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.75))
		grid.add_child(stock)
		_stock[r] = stock
		var price := Label.new()
		price.name = "Price_" + r
		price.custom_minimum_size = Vector2(60, 0)
		price.add_theme_color_override("font_color", UiTheme.GOLD)
		price.tooltip_text = "Whole silver the Bank pays per %s (45%% of market)" % r
		grid.add_child(price)
		_prices[r] = price
		var row: Array[Button] = []
		for amount: int in [1, 5, 10, -1, -2]:
			var b := Button.new()
			b.name = "Sell_%s_%s" % [r, "all" if amount == -2 else ("max" if amount < 0 else str(amount))]
			b.text = "All" if amount == -2 else ("Max" if amount < 0 else str(amount))
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(42, 28)
			b.tooltip_text = "Sell %s %s to the Bank" % ["everything of" if amount == -2 else ("as much as the volume cap allows of" if amount < 0 else str(amount)), r]
			b.pressed.connect(_sell.bind(r, amount))
			grid.add_child(b)
			row.append(b)
		_buttons[r] = row
	_status = Label.new()
	_status.name = "BankStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 11)
	outer.add_child(_status)
	Game.resources_changed.connect(func(_id: String) -> void: refresh())
	refresh()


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


func refresh() -> void:
	var t: Town = Game.player_town()
	var level: int = t.level("market") if t != null else 0
	var any_surplus: bool = false
	for r: String in Bank.RESOURCES:
		var have: float = float(t.stock.get(r, 0.0)) if t != null else 0.0
		(_stock[r] as Label).text = "%d" % int(have)
		var price: int = Bank.price(r, maxi(level, 1))
		(_prices[r] as Label).text = Currency.format(price) if level >= 1 else "-"
		var max_now: float = Game.bank_max_sell(t.id, r) if t != null else 0.0
		var buttons: Array = _buttons[r]
		for i: int in buttons.size():
			var b: Button = buttons[i]
			if i == 4:
				b.disabled = level < 1 or have < 1.0
			else:
				b.disabled = level < 1 or have < 1.0 or max_now < 1.0
		if t != null and Game.bank_surplus_amount(t.id, r) >= 1.0:
			any_surplus = true
	_surplus.disabled = level < 1 or not any_surplus
	if level < 1:
		_status.text = "Build a Market to unlock the Bank"

extends PanelContainer
## Bank fallback panel (docs/REDESIGN_ECONOMY_SLOTS.md section 16 D).
## The order book is the good market; the Bank is the always-open backstop.
## It buys any produced resource at 1g per 8 units (floored) and never sells
## except through the buy popover's "Any price" fallback. One-click Sell
## surplus / Sell surplus grain and List surplus live here.

var _stock: Dictionary = {}
var _reserve: Dictionary = {}
var _value: Dictionary = {}
var _sell_buttons: Dictionary = {}
var _list_buttons: Dictionary = {}
var _status: Label
var _surplus: Button
var _grain: Button
var _list_all: Button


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
	hint.text = "Fallback only: we buy at 1g per 8 units (floored), always open, no Market needed. Sell asks on the order book pay more."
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
	_grain.tooltip_text = "Sell grain above the reserve through the Bank fallback"
	_grain.pressed.connect(_sell_surplus_grain)
	head.add_child(_grain)
	_surplus = Button.new()
	_surplus.name = "SellSurplus"
	_surplus.text = "Sell surplus"
	_surplus.custom_minimum_size = Vector2(112, 30)
	_surplus.tooltip_text = "Sell every resource above max(50, 25% of storage) through the Bank fallback"
	_surplus.pressed.connect(_sell_surplus)
	head.add_child(_surplus)
	_list_all = Button.new()
	_list_all.name = "ListSurplus"
	_list_all.text = "List surplus"
	_list_all.custom_minimum_size = Vector2(104, 30)
	_list_all.tooltip_text = "Put every surplus resource on the order book without selling it"
	_list_all.pressed.connect(_list_surplus)
	head.add_child(_list_all)
	_build_board(outer)
	_status = Label.new()
	_status.name = "BankStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 11)
	outer.add_child(_status)
	Game.resources_changed.connect(func(_id: String) -> void: refresh())
	refresh()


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
	_header_label(header, "Stock", 52)
	_header_label(header, "Reserve", 60)
	_header_label(header, "Bank pays", 86)
	_header_label(header, "Sell", 160)
	_header_label(header, "Ask", 70)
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
		var stock := Label.new()
		stock.name = "Stock_" + r
		stock.custom_minimum_size = Vector2(52, 0)
		stock.add_theme_font_size_override("font_size", 11)
		stock.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.75))
		row.add_child(stock)
		_stock[r] = stock
		var reserve := Label.new()
		reserve.name = "Reserve_" + r
		reserve.custom_minimum_size = Vector2(60, 0)
		reserve.add_theme_font_size_override("font_size", 11)
		reserve.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.6))
		row.add_child(reserve)
		_reserve[r] = reserve
		var value := Label.new()
		value.name = "Price_" + r
		value.custom_minimum_size = Vector2(86, 0)
		value.add_theme_color_override("font_color", UiTheme.GOLD)
		value.tooltip_text = "1g per 8 units, floored"
		row.add_child(value)
		_value[r] = value
		var sell_group := HBoxContainer.new()
		sell_group.name = "SellButtons_" + r
		sell_group.add_theme_constant_override("separation", 2)
		row.add_child(sell_group)
		var sell_row: Array[Button] = []
		for amount: int in [5, 10, 25, -2]:
			var b := Button.new()
			b.name = "Sell_%s_%s" % [r, "all" if amount == -2 else str(amount)]
			b.text = "All" if amount == -2 else str(amount)
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(34, 26)
			b.tooltip_text = "Sell %s %s through the Bank fallback" % ["everything of" if amount == -2 else str(amount), r]
			b.pressed.connect(_sell.bind(r, amount))
			sell_group.add_child(b)
			sell_row.append(b)
		_sell_buttons[r] = sell_row
		var list := Button.new()
		list.name = "List_%s" % r
		list.text = "List"
		list.focus_mode = Control.FOCUS_NONE
		list.custom_minimum_size = Vector2(64, 26)
		list.tooltip_text = "Set this resource's ask from the surplus (does not sell)"
		list.pressed.connect(_list_one.bind(r))
		row.add_child(list)
		_list_buttons[r] = list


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
	if count < 1.0:
		_status.text = "Nothing to sell"
		return
	var reason: String = Game.bank_block_reason(t.id, resource, count)
	if reason == "" and Game.bank_sell(t.id, resource, count):
		_status.text = "Sold %d %s for %s" % [int(count), resource, Currency.format(Game.bank_gain(t.id, resource, count))]
	else:
		_status.text = reason if reason != "" else "Not sold"
	refresh()


func _list_one(resource: String) -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	if Game.list_surplus(t.id, resource) > 0:
		_status.text = "Listed %s surplus on the order book" % resource
	else:
		_status.text = "No %s above the reserve" % resource
	refresh()


func _sell_surplus() -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var sold: int = Game.bank_sell_surplus_units(t.id)
	_status.text = ("Sold %d surplus units to the Bank" % sold) if sold > 0 else "Nothing above the reserve to sell"
	refresh()


func _sell_surplus_grain() -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var sold: int = Game.bank_sell_surplus_grain_units(t.id)
	_status.text = ("Sold %d surplus grain to the Bank" % sold) if sold > 0 else "Nothing above the grain reserve to sell"
	refresh()


func _list_surplus() -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var listed: int = Game.list_surplus(t.id)
	_status.text = ("Listed %d surplus resources on the order book" % listed) if listed > 0 else "Nothing above the reserve to list"
	refresh()


func refresh() -> void:
	var t: Town = Game.player_town()
	var any_surplus: bool = false
	var grain_surplus: bool = false
	for r: String in Bank.RESOURCES:
		var have: float = float(t.stock.get(r, 0.0)) if t != null else 0.0
		(_stock[r] as Label).text = "%d" % int(have)
		var reserve_amount: float = float(OrderBook.default_reserve(t, r)) if t != null else 0.0
		(_reserve[r] as Label).text = "%d" % int(reserve_amount)
		(_value[r] as Label).text = "1g / %d" % Bank.fallback_buy_ratio()
		var surplus: float = Game.bank_surplus_amount(t.id, r) if t != null else 0.0
		var sell_buttons: Array = _sell_buttons[r]
		var amounts: Array[int] = [5, 10, 25]
		for i: int in sell_buttons.size():
			var b: Button = sell_buttons[i]
			var amount: float = float(amounts[i]) if i < amounts.size() else have
			b.disabled = t == null or amount < 1.0 or have < amount
		(_list_buttons[r] as Button).disabled = t == null or surplus < 1.0
		if surplus >= 1.0:
			any_surplus = true
			if r == "grain":
				grain_surplus = true
	_grain.disabled = t == null or not grain_surplus
	_surplus.disabled = t == null or not any_surplus
	_list_all.disabled = t == null or not any_surplus
	if _status.text == "":
		_status.text = "Bank fallback: 1g per 8 units, floored. Selling is always possible."

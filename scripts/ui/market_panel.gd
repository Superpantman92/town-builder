class_name MarketPanel
extends PanelContainer
## Issue #232: the one Market screen. One row per resource: what you have,
## the Sell and Buy price for 10, and [Sell 10] [Buy 10]. Nothing scrolls;
## bank / board / lord-offer details stay hidden in the sim (MarketDesk).

var rows: Dictionary = {}
var status: Label


func _ready() -> void:
	name = "Market"
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var outer := VBoxContainer.new()
	outer.name = "MarketBody"
	outer.add_theme_constant_override("separation", 8)
	add_child(outer)
	var grid := GridContainer.new()
	grid.name = "Rows"
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	outer.add_child(grid)
	for text: String in ["", "You have", "Sell 10", "Buy 10", "", ""]:
		var h := Label.new()
		h.text = text
		h.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.7))
		grid.add_child(h)
	for r: String in MarketDesk.RESOURCES:
		var name_box := HBoxContainer.new()
		var icon := TextureRect.new()
		icon.texture = UiTheme.icon(r)
		icon.custom_minimum_size = Vector2(20, 20)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		name_box.add_child(icon)
		var label := Label.new()
		label.text = r.capitalize()
		label.custom_minimum_size = Vector2(70, 0)
		name_box.add_child(label)
		grid.add_child(name_box)
		var have := Label.new()
		have.name = "Have_" + r
		grid.add_child(have)
		var sell_price := Label.new()
		sell_price.name = "SellPrice_" + r
		grid.add_child(sell_price)
		var buy_price := Label.new()
		buy_price.name = "BuyPrice_" + r
		grid.add_child(buy_price)
		var sell := Button.new()
		sell.name = "Sell_" + r
		sell.text = "Sell %d" % MarketDesk.lot()
		sell.custom_minimum_size = Vector2(90, 30)
		sell.pressed.connect(sell_lot.bind(r))
		grid.add_child(sell)
		var buy := Button.new()
		buy.name = "Buy_" + r
		buy.text = "Buy %d" % MarketDesk.lot()
		buy.theme_type_variation = "GoldButton"
		buy.custom_minimum_size = Vector2(90, 30)
		buy.pressed.connect(buy_lot.bind(r))
		grid.add_child(buy)
		rows[r] = {"have": have, "sell_price": sell_price, "buy_price": buy_price, "sell": sell, "buy": buy}
	status = Label.new()
	status.name = "MarketStatus"
	status.add_theme_font_size_override("font_size", 12)
	status.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.8))
	outer.add_child(status)
	Game.resources_changed.connect(_on_resources_changed)
	refresh()


func _on_resources_changed(_id: String) -> void:
	if is_visible_in_tree():
		refresh()


func refresh() -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var n: float = float(MarketDesk.lot())
	for r: String in rows:
		var row: Dictionary = rows[r]
		(row["have"] as Label).text = str(int(floorf(float(t.stock.get(r, 0.0)))))
		(row["sell_price"] as Label).text = Currency.format(MarketDesk.sell_gold(r, n))
		var cost: int = MarketDesk.buy_cost(t.id, r, n)
		(row["buy_price"] as Label).text = Currency.format(cost) if cost >= 0 else "-"
		var sell_why: String = MarketDesk.sell_block_reason(t, r)
		var buy_why: String = MarketDesk.buy_block_reason(t, r)
		(row["sell"] as Button).disabled = sell_why != ""
		(row["sell"] as Button).tooltip_text = sell_why
		(row["buy"] as Button).disabled = buy_why != ""
		(row["buy"] as Button).tooltip_text = buy_why
	if status.text == "":
		status.text = MarketDesk.EXPLAIN[1]


func sell_lot(resource: String) -> int:
	var gold: int = Game.market_sell(Game.player_town_id(), resource)
	if gold > 0:
		status.text = "Sold %d %s for %s." % [MarketDesk.lot(), resource, Currency.format(gold)]
	refresh()
	return gold


func buy_lot(resource: String) -> int:
	var got: Dictionary = Game.market_buy(Game.player_town_id(), resource)
	var units: int = int(got.get("bought", 0))
	if units > 0:
		var cart: bool = false
		for f: Dictionary in got.get("fills", []):
			cart = cart or not bool(f.get("bank", false))
		status.text = "Bought %d %s for %s%s." % [units, resource, Currency.format(int(got.get("gold_spent", 0))),
			" - on a cart to your town" if cart else ""]
	refresh()
	return units

extends PanelContainer
## Diplomacy panel: each rival with relation bar, alliance status and
## Gift / Propose / Break; the trade board, Market swaps and the Exchange.

signal place_trade_requested

const RIVALS: Array[String] = ["baron", "warlord", "merchant"]
const RES: Array[String] = ["wood", "stone", "iron", "grain"]

var _rows: Dictionary = {}
var _offer_to: OptionButton
var _give: OptionButton
var _want: OptionButton
var _give_amt: SpinBox
var _want_amt: SpinBox
var _swap_give: OptionButton
var _swap_want: OptionButton
var _swap_amt: SpinBox
var _ex_res: OptionButton
var _ex_amt: SpinBox
var _ex_info: Label
var _board_info: Label
var _status: Label
## "diplomacy", "trade" or "all".
var section: String = "all"
var relations_box: VBoxContainer
var trade_box: VBoxContainer


func _ready() -> void:
	name = "DiplomacyPanel"
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var outer := VBoxContainer.new()
	add_child(outer)
	relations_box = VBoxContainer.new()
	relations_box.name = "Relations"
	outer.add_child(relations_box)
	trade_box = VBoxContainer.new()
	trade_box.name = "TradeBox"
	outer.add_child(trade_box)
	relations_box.visible = section != "trade"
	trade_box.visible = section != "diplomacy"
	var col: VBoxContainer = relations_box
	for o: String in RIVALS:
		var row := HBoxContainer.new()
		col.add_child(row)
		var n := Label.new()
		n.text = Game.owner_name(o)
		n.custom_minimum_size = Vector2(110, 0)
		row.add_child(n)
		var bar := ProgressBar.new()
		bar.min_value = -100
		bar.max_value = 100
		bar.custom_minimum_size = Vector2(110, 18)
		bar.show_percentage = false
		bar.tooltip_text = "Relation -100..+100; alliances need +30"
		row.add_child(bar)
		var st := Label.new()
		st.custom_minimum_size = Vector2(90, 0)
		row.add_child(st)
		var gift := _btn(row, "Gift", "Gift 10 of your most plentiful resource (+2 relation)", func() -> void: _gift(o))
		var prop := _btn(row, "Propose", "Propose an alliance (accepted at relation >= +30)", func() -> void: _say(Game.propose_alliance(Game.PLAYER_TOWN, o), "Alliance accepted", "Alliance declined"))
		var brk := _btn(row, "Break", "Break the alliance", func() -> void: Game.break_alliance(Game.PLAYER_TOWN, o))
		_rows[o] = {"bar": bar, "status": st, "gift": gift, "propose": prop, "break": brk}
	col = trade_box
	var board := HBoxContainer.new()
	col.add_child(board)
	var board_title := _lbl("Trade board")
	board_title.theme_type_variation = "Heading"
	board_title.add_theme_font_size_override("font_size", 15)
	board.add_child(board_title)
	_board_info = _lbl("")
	_board_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_info.add_theme_font_size_override("font_size", 11)
	_board_info.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.7))
	board.add_child(_board_info)
	_btn(board, "Place Trade", "Open the Place Trade panel (K). Needs a Market; the give side is escrowed.", func() -> void:
		place_trade_requested.emit())
	var offer := HBoxContainer.new()
	col.add_child(offer)
	offer.add_child(_lbl("Offer to"))
	_offer_to = _options(offer, RIVALS)
	_give_amt = _spin(offer, 20)
	_give = _options(offer, RES)
	offer.add_child(_lbl("for"))
	_want_amt = _spin(offer, 10)
	_want = _options(offer, RES)
	_want.select(2)
	_btn(offer, "Post", "Send a direct offer with your merchants (Market needed)", _post_offer, true)
	var swap := HBoxContainer.new()
	col.add_child(swap)
	swap.add_child(_lbl("Market swap"))
	_swap_amt = _spin(swap, 30)
	_swap_give = _options(swap, RES)
	swap.add_child(_lbl("->"))
	_swap_want = _options(swap, RES)
	_swap_want.select(2)
	_btn(swap, "Swap", "Fixed swap 3:1 (2:1 at Market L3)", func() -> bool:
		var g: String = RES[_swap_give.selected]
		var w: String = RES[_swap_want.selected]
		var a: float = _swap_amt.value
		var reason: String = Game.market_swap_block_reason(Game.PLAYER_TOWN, g, w, a)
		return _say(reason == "" and Game.market_swap(Game.PLAYER_TOWN, g, w, a), "Swapped", reason if reason != "" else "Can't swap"), true)
	var ex := HBoxContainer.new()
	col.add_child(ex)
	ex.add_child(_lbl("Exchange"))
	_ex_amt = _spin(ex, 10)
	_ex_res = _options(ex, RES)
	_btn(ex, "Buy", "Buy from the Bank at 130% of the market price (rounded up)", func() -> bool:
		var r: String = RES[_ex_res.selected]
		var a: float = _ex_amt.value
		var reason: String = Game.exchange_block_reason(Game.PLAYER_TOWN, r, a, true)
		return _say(reason == "" and Game.exchange_trade(Game.PLAYER_TOWN, r, a, true), "Bought", reason if reason != "" else "Can't buy"), true)
	_btn(ex, "Sell", "Sell at the market price in gold (spread falls with Market level)", func() -> void:
		var r: String = RES[_ex_res.selected]
		var a: float = _ex_amt.value
		var reason: String = Game.exchange_block_reason(Game.PLAYER_TOWN, r, a, false)
		_say(reason == "" and Game.exchange_trade(Game.PLAYER_TOWN, r, a, false), "Sold", reason if reason != "" else "Can't sell"))
	_btn(ex, "Bulk Sell", "L3: up to 50 at the mid price, once per 60s", func() -> void:
		var r: String = RES[_ex_res.selected]
		var reason: String = Game.bulk_sell_block_reason(Game.PLAYER_TOWN, r, 50.0)
		_say(reason == "" and Game.bulk_sell(Game.PLAYER_TOWN, r, 50.0), "Bulk sold", reason if reason != "" else "Can't bulk sell"))
	_ex_info = _lbl("")
	col.add_child(_ex_info)
	_status = _lbl("")
	outer.add_child(_status)
	Game.diplomacy_changed.connect(refresh)


func _exit_tree() -> void:
	if Game.diplomacy_changed.is_connected(refresh):
		Game.diplomacy_changed.disconnect(refresh)


func _process(_delta: float) -> void:
	if visible:
		var r: String = RES[maxi(_ex_res.selected, 0)]
		var t: Town = Game.player_town()
		var left: float = t.exchange_volume_left(Game.clock) if t != null else 0.0
		var level: int = Game.trader_level(Game.PLAYER_TOWN)
		var trend: String = ""
		if level >= 2:
			trend = " · trend %+.1f%%/2m" % Game.market.trend(r)
		_ex_info.text = "%s: market %s%s · buy %s / sell %s each · Exchange %d/%d units left" % [r.capitalize(),
			Game.market.price_text(r), trend,
			Currency.format(Game.exchange.buy_cost(r, 1.0, level)),
			Currency.format(Game.exchange.sell_gain(r, 1.0, level)),
			int(left), Market.exchange_volume_per_min(level)]


## Trade with a rival from its town card: preselects it as the partner.
func set_partner(owner: String) -> void:
	var i: int = RIVALS.find(owner)
	if i >= 0:
		_offer_to.select(i)


func refresh() -> void:
	if _board_info != null:
		var level: int = Game.trader_level(Game.PLAYER_TOWN)
		if level < 1:
			_board_info.text = "Build a Market to trade"
		else:
			_board_info.text = "Trader L%d · max %d · %d offers · %d live" % [
				level, TradeBoard.max_offer(level), TradeBoard.max_offers_per_owner(level), Game.trade_offers.size()]
	for o: String in _rows:
		var row: Dictionary = _rows[o]
		var rel: int = Game.diplomacy.relation(Game.PLAYER_TOWN, o)
		(row["bar"] as ProgressBar).value = rel
		var allied: bool = Game.diplomacy.allied(Game.PLAYER_TOWN, o)
		(row["status"] as Label).text = "%+d %s" % [rel, "Allied" if allied else ""]
		(row["propose"] as Button).disabled = Game.alliance_block_reason(Game.PLAYER_TOWN, o) != ""
		(row["propose"] as Button).tooltip_text = Game.alliance_block_reason(Game.PLAYER_TOWN, o) if (row["propose"] as Button).disabled else "Propose an alliance"
		(row["break"] as Button).disabled = not allied


func _gift(o: String) -> void:
	var t: Town = Game.player_town()
	var best: String = "wood"
	for r: String in RES:
		if float(t.stock[r]) > float(t.stock[best]):
			best = r
	_say(Game.gift(Game.PLAYER_TOWN, o, best, 10.0), "Gifted 10 %s" % best, "Not enough to gift")


func _post_offer() -> bool:
	var target: String = RIVALS[_offer_to.selected]
	var to_town: Town = Game._first_town_of(target)
	if to_town == null:
		return _say(false, "", "No such town")
	var reason: String = Game.trade_block_reason(Game.PLAYER_TOWN, _give_amt.value)
	if reason != "":
		return _say(false, "", reason)
	return _say(Game.propose_trade(Game.PLAYER_TOWN, to_town.id, RES[_give.selected], _give_amt.value, RES[_want.selected], _want_amt.value), "Offer accepted", "Offer declined")


func _say(ok: bool, yes: String, no: String) -> bool:
	_status.text = yes if ok else no
	refresh()
	return ok


func _lbl(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


func _btn(parent: Control, text: String, tip: String, cb: Callable, purchase: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	if purchase:
		PurchaseFeedback.bind(b, cb)
	else:
		b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _options(parent: Control, items: Array[String]) -> OptionButton:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	for i: String in items:
		ob.add_item(Game.owner_name(i) if RIVALS.has(i) else i.capitalize())
	parent.add_child(ob)
	return ob


func _spin(parent: Control, v: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = 0
	s.max_value = 500
	s.step = 1
	s.value = v
	parent.add_child(s)
	return s

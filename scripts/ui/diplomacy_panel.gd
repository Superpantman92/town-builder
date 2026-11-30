extends PanelContainer
## Diplomacy panel: each rival with relation bar, alliance status and
## Gift / Propose / Break; the trade board, Quick Swap and order-book prices.

signal place_trade_requested

const RIVALS: Array[String] = ["baron", "warlord", "merchant"]
const RES: Array[String] = ["wood", "stone", "iron", "grain"]
## Issue #173 treaty picker: [label, kind, tribute payer ("from" = you)].
const DEALS: Array = [["Non-aggression pact", "pact", ""], ["Alliance", "alliance", ""],
	["Offer tribute", "tribute", "from"], ["Demand tribute", "tribute", "to"], ["Trade deal", "trade_deal", ""],
	["Joint attack on", "joint_attack", ""], ["Ceasefire", "ceasefire", ""]]

var _rows: Dictionary = {}
var _lords: Array[String] = []
var _rivals: Array[String] = []
var _offer_to: OptionButton
var _give: OptionButton
var _want: OptionButton
var _give_amt: SpinBox
var _want_amt: SpinBox
var _swap_give: OptionButton
var _swap_want: OptionButton
var _swap_amt: SpinBox
var _rate_info: Label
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
	var lords_on_map: Array[String] = Game.lords()
	_rivals = RIVALS.filter(func(owner: String) -> bool: return lords_on_map.has(owner))
	_lords = [Game.PLAYER_TOWN]
	_lords.append_array(_rivals)
	var col: VBoxContainer = relations_box
	for o: String in _rivals:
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
		var trow := HBoxContainer.new()
		trow.name = "Treaty_%s" % o
		col.add_child(trow)
		var deal := OptionButton.new()
		deal.focus_mode = Control.FOCUS_NONE
		for d: Array in DEALS:
			deal.add_item(String(d[0]))
		trow.add_child(deal)
		var target := OptionButton.new()
		target.focus_mode = Control.FOCUS_NONE
		target.tooltip_text = "Target of a joint attack"
		for l: String in _lords:
			target.add_item("You" if l == "player" else Game.owner_name(l))
		trow.add_child(target)
		var send := _btn(trow, "Propose deal", "Propose this treaty; the lord judges power, crowns, grudges and trade", func() -> void: _propose_deal(o))
		var tlabel := Label.new()
		tlabel.add_theme_font_size_override("font_size", 11)
		tlabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trow.add_child(tlabel)
		var tbreak := _btn(trow, "Break treaty", "Break your treaty early: OATHBREAKER (-1 crown, big grudge, every lord remembers)", func() -> void: _break_treaty(o))
		deal.item_selected.connect(func(_i: int) -> void: refresh())
		target.item_selected.connect(func(_i: int) -> void: refresh())
		_rows[o] = {"bar": bar, "status": st, "gift": gift, "propose": prop, "break": brk,
			"deal": deal, "target": target, "send": send, "treaties": tlabel, "break_treaty": tbreak}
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
	_offer_to = _options(offer, _rivals)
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
	_rate_info = _lbl("")
	_rate_info.name = "OrderBookRates"
	_rate_info.add_theme_font_size_override("font_size", 11)
	_rate_info.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.75))
	col.add_child(_rate_info)
	_status = _lbl("")
	outer.add_child(_status)
	Game.diplomacy_changed.connect(refresh)
	Game.treaties_changed.connect(refresh)


func _exit_tree() -> void:
	if Game.diplomacy_changed.is_connected(refresh):
		Game.diplomacy_changed.disconnect(refresh)
	if Game.treaties_changed.is_connected(refresh):
		Game.treaties_changed.disconnect(refresh)


## Kind and terms of the deal picked in `o`'s row.
func deal_for(o: String) -> Dictionary:
	var row: Dictionary = _rows[o]
	var d: Array = DEALS[(row["deal"] as OptionButton).selected]
	var kind: String = String(d[1])
	var terms: Dictionary = {}
	if kind == "tribute":
		terms = {"payer": String(d[2]), "gold_per_min": int(Treaties.num("tribute_gold_per_min", 3))}
	elif kind == "joint_attack":
		terms = {"target": _lords[(row["target"] as OptionButton).selected]}
	return {"kind": kind, "terms": terms}


func _propose_deal(o: String) -> void:
	var d: Dictionary = deal_for(o)
	var r: Dictionary = Game.propose_treaty(Game.PLAYER_TOWN, o, String(d["kind"]), d["terms"])
	var text: String = "%s %s: %s" % [Game.owner_name(o), "agrees" if bool(r.get("accepted", false)) else "declines", String(r.get("reason", ""))]
	var c: Dictionary = r.get("counter", {})
	if not c.is_empty():
		text += " (would take %s)" % Treaties.describe(String(c["kind"]), c["terms"], Game.PLAYER_TOWN, o, Game._them_name)
	_say(bool(r.get("accepted", false)), text, text)


func _break_treaty(o: String) -> void:
	var list: Array[Dictionary] = Game.treaties_with(Game.PLAYER_TOWN, o)
	if not list.is_empty():
		Game.break_treaty(Game.PLAYER_TOWN, int(list[0]["id"]))
		_say(true, "Treaty broken. Every lord will remember.", "")


func _process(_delta: float) -> void:
	if visible and _rate_info != null:
		var parts: PackedStringArray = []
		for r: String in RES:
			var rate: Dictionary = Game.market_rate(r)
			if int(rate["ratio"]) > 0:
				parts.append("%s %d:1 (%s)" % [r.capitalize(), int(rate["ratio"]), String(rate["seller_name"])])
			else:
				parts.append("%s no asks" % r.capitalize())
		_rate_info.text = "Order book: " + " · ".join(parts) + " · Bank fallback 1g/8"


## Trade with a rival from its town card: preselects it as the partner.
func set_partner(owner: String) -> void:
	var i: int = _rivals.find(owner)
	if i >= 0:
		_offer_to.select(i)


func refresh() -> void:
	if _board_info != null:
		var level: int = Game.trader_level(Game.PLAYER_TOWN)
		if level < 1:
			_board_info.text = "Build a Market to trade"
		else:
			_board_info.text = "Trader L%d · max %d · %d offers · %d live" % [
				level, TradeBoard.max_offer(level), Game.trade_offer_limit(level), Game.trade_offers.size()]
	for o: String in _rows:
		var row: Dictionary = _rows[o]
		var rel: int = Game.diplomacy.relation(Game.PLAYER_TOWN, o)
		(row["bar"] as ProgressBar).value = rel
		var allied: bool = Game.diplomacy.allied(Game.PLAYER_TOWN, o)
		(row["status"] as Label).text = "%+d %s" % [rel, "Allied" if allied else ""]
		(row["propose"] as Button).disabled = Game.alliance_block_reason(Game.PLAYER_TOWN, o) != ""
		(row["propose"] as Button).tooltip_text = Game.alliance_block_reason(Game.PLAYER_TOWN, o) if (row["propose"] as Button).disabled else "Propose an alliance"
		(row["break"] as Button).disabled = not allied
		var d: Dictionary = deal_for(o)
		var t: Dictionary = d["terms"]
		var tribute_terms: Dictionary = Game._resolve_terms(t, Game.PLAYER_TOWN, o) if not t.is_empty() else {}
		var reason: String = Game.treaty_block_reason(Game.PLAYER_TOWN, o, String(d["kind"]), tribute_terms)
		(row["send"] as Button).disabled = reason != ""
		(row["send"] as Button).tooltip_text = reason if reason != "" else "Propose: %s" % Treaties.describe(String(d["kind"]),
			tribute_terms if not tribute_terms.is_empty() else Game.default_terms(String(d["kind"]), Game.PLAYER_TOWN, o), Game.PLAYER_TOWN, o, Game._them_name)
		(row["target"] as OptionButton).visible = String(d["kind"]) == "joint_attack"
		var parts: PackedStringArray = []
		for tr: Dictionary in Game.treaties_with(Game.PLAYER_TOWN, o):
			parts.append("%s %ds" % [Treaties.kind_name(String(tr["kind"])), maxi(0, int(float(tr["until"]) - Game.clock))])
		(row["treaties"] as Label).text = ", ".join(parts)
		(row["break_treaty"] as Button).disabled = parts.is_empty()


func _gift(o: String) -> void:
	var t: Town = Game.player_town()
	var best: String = "wood"
	for r: String in RES:
		if float(t.stock[r]) > float(t.stock[best]):
			best = r
	_say(Game.gift(Game.PLAYER_TOWN, o, best, 10.0), "Gifted 10 %s" % best, "Not enough to gift")


func _post_offer() -> bool:
	var target: String = _rivals[_offer_to.selected]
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
		ob.add_item(Game.owner_name(i) if _rivals.has(i) else i.capitalize())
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

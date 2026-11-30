extends PanelContainer
## Diplomacy panel: each rival with relation bar, alliance status and
## Gift / Propose / Break; the trade board, Quick Swap and order-book prices.

signal place_trade_requested

const RIVALS: Array[String] = ["baron", "warlord", "merchant"]
const RES: Array[String] = ["wood", "stone", "iron", "grain"]
## Issue #173 treaty picker: [label, kind, tribute payer ("from" = you)].
const DEALS: Array = [["Non-aggression pact", "pact", ""], ["Alliance", "alliance", ""],
	["Offer tribute", "tribute", "from"], ["Demand tribute", "tribute", "to"], ["Trade deal", "trade_deal", ""],
	["Joint attack on", "joint_attack", ""], ["Ceasefire", "ceasefire", ""], ["Trade pact", "trade_pact", ""]]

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
var _route_pref: OptionButton
var _escort: SpinBox
var _roads_info: Label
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
		var emb := _btn(trow, "Embargo", "Declare an embargo: no trade with this lord and none of their caravans through your land", func() -> void: _toggle_embargo(o))
		emb.name = "Embargo_%s" % o
		var tbreak := _btn(trow, "Break treaty", "Break your treaty early: OATHBREAKER (-1 crown, big grudge, every lord remembers)", func() -> void: _break_treaty(o))
		deal.item_selected.connect(func(_i: int) -> void: refresh())
		target.item_selected.connect(func(_i: int) -> void: refresh())
		_rows[o] = {"bar": bar, "status": st, "gift": gift, "propose": prop, "break": brk,
			"deal": deal, "target": target, "send": send, "treaties": tlabel, "break_treaty": tbreak, "embargo": emb}
		_build_ops_row(col, o)
		_build_peace_row(col, o)
	_build_vassal_box(col)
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
	# Issue #202: caravan route preference and escort size.
	var roads_row := HBoxContainer.new()
	roads_row.name = "TradeRoads"
	col.add_child(roads_row)
	roads_row.add_child(_lbl("Caravans"))
	_route_pref = _options(roads_row, ["Safest route", "Fastest route"] as Array[String])
	_route_pref.name = "RoutePref"
	_route_pref.tooltip_text = "Safest: main roads, slower. Fastest: forest tracks and passes, ambush-prone"
	_route_pref.select(1 if Game.trade_roads.pref_of(Game.PLAYER_TOWN) == TradeRoads.FAST else 0)
	_route_pref.item_selected.connect(func(i: int) -> void:
		Game.trade_roads.set_pref(Game.PLAYER_TOWN, TradeRoads.FAST if i == 1 else TradeRoads.SAFE)
		refresh())
	roads_row.add_child(_lbl("Escort"))
	_escort = _spin(roads_row, float(Game.trade_roads.escort_of(Game.PLAYER_TOWN)))
	_escort.name = "EscortSize"
	_escort.max_value = TradeRoads.sub("escort", "max_units", 6)
	_escort.tooltip_text = "Soldiers from your garrison that ride with each caravan you buy (deter and beat off ambushes)"
	_escort.value_changed.connect(func(v: float) -> void: Game.trade_roads.set_escort(Game.PLAYER_TOWN, int(v)))
	_roads_info = _lbl("")
	_roads_info.name = "CaravanInfo"
	_roads_info.add_theme_font_size_override("font_size", 11)
	_roads_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roads_row.add_child(_roads_info)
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
	if _roads_info != null:
		var mine: int = 0
		for c: Dictionary in Game.trade_roads.caravans:
			if String(c["owner"]) == Game.PLAYER_TOWN:
				mine += 1
		_roads_info.text = "%d on the road · %d lost to ambush" % [mine, int(Game.trade_roads.stats.get("player_lost", 0))]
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
		var emb: Button = row["embargo"]
		var on: bool = not Game.trade_roads.embargo(Game.PLAYER_TOWN, o).is_empty()
		emb.text = "Lift embargo" if on else "Embargo"
		var why: String = "" if on else Game.embargo_block_reason(Game.PLAYER_TOWN, o)
		emb.disabled = why != ""
		emb.tooltip_text = why if why != "" else ("Lift your embargo" if on else "Declare an embargo: no trade with this lord and none of their caravans through your land")
		if not Game.trade_roads.embargo(o, Game.PLAYER_TOWN).is_empty():
			(row["treaties"] as Label).text = ", ".join(parts + PackedStringArray(["Embargo on you %ds" % maxi(0, int(float(Game.trade_roads.embargo(o, Game.PLAYER_TOWN)["until"]) - Game.clock))]))
		_refresh_ops_row(o)
		_refresh_peace_row(o)
	_refresh_vassals()


func _toggle_embargo(o: String) -> void:
	if not Game.trade_roads.embargo(Game.PLAYER_TOWN, o).is_empty():
		_say(Game.lift_embargo(Game.PLAYER_TOWN, o), "Embargo lifted", "No embargo")
	else:
		_say(Game.declare_embargo(Game.PLAYER_TOWN, o), "Embargo declared", Game.embargo_block_reason(Game.PLAYER_TOWN, o))
	refresh()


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


# --- Issue #191: joint attacks and aid with an ally ---

## Launch delays offered for a joint attack (seconds; 0 = now).
const JOINT_DELAYS: Array[int] = [0, 60, 120, 180, 300]
var _ops_rows: Dictionary = {}


func _build_ops_row(col: Control, o: String) -> void:
	var r := HBoxContainer.new()
	r.name = "AllyOps_%s" % o
	col.add_child(r)
	r.add_child(_lbl("Together:"))
	var site := OptionButton.new()
	site.focus_mode = Control.FOCUS_NONE
	site.tooltip_text = "Target of the joint attack"
	r.add_child(site)
	var when := OptionButton.new()
	when.focus_mode = Control.FOCUS_NONE
	when.tooltip_text = "When both armies hit the target (launch now or at a later minute)"
	for d: int in JOINT_DELAYS:
		when.add_item("Now" if d == 0 else "In %d min" % (d / 60))
	r.add_child(when)
	var go := _btn(r, "Joint attack", "Both armies arrive together; the faster one waits at a staging node", func() -> void: _joint(o))
	var aid := _btn(r, "Ask aid", "Ask this ally for an army, gold or grain while you are attacked", func() -> void: _aid(o))
	var info := Label.new()
	info.add_theme_font_size_override("font_size", 11)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(info)
	var off := _btn(r, "Call off", "Back out of the joint attack: your ally's trust falls", func() -> void: _call_off(o))
	_ops_rows[o] = {"row": r, "site": site, "when": when, "go": go, "aid": aid, "info": info, "off": off, "sites": []}


## Enemy sites the player and ally `o` could attack together.
func _joint_sites(o: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in Game.town_order:
		if Game.joint_block_reason(Game.PLAYER_TOWN, o, id) == "" or (Game.ops.has_open_between(Game.PLAYER_TOWN, o) \
				and Game.site(id).owner != Game.PLAYER_TOWN and Game.site(id).owner != o):
			out.append(id)
	for id: String in Game.forts:
		if Game.joint_block_reason(Game.PLAYER_TOWN, o, id) == "":
			out.append(id)
	return out


func _refresh_ops_row(o: String) -> void:
	if not _ops_rows.has(o):
		return
	var r: Dictionary = _ops_rows[o]
	var allied: bool = Game.diplomacy.allied(Game.PLAYER_TOWN, o)
	(r["row"] as Control).visible = allied
	if not allied:
		return
	var sites: Array[String] = _joint_sites(o)
	var ob: OptionButton = r["site"]
	if sites != (r["sites"] as Array):
		var keep: String = String((r["sites"] as Array)[ob.selected]) if ob.selected >= 0 and ob.selected < (r["sites"] as Array).size() else ""
		ob.clear()
		for id: String in sites:
			ob.add_item(Game.site(id).display_name)
		r["sites"] = sites
		if sites.has(keep):
			ob.select(sites.find(keep))
	var target: String = String(sites[ob.selected]) if ob.selected >= 0 and ob.selected < sites.size() else ""
	var reason: String = Game.joint_block_reason(Game.PLAYER_TOWN, o, target) if target != "" else "No target"
	(r["go"] as Button).disabled = reason != ""
	(r["go"] as Button).tooltip_text = reason if reason != "" else "Both armies arrive together; the faster one waits at a staging node"
	var aid_reason: String = Game.aid_block_reason(Game.PLAYER_TOWN, o)
	(r["aid"] as Button).disabled = aid_reason != ""
	(r["aid"] as Button).tooltip_text = aid_reason if aid_reason != "" else "Ask for an army, gold or grain"
	var op: Dictionary = _op_with(o)
	(r["off"] as Button).visible = not op.is_empty()
	(r["info"] as Label).text = "" if op.is_empty() else "%s in %s" % [Game._op_place(op), Game.format_clock(Game.joint_countdown(op))]


func _op_with(o: String) -> Dictionary:
	for op: Dictionary in Game.player_joint_ops():
		if String(op["a"]) == o or String(op["b"]) == o:
			return op
	return {}


func _joint(o: String) -> void:
	var r: Dictionary = _ops_rows[o]
	var sites: Array = r["sites"]
	var i: int = (r["site"] as OptionButton).selected
	if i < 0 or i >= sites.size():
		return
	var delay: int = JOINT_DELAYS[maxi((r["when"] as OptionButton).selected, 0)]
	var res: Dictionary = Game.propose_joint_attack(Game.PLAYER_TOWN, o, String(sites[i]), Game.clock + float(delay))
	_say(bool(res.get("accepted", false)), "%s agrees: %s" % [Game.owner_name(o), String(res.get("reason", ""))],
		"%s refuses: %s" % [Game.owner_name(o), String(res.get("reason", ""))])


func _aid(o: String) -> void:
	var res: Dictionary = Game.request_aid(Game.PLAYER_TOWN, o)
	var ans: String = String(res.get("answer", "refuse"))
	_say(ans != "refuse", "%s sends %s (%s)" % [Game.owner_name(o), "an army" if ans == "army" else ans, String(res.get("reason", ""))],
		"%s: %s" % [Game.owner_name(o), String(res.get("reason", ""))])


func _call_off(o: String) -> void:
	var op: Dictionary = _op_with(o)
	if not op.is_empty():
		_say(Game.cancel_joint_attack(Game.PLAYER_TOWN, int(op["id"])), "Joint attack called off (trust falls)", "Can't call it off")


# --- Issue #219: Diplomacy 3 (peace terms builder, marriage, fealty, vassals) ---

var _peace_rows: Dictionary = {}
var _vassal_list: Label
var _vassal_status: Label
var _buy_btn: Button
var _rebel_btn: Button
var _hostage_box: VBoxContainer


func _build_peace_row(col: Control, o: String) -> void:
	var r := HBoxContainer.new()
	r.name = "Peace_%s" % o
	col.add_child(r)
	var ws := Label.new()
	ws.add_theme_font_size_override("font_size", 11)
	ws.custom_minimum_size = Vector2(70, 0)
	r.add_child(ws)
	var trib := OptionButton.new()
	trib.focus_mode = Control.FOCUS_NONE
	for t: String in ["No tribute", "They pay", "You pay"]:
		trib.add_item(t)
	trib.tooltip_text = "Tribute in gold per minute for the length of the peace"
	r.add_child(trib)
	var gold := SpinBox.new()
	gold.min_value = 1
	gold.max_value = Accords.sec("peace", "tribute_max", 12)
	gold.value = Accords.sec("peace", "tribute_default", 3)
	gold.suffix = "g/min"
	r.add_child(gold)
	var cede := OptionButton.new()
	cede.focus_mode = Control.FOCUS_NONE
	cede.tooltip_text = "A fort (or a town that is not a last town) changes hands"
	r.add_child(cede)
	var lift := CheckBox.new()
	lift.text = "Lift embargo"
	lift.focus_mode = Control.FOCUS_NONE
	lift.tooltip_text = "Whoever holds an embargo between you lifts it"
	r.add_child(lift)
	var host := OptionButton.new()
	host.focus_mode = Control.FOCUS_NONE
	for t: String in ["No hostage", "Their hostage", "Your hostage"]:
		host.add_item(t)
	host.tooltip_text = "A hostage guarantees the peace: break it and the holder may execute them"
	r.add_child(host)
	var offer := _btn(r, "Offer peace", "End the war on these terms; the lord weighs war score, personality and your reputation",
		func() -> void: _offer_peace(o))
	offer.name = "OfferPeace_%s" % o
	var marry := _btn(r, "Marriage", "Propose a marriage pact: long peace, +1 crown each, an inheritance claim if a spouse falls",
		func() -> void: _marry(o))
	var fealty := _btn(r, "Demand fealty", "A beaten lord kneels as your vassal: tribute, joins your wars, +1 crown",
		func() -> void: _demand_fealty(o))
	for c: Control in [trib, cede, host]:
		(c as OptionButton).item_selected.connect(func(_i: int) -> void: refresh())
	_peace_rows[o] = {"row": r, "ws": ws, "trib": trib, "gold": gold, "cede": cede, "cede_ids": ["", "", ""],
		"lift": lift, "host": host, "offer": offer, "marry": marry, "fealty": fealty}


func _build_vassal_box(col: Control) -> void:
	var box := VBoxContainer.new()
	box.name = "Vassals"
	col.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := _lbl("Vassals, marriages & hostages")
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 15)
	head.add_child(title)
	_vassal_status = _lbl("")
	_vassal_status.name = "VassalStatus"
	_vassal_status.add_theme_font_size_override("font_size", 11)
	_vassal_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_vassal_status)
	_buy_btn = _btn(head, "Buy freedom", "Pay your liege to end your vassalage", func() -> void:
		_say(Game.buy_independence(Game.PLAYER_TOWN), "You are free", Game.independence_block_reason(Game.PLAYER_TOWN, "buy")))
	_rebel_btn = _btn(head, "Rebel", "Rise against your liege (needs enough power, or a hated liege)", func() -> void:
		_say(Game.declare_independence(Game.PLAYER_TOWN), "You rise against your liege!", Game.independence_block_reason(Game.PLAYER_TOWN, "rebel")))
	_vassal_list = _lbl("")
	_vassal_list.name = "VassalList"
	_vassal_list.add_theme_font_size_override("font_size", 11)
	_vassal_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_vassal_list)
	_hostage_box = VBoxContainer.new()
	_hostage_box.name = "Hostages"
	box.add_child(_hostage_box)


## Peace terms set in `o`'s builder row (owners resolved).
func peace_terms_for(o: String) -> Dictionary:
	if not _peace_rows.has(o):
		return {}
	var r: Dictionary = _peace_rows[o]
	var me: String = Game.PLAYER_TOWN
	var t: Dictionary = {}
	var trib: int = (r["trib"] as OptionButton).selected
	if trib > 0:
		t["gold_per_min"] = int((r["gold"] as SpinBox).value)
		t["payer"] = o if trib == 1 else me
		t["payee"] = me if trib == 1 else o
	var ci: int = (r["cede"] as OptionButton).selected
	var cid: String = String((r["cede_ids"] as Array)[ci]) if ci >= 0 and ci < (r["cede_ids"] as Array).size() else ""
	if cid != "":
		t["cede"] = cid
		t["cede_from"] = o if ci == 1 else me
		t["cede_name"] = Game.site(cid).display_name
	if (r["lift"] as CheckBox).button_pressed:
		if not Game.trade_roads.embargo(me, o).is_empty():
			t["lift_by"] = me
		elif not Game.trade_roads.embargo(o, me).is_empty():
			t["lift_by"] = o
	var h: int = (r["host"] as OptionButton).selected
	if h > 0:
		t["hostage_from"] = o if h == 1 else me
	return t


func _refresh_peace_row(o: String) -> void:
	if not _peace_rows.has(o):
		return
	var r: Dictionary = _peace_rows[o]
	var me: String = Game.PLAYER_TOWN
	var ws: float = Game.war_score(me, o)
	(r["ws"] as Label).text = "War %+d%%" % roundi(ws * 100.0) if Game.at_war(me, o) else "No war"
	(r["ws"] as Label).tooltip_text = "War score: power, towns, crowns and blows dealt (+ = you are winning)"
	var cede: OptionButton = r["cede"]
	var theirs: String = Game.cede_candidate(o)
	var mine: String = Game.cede_candidate(me)
	var ids: Array = ["", theirs, mine]
	if ids != (r["cede_ids"] as Array) or cede.item_count == 0:
		var keep: int = maxi(cede.selected, 0)
		cede.clear()
		cede.add_item("No land")
		cede.add_item("They cede %s" % Game.site(theirs).display_name if theirs != "" else "They have no land to cede")
		cede.add_item("You cede %s" % Game.site(mine).display_name if mine != "" else "You have no land to cede")
		cede.set_item_disabled(1, theirs == "")
		cede.set_item_disabled(2, mine == "")
		r["cede_ids"] = ids
		cede.select(keep if String(ids[keep]) != "" or keep == 0 else 0)
	var terms: Dictionary = peace_terms_for(o)
	var reason: String = Game.treaty_block_reason(me, o, "peace", terms)
	var offer: Button = r["offer"]
	offer.disabled = reason != ""
	offer.tooltip_text = reason if reason != "" else "Offer %s" % Treaties.describe("peace", terms, me, o, Game._them_name)
	var mr: String = Game.treaty_block_reason(me, o, "marriage")
	(r["marry"] as Button).disabled = mr != ""
	(r["marry"] as Button).tooltip_text = mr if mr != "" else "Propose %s" % Treaties.describe("marriage", {}, me, o, Game._them_name)
	var fr: String = Game.fealty_block_reason(me, o)
	(r["fealty"] as Button).disabled = fr != ""
	(r["fealty"] as Button).tooltip_text = fr if fr != "" else "Demand that %s kneel as your vassal" % Game.owner_name(o)


func _refresh_vassals() -> void:
	if _vassal_list == null:
		return
	var me: String = Game.PLAYER_TOWN
	var liege: String = Game.accords.liege_of(me)
	_vassal_status.text = "You are a vassal of %s (%d gold/min)" % [Game.owner_name(liege),
		int(Accords.sec("vassal", "tribute_gold_per_min", 4))] if liege != "" else "You are a free lord"
	_buy_btn.visible = liege != ""
	_rebel_btn.visible = liege != ""
	if liege != "":
		var br: String = Game.independence_block_reason(me, "buy")
		_buy_btn.disabled = br != ""
		_buy_btn.tooltip_text = br if br != "" else "Pay %d gold to %s for your freedom" % [int(Accords.sec("vassal", "buyout_gold", 400)), Game.owner_name(liege)]
		var rr: String = Game.independence_block_reason(me, "rebel")
		_rebel_btn.disabled = rr != ""
		_rebel_btn.tooltip_text = rr if rr != "" else "Rise against %s: war, but no oathbreaker crown" % Game.owner_name(liege)
	var lines: PackedStringArray = []
	for v: String in Game.accords.vassals:
		lines.append("%s: vassal of %s" % [Game._them_name(v).capitalize(), Game._them_name(Game.accords.liege_of(v))])
	for m: Dictionary in Game.accords.marriages:
		var names: Array = m["names"]
		lines.append("%s and %s married (%s weds %s)" % [Game._them_name(String(m["a"])).capitalize(), Game._them_name(String(m["b"])),
			String(names[0]), String(names[1])])
	for c: Dictionary in Game.accords.claims:
		lines.append("%s claims %s (inheritance of %s)" % [Game._them_name(String(c["claimant"])).capitalize(),
			Game.site(String(c["site"])).display_name, Game.owner_name(String(c["house"]))])
	_vassal_list.text = "No vassals, marriages or claims yet." if lines.is_empty() else "\n".join(lines)
	for c: Node in _hostage_box.get_children():
		c.queue_free()
	for h: Dictionary in Game.accords.hostages:
		var row := HBoxContainer.new()
		_hostage_box.add_child(row)
		var l := _lbl("%s, hostage of %s held by %s%s" % [String(h["name"]).capitalize(), Game._them_name(String(h["giver"])),
			Game._them_name(String(h["holder"])), " (forfeit)" if int(h["treaty_id"]) < 0 else ""])
		l.add_theme_font_size_override("font_size", 11)
		row.add_child(l)
		if String(h["holder"]) == me:
			var id: int = int(h["id"])
			_btn(row, "Release", "Send the hostage home (+reputation; the treaty loses its guarantee)", func() -> void:
				_say(Game.release_hostage(me, id), "Hostage released", "Can't"))
			_btn(row, "Execute", "Execute the hostage (-reputation; under a live treaty this breaks it)", func() -> void:
				_say(Game.execute_hostage(me, id), "Hostage executed", "Can't"))


func _offer_peace(o: String) -> void:
	var r: Dictionary = Game.propose_treaty(Game.PLAYER_TOWN, o, "peace", peace_terms_for(o))
	var text: String = "%s %s: %s" % [Game.owner_name(o), "accepts peace" if bool(r.get("accepted", false)) else "refuses", String(r.get("reason", ""))]
	var c: Dictionary = r.get("counter", {})
	if not c.is_empty():
		text += " (would take %s)" % Treaties.describe(String(c["kind"]), c["terms"], Game.PLAYER_TOWN, o, Game._them_name)
	_say(bool(r.get("accepted", false)), text, text)


func _marry(o: String) -> void:
	var r: Dictionary = Game.propose_treaty(Game.PLAYER_TOWN, o, "marriage")
	var text: String = "%s %s: %s" % [Game.owner_name(o), "agrees to the marriage" if bool(r.get("accepted", false)) else "declines", String(r.get("reason", ""))]
	_say(bool(r.get("accepted", false)), text, text)


func _demand_fealty(o: String) -> void:
	var r: Dictionary = Game.demand_fealty(Game.PLAYER_TOWN, o)
	_say(bool(r.get("accepted", false)), "%s kneels as your vassal" % Game.owner_name(o), String(r.get("reason", "")))

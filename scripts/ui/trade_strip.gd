extends Control
## Right-edge vertical trade board (GDD section 7, docs section 15). One tile
## per live offer: what you get, what you pay (one or more accepted sides), the
## seller's trader level and lots left. Click a rival's tile to buy one lot,
## use Take All to fill up in one action, or click your own tile to withdraw.
## Lots bounce and resource icons fly to the top-bar chips when a trade goes through.

signal place_trade_pressed

const SHOWN: Array[String] = ["wood", "stone", "iron", "grain"]

var top_bar: Control
var _place: Button
var _list: VBoxContainer
var _count: Label
var _status: Label
var _buy_header: VBoxContainer
var _buy_prices: Dictionary = {}
var _empty: Label
var _tiles: Dictionary = {}
## Rival offer ids the player hid with the red x (own offers are withdrawn).
var dismissed: Dictionary = {}
var _status_timer: float = 0.0
var _refresh_timer: float = 0.0


func _ready() -> void:
	name = "TradeStrip"
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -UiTheme.STRIP_W - 8.0
	offset_right = -8.0
	offset_top = UiTheme.TOP_BAR_H + 8.0
	offset_bottom = -UiTheme.PANEL_H - 8.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.name = "Column"
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var head := PanelContainer.new()
	head.name = "Header"
	var hs := UiTheme.panel_box()
	hs.content_margin_left = 10
	hs.content_margin_right = 6
	hs.content_margin_top = 6
	hs.content_margin_bottom = 6
	head.add_theme_stylebox_override("panel", hs)
	col.add_child(head)
	var hcol := VBoxContainer.new()
	hcol.add_theme_constant_override("separation", 2)
	head.add_child(hcol)
	var hrow := HBoxContainer.new()
	hcol.add_child(hrow)
	var title := Label.new()
	title.text = "TRADE BOARD"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 15)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(title)
	_count = Label.new()
	_count.name = "Count"
	_count.add_theme_font_size_override("font_size", 14)
	_count.add_theme_color_override("font_color", UiTheme.GOLD)
	_count.custom_minimum_size.x = 18
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hrow.add_child(_count)
	var place := Button.new()
	place.name = "Place"
	place.text = "Place"
	place.tooltip_text = "Post a trade offer (K)"
	place.focus_mode = Control.FOCUS_NONE
	place.theme_type_variation = "BarButton"
	place.custom_minimum_size = Vector2(52, 24)
	place.pressed.connect(func() -> void: place_trade_pressed.emit())
	hrow.add_child(place)
	_place = place
	var sub := Label.new()
	sub.name = "Hint"
	sub.text = "Resource-for-resource · Take 1 / Take all · no expiry."
	sub.add_theme_font_size_override("font_size", 10)
	sub.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.65))
	hcol.add_child(sub)
	_buy_header = VBoxContainer.new()
	_buy_header.name = "BuyPrices"
	_buy_header.add_theme_constant_override("separation", 0)
	hcol.add_child(_buy_header)
	var bh := Label.new()
	bh.text = "BUY PRICES (N units / 1g)"
	bh.add_theme_font_size_override("font_size", 9)
	bh.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.55))
	_buy_header.add_child(bh)
	for r: String in SHOWN:
		var row := HBoxContainer.new()
		row.name = "BuyPrice_" + r
		row.add_theme_constant_override("separation", 4)
		_buy_header.add_child(row)
		var ic := _tile_icon(r, 12)
		row.add_child(ic)
		var name_label := Label.new()
		name_label.text = r.capitalize()
		name_label.add_theme_font_size_override("font_size", 10)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var rate := Label.new()
		rate.name = "Rate_" + r
		rate.add_theme_font_size_override("font_size", 10)
		rate.add_theme_color_override("font_color", UiTheme.GOLD)
		rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(rate)
		_buy_prices[r] = rate
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_size_override("font_size", 11)
	_status.add_theme_color_override("font_color", UiTheme.RED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = false
	col.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "Offers"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(_list)
	_empty = Label.new()
	_empty.name = "Empty"
	_empty.text = "No offers yet.\nPost one with Place (K)."
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.add_theme_font_size_override("font_size", 11)
	_empty.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.6))
	_list.add_child(_empty)
	Game.trade_board_changed.connect(refresh)
	Game.trade_lot_taken.connect(_on_lot_taken)
	Game.trade_completed.connect(_on_trade_completed)
	Game.match_started.connect(_on_match_started)
	refresh()


func _exit_tree() -> void:
	if Game.trade_board_changed.is_connected(refresh):
		Game.trade_board_changed.disconnect(refresh)
	if Game.trade_lot_taken.is_connected(_on_lot_taken):
		Game.trade_lot_taken.disconnect(_on_lot_taken)
	if Game.trade_completed.is_connected(_on_trade_completed):
		Game.trade_completed.disconnect(_on_trade_completed)
	if Game.match_started.is_connected(_on_match_started):
		Game.match_started.disconnect(_on_match_started)


func _process(delta: float) -> void:
	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.0:
			_status.visible = false
	_refresh_timer += delta
	if _refresh_timer >= 0.5:
		_refresh_timer = 0.0
		refresh()


func _on_match_started() -> void:
	for id: int in _tiles.keys():
		var tile: Dictionary = _tiles[id]
		(tile["button"] as Control).queue_free()
	_tiles.clear()
	refresh()


func refresh() -> void:
	if _place != null:
		var has_market: bool = Game.player_town() != null and Game.player_town().level("market") >= 1
		_place.disabled = not has_market
		_place.tooltip_text = "Post a trade offer (K)" if has_market else "Build a Market to trade"
	var live: Dictionary = {}
	for offer: Dictionary in Game.trade_offers:
		if not dismissed.has(int(offer["id"])):
			live[int(offer["id"])] = offer
	for id: int in _tiles.keys():
		if not live.has(id):
			_fade_out(id)
	for id: int in live:
		var offer: Dictionary = live[id]
		if _tiles.has(id):
			_update_tile(id, offer)
		else:
			_make_tile(offer)
	_count.text = str(live.size())
	_empty.visible = live.is_empty()
	for r: String in SHOWN:
		var rate: Dictionary = Game.market_rate(r)
		if int(rate["ratio"]) > 0:
			(_buy_prices[r] as Label).text = "%d:1 · %s" % [int(rate["ratio"]), String(rate["seller_name"])]
		else:
			(_buy_prices[r] as Label).text = "no asks"


func _make_tile(offer: Dictionary) -> void:
	# Viewer-first tile: who offers, what YOU give, what YOU get, the bonus on
	# completion, then lots left and expiry. Click a rival tile to buy one lot;
	# click your own to withdraw the unsold lots.
	var id: int = int(offer["id"])
	var b := Button.new()
	b.name = "Offer%d" % id
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 136)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.add_theme_stylebox_override("normal", _tile_box(false))
	b.add_theme_stylebox_override("hover", _tile_box(true))
	b.add_theme_stylebox_override("pressed", _tile_box(true))
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 10
	col.offset_right = -24
	col.offset_top = 6
	col.offset_bottom = -4
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var head := HBoxContainer.new()
	head.name = "TileHeader"
	head.add_theme_constant_override("separation", 5)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	var offerer := Label.new()
	offerer.name = "Offerer"
	offerer.add_theme_font_size_override("font_size", 11)
	offerer.add_theme_color_override("font_color", UiTheme.GOLD)
	offerer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	offerer.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(offerer)
	var ratio := Label.new()
	ratio.name = "Ratio"
	ratio.add_theme_font_size_override("font_size", 12)
	ratio.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.75))
	head.add_child(ratio)
	var level := HBoxContainer.new()
	level.name = "TraderLevel"
	level.add_theme_constant_override("separation", 1)
	level.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(level)
	var give_row := HBoxContainer.new()
	give_row.name = "GiveRow"
	give_row.add_theme_constant_override("separation", 4)
	give_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(give_row)
	var give_label := Label.new()
	give_label.name = "GiveLabel"
	give_label.add_theme_font_size_override("font_size", 11)
	give_label.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.9))
	give_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	give_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	give_row.add_child(give_label)
	var give_icon := _tile_icon(String(offer["want"]), 18)
	give_icon.name = "GiveIcon"
	give_row.add_child(give_icon)
	var get_row := HBoxContainer.new()
	get_row.name = "GetRow"
	get_row.add_theme_constant_override("separation", 4)
	get_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(get_row)
	var get_label := Label.new()
	get_label.name = "GetLabel"
	get_label.add_theme_font_size_override("font_size", 11)
	get_label.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.9))
	get_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	get_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	get_row.add_child(get_label)
	var get_icon := _tile_icon(String(offer["give"]), 18)
	get_icon.name = "GetIcon"
	get_row.add_child(get_icon)
	var deal := Label.new()
	deal.name = "Deal"
	deal.add_theme_font_size_override("font_size", 9)
	deal.add_theme_color_override("font_color", Color(UiTheme.GOLD, 0.9))
	deal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(deal)
	var meta := HBoxContainer.new()
	meta.name = "TileMeta"
	meta.add_theme_constant_override("separation", 4)
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(meta)
	var lots := Label.new()
	lots.name = "Lots"
	lots.add_theme_font_size_override("font_size", 9)
	lots.add_theme_color_override("font_color", UiTheme.GOLD)
	meta.add_child(lots)
	var expiry := Label.new()
	expiry.name = "Expiry"
	expiry.add_theme_font_size_override("font_size", 9)
	expiry.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.6))
	expiry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	expiry.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meta.add_child(expiry)
	var x := Button.new()
	x.name = "Dismiss"
	UiTheme.set_button_icon(x, "close", 10)
	x.focus_mode = Control.FOCUS_NONE
	x.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	x.offset_left = -22
	x.offset_right = -4
	x.offset_top = 4
	x.offset_bottom = 22
	var xs := UiTheme.box(Color("#B3261E"), Color("#E0574C"), 1, 3)
	xs.set_content_margin_all(2)
	var xh := xs.duplicate() as StyleBoxFlat
	xh.bg_color = Color("#D63A30")
	x.add_theme_stylebox_override("normal", xs)
	x.add_theme_stylebox_override("hover", xh)
	x.add_theme_stylebox_override("pressed", xh)
	x.pressed.connect(func() -> void: dismiss(id))
	b.add_child(x)
	var take_one := Button.new()
	take_one.name = "TakeOne"
	take_one.text = "Take 1"
	take_one.focus_mode = Control.FOCUS_NONE
	take_one.theme_type_variation = "BarButton"
	take_one.custom_minimum_size = Vector2(58, 20)
	take_one.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	take_one.offset_left = 6
	take_one.offset_right = 64
	take_one.offset_top = -24
	take_one.offset_bottom = -4
	take_one.tooltip_text = "Take exactly one lot"
	take_one.pressed.connect(func() -> void: _take(id))
	b.add_child(take_one)
	var take_all := Button.new()
	take_all.name = "TakeAll"
	take_all.text = "Take all"
	take_all.focus_mode = Control.FOCUS_NONE
	take_all.theme_type_variation = "BarButton"
	take_all.custom_minimum_size = Vector2(64, 20)
	take_all.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	take_all.offset_left = -70
	take_all.offset_right = -6
	take_all.offset_top = -24
	take_all.offset_bottom = -4
	take_all.tooltip_text = "Take every remaining lot you can afford and fit in one action"
	take_all.pressed.connect(func() -> void: _take_all(id))
	b.add_child(take_all)
	_tiles[id] = {
		"button": b,
		"offerer": offerer,
		"get_label": get_label,
		"give_label": give_label,
		"get_icon": get_icon,
		"give_icon": give_icon,
		"ratio": ratio,
		"level": level,
		"lots": lots,
		"expiry": expiry,
		"deal": deal,
		"dismiss": x,
		"take_one": take_one,
		"take_all": take_all,
	}
	b.pressed.connect(func() -> void: _take(id))
	_list.add_child(b)
	_update_tile(id, offer)


func _tile_icon(resource: String, px: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = UiTheme.icon(resource)
	icon.custom_minimum_size = Vector2(px, px)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


## Red x: withdraw your own offer, or hide a rival's offer from the board.
func dismiss(id: int) -> void:
	var offer: Dictionary = Game.trade_offer(id)
	if not offer.is_empty() and String(offer["owner"]) == Game.PLAYER_TOWN:
		Game.cancel_trade_offer(id, Game.PLAYER_TOWN)
	else:
		dismissed[id] = true
	refresh()


func _update_tile(id: int, offer: Dictionary) -> void:
	if not _tiles.has(id):
		return
	var tile: Dictionary = _tiles[id]
	var give: String = String(offer["give"])
	var lots_left: int = int(offer["lots_left"])
	var own: bool = String(offer["owner"]) == Game.PLAYER_TOWN
	var accepts: Array[Dictionary] = TradeBoard.accepts_of(offer)
	# Viewer's perspective: a rival's tile gives you its give side and asks for
	# one of its accepted sides; your own tile shows what you posted.
	var you_give: String = give if own else (String(accepts[0]["res"]) if not accepts.is_empty() else "gold")
	var you_give_amt: float = float(offer["give_per_lot"]) if own else (float(accepts[0]["per_lot"]) if not accepts.is_empty() else 0.0)
	var you_get: String = (String(accepts[0]["res"]) if not accepts.is_empty() else "gold") if own else give
	var you_get_amt: float = (float(accepts[0]["per_lot"]) if not accepts.is_empty() else 0.0) if own else float(offer["give_per_lot"])
	(tile["give_label"] as Label).text = "You GIVE: " + Currency.amount_text(you_give, you_give_amt) + _accepts_suffix(own, offer)
	(tile["get_label"] as Label).text = "You GET: " + Currency.amount_text(you_get, you_get_amt)
	(tile["give_icon"] as TextureRect).texture = UiTheme.icon(you_give)
	(tile["get_icon"] as TextureRect).texture = UiTheme.icon(you_get)
	(tile["ratio"] as Label).text = "multi" if accepts.size() > 1 else "%d:%d" % [int(offer["ratio_g"]), int(offer["ratio_w"])]
	(tile["offerer"] as Label).text = _offerer_text(offer, own)
	var level: HBoxContainer = tile["level"]
	var lv: int = clampi(int(offer.get("trader_level", 1)), 1, 3)
	if level.get_child_count() != lv:
		for c: Node in level.get_children():
			level.remove_child(c)
			c.queue_free()
		for i: int in lv:
			var ti := _tile_icon("trader", 14)
			ti.modulate = UiTheme.GOLD
			level.add_child(ti)
	level.tooltip_text = "Trader level %d" % int(offer.get("trader_level", 1))
	(tile["dismiss"] as Button).tooltip_text = "Withdraw your offer" if own else "Hide this offer"
	(tile["lots"] as Label).text = "%d lot%s left" % [lots_left, "" if lots_left == 1 else "s"]
	(tile["expiry"] as Label).text = "No expiry"
	var take_all: Button = tile["take_all"]
	take_all.visible = not own
	take_all.disabled = own or lots_left <= 0
	take_all.text = "Take all" if lots_left > 1 else "Take"
	var take_one: Button = tile["take_one"]
	take_one.visible = not own
	take_one.disabled = own or lots_left <= 0
	var bonus: Dictionary = _bonus_preview(offer, own)
	var bonus_text: String = "Bonus on completion: +%s for you, +%s for them" % [
		Currency.format(int(bonus["you"])), Currency.format(int(bonus["them"]))]
	if bool(bonus["capped"]):
		bonus_text += " (bonus capped)"
	(tile["deal"] as Label).text = bonus_text
	var b: Button = tile["button"]
	b.add_theme_stylebox_override("normal", _tile_box(false, own))
	b.add_theme_stylebox_override("hover", _tile_box(true, own))
	b.add_theme_stylebox_override("pressed", _tile_box(true, own))
	var expiry: String = "No expiry"
	var accepts_text: String = _accepts_text(offer)
	if own:
		b.tooltip_text = "Your offer: give %s for %s (%d lots left).\n%s.\n%s\nClick to withdraw the unsold lots." % [
			Currency.amount_text(give, float(offer["give_amount"])), accepts_text,
			lots_left, bonus_text, expiry]
	else:
		b.tooltip_text = "Buy one lot: you give one accepted side and get %s.\nAccept: %s\n%s\n%d of %d lots left · %s L%d\n%s." % [
			Currency.amount_text(give, float(offer["give_per_lot"])), accepts_text,
			bonus_text, lots_left, int(offer["lots_total"]), Game.owner_name(String(offer["owner"])),
			int(offer["trader_level"]), expiry]


## Line 1 name: "Bank (discount)", "Your offer", or "<town> (<faction>)".
func _offerer_text(offer: Dictionary, own: bool) -> String:
	if TradeBoard.is_bank(offer):
		return "Bank"
	if own:
		return "Your offer"
	var owner: String = String(offer.get("owner", ""))
	var town: Town = Game.town(String(offer.get("town_id", "")))
	if town != null:
		return "%s (%s)" % [town.display_name, Game.owner_name(owner)]
	return Game.owner_name(owner)


## Whole-gold bonus preview from the viewer's side. Both bonuses use the
## give side's value at the current market rate; each town's rolling 60s cap
## is checked separately. There are no Bank offers any more.
func _bonus_preview(offer: Dictionary, own: bool) -> Dictionary:
	var out: Dictionary = {"you": 0, "them": 0, "capped": false}
	var viewer: Town = Game.player_town()
	var viewer_level: int = viewer.level("market") if viewer != null else 0
	var seller_level: int = int(offer.get("trader_level", 1))
	var seller: Town = Game.town(String(offer.get("town_id", "")))
	var value: float = TradeBoard.market_value(offer)
	if own:
		out["you"] = TradeBoard.seller_bonus_for_value(value, viewer_level)
		out["them"] = TradeBoard.taker_bonus_for_value(value, seller_level)
		if viewer != null:
			out["capped"] = int(out["you"]) > viewer.trade_bonus_left(Game.clock)
	else:
		out["you"] = TradeBoard.taker_bonus_for_value(value, viewer_level)
		out["them"] = TradeBoard.seller_bonus_for_value(value, seller_level)
		if viewer != null:
			out["capped"] = int(out["you"]) > viewer.trade_bonus_left(Game.clock)
		if seller != null and int(out["them"]) > seller.trade_bonus_left(Game.clock):
			out["capped"] = true
	return out


func _tile_box(hover: bool, own: bool = false) -> StyleBoxFlat:
	var fill: Color = UiTheme.HOVER if hover else Color(0.075, 0.08, 0.088, 0.92)
	var border: Color = UiTheme.GOLD if hover else (Color(UiTheme.GOLD, 0.7) if own else Color(UiTheme.TEXT, 0.35))
	var sb := UiTheme.box(fill, border, 1, 10)
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	return sb


func _accepts_text(offer: Dictionary) -> String:
	var parts: PackedStringArray = []
	for a: Dictionary in TradeBoard.accepts_of(offer):
		parts.append(Currency.amount_text(String(a["res"]), float(a["per_lot"])))
	return " / ".join(parts) if not parts.is_empty() else "-"


func _accepts_suffix(own: bool, offer: Dictionary) -> String:
	if own:
		return ""
	var accepts: Array[Dictionary] = TradeBoard.accepts_of(offer)
	if accepts.size() <= 1:
		return ""
	var parts: PackedStringArray = []
	for a: Dictionary in accepts:
		parts.append(Currency.amount_text(String(a["res"]), float(a["per_lot"])))
	return " or " + " / ".join(parts)


func _take_all(id: int) -> void:
	var offer: Dictionary = Game.trade_offer(id)
	if offer.is_empty() or String(offer["owner"]) == Game.PLAYER_TOWN:
		refresh()
		return
	var lots: int = Game.take_trade_all(id)
	if lots <= 0:
		_say("No lot could be taken")
	else:
		_say("Took %d lot%s" % [lots, "" if lots == 1 else "s"])


func _take(id: int) -> void:
	var offer: Dictionary = Game.trade_offer(id)
	if offer.is_empty():
		refresh()
		return
	if String(offer["owner"]) == Game.PLAYER_TOWN:
		Game.cancel_trade_offer(id, Game.PLAYER_TOWN)
		return
	var buyer: Town = Game.player_town()
	var seller: Town = Game.town(String(offer["town_id"]))
	var reason: String = TradeBoard.buy_block_reason(offer, buyer, seller)
	if reason != "":
		_say(reason)
		return
	if not Game.take_trade_lot(id):
		_say("That lot could not be taken")


func _on_lot_taken(offer: Dictionary, buyer_owner: String, give: String,
		give_amount: float, want: String, want_amount: float) -> void:
	var id: int = int(offer["id"])
	if not _tiles.has(id):
		return
	_bounce(id)
	_tick(id)
	if buyer_owner == Game.PLAYER_TOWN:
		var tile: Dictionary = _tiles[id]
		var from: Vector2 = (tile["button"] as Control).get_global_rect().get_center()
		_fly(String(give), from)
	elif String(offer["owner"]) == Game.PLAYER_TOWN:
		# An AI bought from you: the goods you receive come from its side.
		var tile: Dictionary = _tiles[id]
		_fly(String(want), (tile["button"] as Control).get_global_rect().get_center())


## Both parties' bonuses landed: chime and show a short confirmation toast.
func _on_trade_completed(_offer_id: int, seller_town_id: String, taker_town_id: String,
		seller_bonus: int, taker_bonus: int) -> void:
	var player_id: String = Game.player_town().id if Game.player_town() != null else ""
	if taker_town_id != player_id and seller_town_id != player_id:
		return
	var mine: int = taker_bonus if taker_town_id == player_id else seller_bonus
	if mine > 0:
		_say("Trade complete! +%s" % Currency.format(mine))
	else:
		_say("Trade complete!")


func _bounce(id: int) -> void:
	if not _tiles.has(id):
		return
	var b: Control = _tiles[id]["button"]
	b.pivot_offset = b.size / 2.0
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2(1.09, 1.09), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "scale", Vector2(1.0, 1.0), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _tick(id: int) -> void:
	if not _tiles.has(id):
		return
	var lots: Label = _tiles[id]["lots"]
	lots.add_theme_color_override("font_color", UiTheme.GREEN)
	var tw := lots.create_tween()
	tw.tween_interval(0.12)
	tw.tween_callback(func() -> void: lots.add_theme_color_override("font_color", UiTheme.GOLD))


func _fly(resource: String, from_global: Vector2) -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var ic := TextureRect.new()
	ic.name = "FlyingTrade"
	ic.texture = UiTheme.icon(resource)
	ic.custom_minimum_size = Vector2(22, 22)
	ic.size = Vector2(22, 22)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(ic)
	ic.global_position = from_global - ic.size / 2.0
	var target: Vector2 = _chip_center(resource)
	var tw := ic.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ic, "global_position", target - ic.size / 2.0, 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(ic, "scale", Vector2(0.6, 0.6), 0.45)
	tw.tween_property(ic, "modulate:a", 0.0, 0.45)
	tw.chain().tween_callback(ic.queue_free)


func _chip_center(resource: String) -> Vector2:
	if top_bar != null:
		var chips: Variant = top_bar.get("chips")
		if chips is Dictionary and (chips as Dictionary).has(resource):
			return (chips[resource] as Control).get_global_rect().get_center()
	var vp: Vector2 = get_viewport_rect().size
	return Vector2(vp.x * 0.2, UiTheme.TOP_BAR_H / 2.0)


func _fade_out(id: int) -> void:
	if not _tiles.has(id):
		return
	var tile: Dictionary = _tiles[id]
	_tiles.erase(id)
	var b: Control = tile["button"]
	var tw := b.create_tween()
	tw.tween_property(b, "modulate:a", 0.0, 0.25)
	tw.tween_callback(b.queue_free)


func _say(text: String) -> void:
	_status.text = text
	_status.visible = true
	_status_timer = 2.5

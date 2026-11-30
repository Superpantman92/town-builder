extends Control
## Right-edge trade board. Click a rival's card to buy a lot, or your own
## card to withdraw its unsold lots.

signal place_trade_pressed

var _place: Button
var _list: VBoxContainer
var _count: Label
var _status: Label
var _empty: Label
## Market v3: current buy price (cheapest ask) per resource.
const SHOWN: Array[String] = ["wood", "stone", "iron", "grain"]
var _buy_prices: Dictionary = {}
var _sellers: Dictionary = {}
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
	title.text = "Trades"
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
	place.theme_type_variation = "GoldButton"
	place.custom_minimum_size = Vector2(52, 24)
	place.pressed.connect(func() -> void: place_trade_pressed.emit())
	hrow.add_child(place)
	_place = place
	var buy_header := VBoxContainer.new()
	buy_header.name = "BuyPrices"
	buy_header.add_theme_constant_override("separation", 3)
	hcol.add_child(buy_header)
	var bh := Label.new()
	bh.text = "Buy prices · per gold"
	bh.add_theme_font_size_override("font_size", 12)
	bh.add_theme_color_override("font_color", UiTheme.MUTED)
	buy_header.add_child(bh)
	for i: int in SHOWN.size():
		var r: String = SHOWN[i]
		var stripe := PanelContainer.new()
		stripe.mouse_filter = Control.MOUSE_FILTER_PASS
		var fill: Color = Color("#202321") if i % 2 == 0 else Color("#2a2c27")
		var style: StyleBoxFlat = UiTheme.box(fill, Color.TRANSPARENT, 0)
		style.set_content_margin_all(3)
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		stripe.add_theme_stylebox_override("panel", style)
		buy_header.add_child(stripe)
		var prow := HBoxContainer.new()
		prow.name = "BuyPrice_" + r
		prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prow.add_theme_constant_override("separation", 6)
		stripe.add_child(prow)
		prow.add_child(UiTheme.icon_rect(r, 16))
		var name_label := Label.new()
		name_label.text = r.capitalize()
		name_label.add_theme_font_size_override("font_size", 12)
		prow.add_child(name_label)
		var seller := Label.new()
		seller.name = "Seller_" + r
		seller.add_theme_font_size_override("font_size", 12)
		seller.add_theme_color_override("font_color", UiTheme.MUTED)
		seller.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		seller.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		prow.add_child(seller)
		_sellers[r] = seller
		var rate := Label.new()
		rate.name = "Rate_" + r
		rate.add_theme_font_size_override("font_size", 13)
		rate.add_theme_font_override("font", UiTheme.semibold())
		rate.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
		rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		prow.add_child(rate)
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
	_empty.text = "No offers yet"
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.add_theme_font_size_override("font_size", 11)
	_empty.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.6))
	_list.add_child(_empty)
	Game.trade_board_changed.connect(refresh)
	Game.trade_lot_taken.connect(_on_lot_taken)
	Game.trade_completed.connect(_on_trade_completed)
	Game.match_started.connect(_on_match_started)
	refresh()


## Leave room for the price header and a scrollable offers preview.
func minimum_board_height() -> float:
	return get_node("Column").get_combined_minimum_size().y + 56.0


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
	for child: Node in _list.get_children():
		if child is TradeCardMotion:
			_list.remove_child(child)
			child.queue_free()
	_tiles.clear()
	dismissed.clear()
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
			(_tiles[id] as TradeOfferCard).update_offer(offer)
		else:
			_make_tile(offer)
	_count.text = str(live.size())
	for r: String in SHOWN:
		var rate: Dictionary = Game.market_rate(r)
		var price: Label = _buy_prices[r]
		var seller: Label = _sellers[r]
		var resource: Label = price.get_parent().get_child(1)
		resource.custom_minimum_size.x = ceilf(resource.get_theme_font("font").get_string_size("Stone",
			HORIZONTAL_ALIGNMENT_LEFT, -1, resource.get_theme_font_size("font_size")).x)
		price.custom_minimum_size.x = ceilf(price.get_theme_font("font").get_string_size("0:0",
			HORIZONTAL_ALIGNMENT_LEFT, -1, price.get_theme_font_size("font_size")).x)
		var offered: bool = int(rate["ratio"]) > 0
		price.text = "%d:1" % int(rate["ratio"]) if offered else "–"
		seller.text = String(rate["seller_name"]) if offered else "No asks"
		var row: Control = price.get_parent().get_parent()
		var tip: String = "%s · %s units per gold" % [seller.text, rate["ratio"]] if offered else "No asks for " + r
		UiAccessibility.set_tip(row, tip)
	_empty.visible = live.is_empty()


func _make_tile(offer: Dictionary) -> TradeOfferCard:
	var id: int = int(offer["id"])
	var card := TradeOfferCard.new()
	_list.add_child(card)
	_list.move_child(card, _empty.get_index())
	_tiles[id] = card
	card.setup(offer, _take.bind(id), dismiss.bind(id), _take_all.bind(id))
	return card


## Red x: withdraw your own offer, or hide a rival's offer from the board.
func dismiss(id: int) -> void:
	var offer: Dictionary = Game.trade_offer(id)
	if not offer.is_empty() and String(offer["owner"]) == Game.PLAYER_TOWN:
		Game.cancel_trade_offer(id, Game.PLAYER_TOWN)
	else:
		dismissed[id] = true
	refresh()


## Take every lot of a rival's offer the player can afford (issue #141 Take All).
func _take_all(id: int) -> void:
	var offer: Dictionary = Game.trade_offer(id)
	if offer.is_empty() or String(offer["owner"]) == Game.PLAYER_TOWN:
		refresh()
		return
	var lots: int = Game.take_trade_all(id)
	if lots <= 0:
		_say("No lot could be taken")
	else:
		_say_success("Took %d lot%s" % [lots, "" if lots == 1 else "s"])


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
		UiJuice.reject((_tiles[id] as TradeOfferCard).button)
		_say(reason)
		return
	if not Game.take_trade_lot(id):
		_say("That lot could not be taken")


## Both parties' bonuses landed: confirmation chime + toast (market v3).
func _on_trade_completed(_offer_id: int, seller_town_id: String, taker_town_id: String,
		seller_bonus: int, taker_bonus: int) -> void:
	var player_id: String = Game.player_town().id if Game.player_town() != null else ""
	if taker_town_id != player_id and seller_town_id != player_id:
		return
	var mine: int = taker_bonus if taker_town_id == player_id else seller_bonus
	Sfx.confirm()
	_say_success("Trade complete! +%s" % Currency.format(mine) if mine > 0 else "Trade complete!")


func _on_lot_taken(offer: Dictionary, buyer_owner: String, _give: String,
		_give_amount: float, _want: String, _want_amount: float) -> void:
	var id: int = int(offer["id"])
	var bought: bool = buyer_owner == Game.PLAYER_TOWN
	if not _tiles.has(id) or not (bought or String(offer["owner"]) == Game.PLAYER_TOWN):
		return
	var card: TradeOfferCard = _tiles[id]
	if bought:
		PurchaseFeedback.play(self, PurchaseFeedback.center(card.button))
	_fade_out(id, true)
	if int(offer["lots_left"]) > 0:
		var next: TradeOfferCard = _make_tile(offer)
		_list.move_child(next, card.get_index() + 1)


func _fade_out(id: int, accepted: bool = false) -> void:
	var card: TradeOfferCard = _tiles[id]
	_tiles.erase(id)
	card.close(accepted)


func _say(text: String) -> void:
	_show_status(text, UiTheme.RED, false)


## Confirmation style: green/gold with a short coin sparkle, not an error.
func _say_success(text: String) -> void:
	_show_status(text, UiTheme.GREEN, true)


func _show_status(text: String, color: Color, success: bool) -> void:
	_status.text = text
	_status.visible = true
	_status.add_theme_color_override("font_color", color)
	_status_timer = 2.5
	if success:
		UiJuice.success(_status)

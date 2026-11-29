extends Control
## Right-edge vertical trade board (GDD section 7). One tile per live offer:
## what you get, what you pay, the ratio, the seller's trader level and lots
## left. Click a rival's tile to buy one lot; click your own to withdraw.
## Lots bounce, resource icons fly to the top-bar chips and Sfx.trade() chimes.

signal place_trade_pressed

var top_bar: Control
var _list: VBoxContainer
var _count: Label
var _status: Label
var _empty: Label
var _tiles: Dictionary = {}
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
	var hs := UiTheme.box(UiTheme.PANEL, UiTheme.BORDER, 1)
	hs.content_margin_left = 8
	hs.content_margin_right = 6
	hs.content_margin_top = 4
	hs.content_margin_bottom = 4
	head.add_theme_stylebox_override("panel", hs)
	col.add_child(head)
	var hrow := HBoxContainer.new()
	head.add_child(hrow)
	var title := Label.new()
	title.text = "Trade Board"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 14)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(title)
	_count = Label.new()
	_count.name = "Count"
	_count.add_theme_font_size_override("font_size", 12)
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
	Game.match_started.connect(_on_match_started)
	refresh()


func _exit_tree() -> void:
	if Game.trade_board_changed.is_connected(refresh):
		Game.trade_board_changed.disconnect(refresh)
	if Game.trade_lot_taken.is_connected(_on_lot_taken):
		Game.trade_lot_taken.disconnect(_on_lot_taken)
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
	var live: Dictionary = {}
	for offer: Dictionary in Game.trade_offers:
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


func _make_tile(offer: Dictionary) -> void:
	var id: int = int(offer["id"])
	var b := Button.new()
	b.name = "Offer%d" % id
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 74)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.add_theme_stylebox_override("normal", _tile_box(false))
	b.add_theme_stylebox_override("hover", _tile_box(true))
	b.add_theme_stylebox_override("pressed", _tile_box(true))
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 8
	col.offset_right = -8
	col.offset_top = 4
	col.offset_bottom = -4
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var get_row := _pair_row("GET", UiTheme.GOLD, offer["give"])
	col.add_child(get_row["row"])
	var pay_row := _pair_row("PAY", UiTheme.AMBER, offer["want"])
	col.add_child(pay_row["row"])
	var meta := HBoxContainer.new()
	meta.add_theme_constant_override("separation", 4)
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(meta)
	var ratio := Label.new()
	ratio.add_theme_font_size_override("font_size", 10)
	ratio.add_theme_color_override("font_color", UiTheme.GOLD)
	meta.add_child(ratio)
	var mid := Label.new()
	mid.add_theme_font_size_override("font_size", 10)
	mid.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.65))
	mid.text = " · "
	meta.add_child(mid)
	var seller := Label.new()
	seller.add_theme_font_size_override("font_size", 10)
	seller.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.8))
	seller.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seller.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	meta.add_child(seller)
	var lots := Label.new()
	lots.add_theme_font_size_override("font_size", 10)
	lots.add_theme_color_override("font_color", UiTheme.GOLD)
	lots.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meta.add_child(lots)
	_tiles[id] = {
		"button": b,
		"get_amount": get_row["amount"],
		"pay_amount": pay_row["amount"],
		"get_icon": get_row["icon"],
		"pay_icon": pay_row["icon"],
		"ratio": ratio,
		"seller": seller,
		"lots": lots,
	}
	b.pressed.connect(func() -> void: _take(id))
	_list.add_child(b)
	_update_tile(id, offer)


func _pair_row(tag: String, colour: Color, resource: String) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag_label := Label.new()
	tag_label.text = tag
	tag_label.add_theme_font_size_override("font_size", 9)
	tag_label.add_theme_color_override("font_color", colour)
	tag_label.custom_minimum_size.x = 26
	row.add_child(tag_label)
	var icon := TextureRect.new()
	icon.texture = UiTheme.icon(resource)
	icon.custom_minimum_size = Vector2(16, 16)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var amount := Label.new()
	amount.add_theme_font_size_override("font_size", 12)
	amount.add_theme_color_override("font_color", UiTheme.TEXT)
	amount.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(amount)
	return {"row": row, "icon": icon, "amount": amount}


func _update_tile(id: int, offer: Dictionary) -> void:
	if not _tiles.has(id):
		return
	var tile: Dictionary = _tiles[id]
	var give: String = String(offer["give"])
	var want: String = String(offer["want"])
	var lots_left: int = int(offer["lots_left"])
	var own: bool = String(offer["owner"]) == Game.PLAYER_TOWN
	(tile["get_amount"] as Label).text = "%d %s" % [int(offer["give_per_lot"]), give]
	(tile["pay_amount"] as Label).text = "%d %s" % [int(offer["want_per_lot"]), want]
	(tile["get_icon"] as TextureRect).texture = UiTheme.icon(give)
	(tile["pay_icon"] as TextureRect).texture = UiTheme.icon(want)
	(tile["ratio"] as Label).text = "%d:%d" % [int(offer["ratio_g"]), int(offer["ratio_w"])]
	(tile["seller"] as Label).text = "Yours" if own else String(Game.owner_name(String(offer["owner"]))).replace("The ", "")
	(tile["lots"] as Label).text = "%d lot%s" % [lots_left, "" if lots_left == 1 else "s"]
	var b: Button = tile["button"]
	b.add_theme_stylebox_override("normal", _tile_box(false, own))
	b.add_theme_stylebox_override("hover", _tile_box(true, own))
	b.add_theme_stylebox_override("pressed", _tile_box(true, own))
	if own:
		b.tooltip_text = "Your offer: %d %s for %d %s (%d lots left).\nClick to withdraw the unsold lots." % [
			int(offer["give_amount"]), give, int(offer["want_amount"]), want, lots_left]
	else:
		b.tooltip_text = "Buy one lot: pay %d %s, get %d %s.\n%d of %d lots left · %s L%d" % [
			int(offer["want_per_lot"]), want, int(offer["give_per_lot"]), give,
			lots_left, int(offer["lots_total"]), Game.owner_name(String(offer["owner"])), int(offer["trader_level"])]


func _tile_box(hover: bool, own: bool = false) -> StyleBoxFlat:
	var fill: Color = UiTheme.HOVER if hover else Color(0.086, 0.106, 0.137, 0.96)
	var border: Color = UiTheme.GOLD if hover else (Color(UiTheme.GOLD, 0.55) if own else UiTheme.BORDER)
	var sb := UiTheme.box(fill, border, 1, 8)
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	return sb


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
	if Game.take_trade_lot(id):
		Sfx.trade()
	else:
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

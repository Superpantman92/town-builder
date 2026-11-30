class_name TradeOfferCard
extends TradeCardMotion
## A lot's terms from the player's perspective.

var _seller: Label
var _lots: Label
var _give: Label
var _get: Label
var _bonus: Label
var _content: VBoxContainer
var _give_icon: TextureRect
var _get_icon: TextureRect
var take_all_button: Button


func setup(offer: Dictionary, take: Callable, dismiss: Callable, take_all: Callable = Callable()) -> void:
	name = "TradeCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	button = Button.new()
	button.name = "Offer%d" % int(offer["id"])
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var own: bool = String(offer["owner"]) == Game.PLAYER_TOWN
	var fill: Color = Color("#272219") if own else UiTheme.FILL
	button.add_theme_stylebox_override("normal", _face_box(fill))
	button.add_theme_stylebox_override("hover", _face_box(fill.lightened(0.07)))
	button.add_theme_stylebox_override("pressed", _face_box(UiTheme.PRESSED))
	button.add_theme_stylebox_override("disabled", _face_box(fill.darkened(0.25)))
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(button)
	var content := VBoxContainer.new()
	_content = content
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = UiTheme.GAP
	content.offset_right = -UiTheme.GAP
	content.offset_top = 6
	content.offset_bottom = -6
	content.add_theme_constant_override("separation", 3)
	button.add_child(content)
	content.minimum_size_changed.connect(_fit_height)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", UiTheme.GAP)
	content.add_child(heading)
	_seller = _label(heading, 14, UiTheme.TEXT)
	_seller.add_theme_font_override("font", UiTheme.semibold())
	_seller.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seller.name = "Offerer"
	_lots = _label(heading, 12, UiTheme.MUTED)
	_lots.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_lots.name = "Lots"
	dismiss_button = Button.new()
	dismiss_button.name = "Dismiss"
	dismiss_button.focus_mode = Control.FOCUS_NONE
	dismiss_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dismiss_button.theme_type_variation = "TextLink"
	dismiss_button.custom_minimum_size = Vector2(24, 22)
	UiTheme.set_button_icon(dismiss_button, "close", 10)
	heading.add_child(dismiss_button)
	var give_row: HBoxContainer = _term_row(content)
	_give_icon = give_row.get_child(0)
	_give = _label(give_row, 13, UiTheme.MUTED)
	_give.name = "Give"
	var get_row: HBoxContainer = _term_row(content)
	_get_icon = get_row.get_child(0)
	_get = _label(get_row, 13, UiTheme.TEXT)
	_get.name = "Get"
	for term: Label in [_give, _get]:
		term.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		term.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		term.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bonus = _label(content, 12, UiTheme.GOLD_LIGHT)
	_bonus.name = "Bonus"
	take_all_button = Button.new()
	take_all_button.name = "TakeAll"
	take_all_button.focus_mode = Control.FOCUS_NONE
	take_all_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	take_all_button.theme_type_variation = "TextLink"
	take_all_button.text = "Take all"
	take_all_button.tooltip_text = "Take every lot you can afford"
	take_all_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	content.add_child(take_all_button)
	if take_all.is_valid():
		take_all_button.pressed.connect(_activate.bind(take_all, take_all_button))
	button.pressed.connect(_activate.bind(take, button))
	dismiss_button.pressed.connect(_activate.bind(dismiss, dismiss_button))
	update_offer(offer)
	open()


func update_offer(offer: Dictionary) -> void:
	var owner: String = String(offer["owner"])
	var own: bool = owner == Game.PLAYER_TOWN
	var give: String = String(offer["give"])
	var lots: int = int(offer["lots_left"])
	var accepts: Array[Dictionary] = TradeBoard.accepts_of(offer)
	var ask_res: String = String(accepts[0]["res"]) if not accepts.is_empty() else String(offer.get("want", "gold"))
	var ask_amt: float = float(accepts[0]["per_lot"]) if not accepts.is_empty() else float(offer.get("want_per_lot", 0.0))
	var offered: String = _amount_text(give, float(offer["give_per_lot"]))
	var asked: String = _amount_text(ask_res, ask_amt)
	if not own and accepts.size() > 1:
		var parts: PackedStringArray = []
		for a: Dictionary in accepts:
			parts.append(_amount_text(String(a["res"]), float(a["per_lot"])))
		asked = " or ".join(parts)
	_seller.text = _offerer_text(offer, own)
	_lots.text = "%d lot%s" % [lots, "" if lots == 1 else "s"]
	_give.text = "Give " + (offered if own else asked)
	_get.text = "Get " + (asked if own else offered)
	_give_icon.texture = UiTheme.icon(give if own else ask_res) if own or accepts.size() <= 1 else UiTheme.icon("trader")
	_get_icon.texture = UiTheme.icon(ask_res if own else give)
	var bonus: int = _bonus_you(offer, own)
	_bonus.visible = bonus > 0
	_bonus.text = "Bonus +%s" % ResourceChip.gold_text(bonus) if _bonus.visible else ""
	dismiss_button.tooltip_text = "Withdraw your offer" if own else "Hide this offer"
	if take_all_button != null:
		take_all_button.visible = not own and lots > 1
	_fit_height()
	var expiry: String = "No expiry"
	if own:
		button.tooltip_text = "%s for %s (%d lots left)\n%s\nClick to withdraw the unsold lots." % [
			_amount_text(give, float(offer["give_amount"])), asked, lots, expiry]
	else:
		var reason: String = TradeBoard.buy_block_reason(offer, Game.player_town(), Game.town(String(offer["town_id"])))
		button.disabled = reason != ""
		if take_all_button != null:
			take_all_button.disabled = reason != ""
		button.tooltip_text = "Take one lot\n%s\n%s\n%d of %d lots left · %s L%d\n%s" % [
			_give.text, _get.text, lots, int(offer["lots_total"]), _seller.text, int(offer.get("trader_level", 1)), expiry]
		if reason.begins_with("Not enough gold"):
			reason = "Not enough gold for this lot"
		button.tooltip_text = UiTheme.action_tooltip(reason, button.tooltip_text)


func _fit_height() -> void:
	custom_minimum_size.y = _content.get_combined_minimum_size().y + 12.0


static func _term_row(parent: VBoxContainer) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(UiTheme.icon_rect("trader", 16))
	parent.add_child(row)
	return row


## "Bank", "Your offer", or the offering town's name.
static func _offerer_text(offer: Dictionary, own: bool) -> String:
	if TradeBoard.is_bank(offer):
		return "Bank"
	if own:
		return "Your offer"
	var town: Town = Game.town(String(offer.get("town_id", "")))
	if town != null:
		return town.display_name
	return Game.owner_name(String(offer.get("owner", "")))


## Whole-gold bonus the player earns when this offer completes (both parties
## earn one; Bank offers pay none).
static func _bonus_you(offer: Dictionary, own: bool) -> int:
	if TradeBoard.is_bank(offer):
		return 0
	var viewer: Town = Game.player_town()
	var lv: int = viewer.level("market") if viewer != null else 0
	return TradeBoard.bonus_gold(offer, lv) if own else TradeBoard.taker_bonus_gold(offer, lv)


func _activate(action: Callable, source: Button) -> void:
	if can_activate() and not source.disabled:
		action.call()


static func _label(parent: Container, px: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)
	return label


static func _face_box(fill: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = UiTheme.box(fill)
	box.set_content_margin_all(0)
	return box


static func _amount_text(resource: String, amount: float) -> String:
	return ResourceChip.gold_text(amount) if resource == "gold" else Currency.amount_text(resource, amount)

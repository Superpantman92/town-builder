class_name LordFeed
extends VBoxContainer
## Issue #173: the lords' message feed (left edge) and the proposal card for
## treaties an AI lord offers the player (Accept / Decline / Counter, with the
## deadline counting down). Reads Game.voice.feed and Game.treaties.pending.

## Lines stay this many game seconds.
const SHOW_S := 30.0
const MAX_LINES := 4

var card: PanelContainer
var _card_title: Label
var _card_text: Label
var _card_deadline: Label
var _card_crest: TextureRect
var _lines: VBoxContainer
var _answer_text: Label
var _shown_proposal: int = -1
var _shown_lines: String = ""
## Issue #191: shared joint-attack countdown under the card.
var _joint_label: Label
var _counter_btn: Button
## Issue #232: one lord trade offer as a single line with Accept / Decline.
var deal_row: PanelContainer
var _deal_text: Label
var _deal_id: int = -1
var _declined: Dictionary = {}


func _ready() -> void:
	name = "LordFeed"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	card = PanelContainer.new()
	card.name = "ProposalCard"
	card.theme_type_variation = "Card"
	add_child(card)
	var col := VBoxContainer.new()
	card.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_card_crest = _crest(head, 28)
	_card_title = Label.new()
	_card_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_card_title.theme_type_variation = "Heading"
	_card_title.add_theme_font_size_override("font_size", 15)
	head.add_child(_card_title)
	_card_text = Label.new()
	_card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_card_text)
	_card_deadline = Label.new()
	_card_deadline.add_theme_font_size_override("font_size", UiTheme.CAPTION_TEXT)
	_card_deadline.add_theme_color_override("font_color", UiTheme.AMBER)
	col.add_child(_card_deadline)
	var row := HFlowContainer.new()
	col.add_child(row)
	for a: Array in [["Accept", "accept", "Agree to the deal"], ["Decline", "decline", "Refuse (relations -3)"],
			["Counter", "counter", "Ask for better terms; the lord judges your counter at once"]]:
		var b := Button.new()
		b.name = String(a[0])
		b.text = String(a[0])
		b.tooltip_text = String(a[2])
		b.focus_mode = Control.FOCUS_NONE
		var answer: String = String(a[1])
		b.pressed.connect(func() -> void: answer_current(answer))
		row.add_child(b)
	card.hide()
	_counter_btn = row.get_node("Counter")
	_build_deal_row()
	_joint_label = Label.new()
	_joint_label.name = "JointCountdown"
	_joint_label.add_theme_color_override("font_color", UiTheme.GOLD)
	_joint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_joint_label.add_theme_constant_override("outline_size", 4)
	_joint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_joint_label)
	_answer_text = Label.new()
	_answer_text.add_theme_font_size_override("font_size", UiTheme.CAPTION_TEXT)
	_answer_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_answer_text.hide()
	add_child(_answer_text)
	_lines = VBoxContainer.new()
	_lines.name = "Lines"
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lines)


func _build_deal_row() -> void:
	deal_row = PanelContainer.new()
	deal_row.name = "DealRow"
	deal_row.theme_type_variation = "Card"
	add_child(deal_row)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	deal_row.add_child(row)
	_deal_text = Label.new()
	_deal_text.name = "DealText"
	_deal_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deal_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_deal_text)
	for a: Array in [["Accept", accept_deal], ["Decline", decline_deal]]:
		var b := Button.new()
		b.name = "Deal" + String(a[0])
		b.text = String(a[0])
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(a[1])
		row.add_child(b)
	deal_row.hide()


## Issue #232: the lord trade offer the player can take one lot of now, or
## {}. Offers the player declined are skipped.
static func deal_for_player(declined: Dictionary = {}) -> Dictionary:
	var me: Town = Game.player_town()
	if me == null or not Game.campaign.allows("market"):
		return {}
	for offer: Dictionary in Game.trade_offers:
		var owner: String = String(offer.get("owner", ""))
		if owner == Game.PLAYER_TOWN or owner == "" or TradeBoard.is_guild(offer) or TradeBoard.is_bank(offer) \
				or declined.has(int(offer.get("id", -1))):
			continue
		var seller: Town = Game.town(String(offer.get("town_id", "")))
		if TradeBoard.buy_block_reason(offer, me, seller) == "":
			return offer
	return {}


## One line: "Baron offers 20 wood for 10 stone".
static func deal_text(offer: Dictionary) -> String:
	var me: Town = Game.player_town()
	var seller: Town = Game.town(String(offer.get("town_id", "")))
	var pay: Dictionary = TradeBoard.affordable_accept(offer, me, seller) if me != null else {}
	if pay.is_empty():
		pay = {"res": String(offer.get("want", "")), "per_lot": int(offer.get("want_per_lot", 0))}
	return "%s offers %s for %s" % [Game.owner_name(String(offer.get("owner", ""))),
		Currency.amount_text(String(offer.get("give", "")), float(offer.get("give_per_lot", 0))),
		Currency.amount_text(String(pay["res"]), float(pay["per_lot"]))]


func accept_deal() -> bool:
	var ok: bool = _deal_id >= 0 and Game.take_trade_lot(_deal_id)
	_declined[_deal_id] = true
	refresh()
	return ok


func decline_deal() -> void:
	if _deal_id >= 0:
		_declined[_deal_id] = true
	refresh()


func _refresh_deal() -> void:
	var offer: Dictionary = deal_for_player(_declined)
	deal_row.visible = not offer.is_empty()
	_deal_id = int(offer.get("id", -1))
	if not offer.is_empty():
		_deal_text.text = deal_text(offer)


## Lord colour (the minimap's: player blue, else the town colour).
static func _color(owner: String) -> Color:
	return MapOverlay.owner_color(owner)


func _crest(parent: Control, px: int) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = UiTheme.icon("crest")
	tr.custom_minimum_size = Vector2(px, px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	return tr


## The proposal on the card, or {}.
func current_proposal() -> Dictionary:
	for p: Dictionary in Game.treaties.pending:
		if String(p["to"]) == Game.PLAYER_TOWN:
			return p
	return {}


func answer_current(answer: String) -> Dictionary:
	var p: Dictionary = current_proposal()
	if p.is_empty():
		return {}
	var r: Dictionary = Game.answer_proposal(int(p["id"]), answer)
	_answer_text.text = String(r.get("text", ""))
	_answer_text.show()
	refresh()
	return r


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	_refresh_deal()
	var p: Dictionary = current_proposal()
	card.visible = not p.is_empty()
	if not p.is_empty():
		var from: String = String(p["from"])
		if int(p["id"]) != _shown_proposal:
			_shown_proposal = int(p["id"])
			_answer_text.hide()
			var kind: String = String(p.get("kind", ""))
			_card_title.text = ("%s begs for aid" if kind == "aid" else "%s: attack together?" if kind == "joint_op"
				else "%s demands your fealty" if kind == "fealty" else "%s proposes") % Game.owner_name(from)
			_counter_btn.visible = kind not in ["aid", "joint_op", "fealty"]
			_card_title.add_theme_color_override("font_color", _color(from))
			_card_crest.modulate = _color(from)
			var text: String = String(p["text"])
			_card_text.text = text.left(1).to_upper() + text.substr(1)
		_card_deadline.text = "Answer within %ds" % maxi(0, ceili(float(p["expires"]) - Game.clock))
	var jl: PackedStringArray = []
	for o: Dictionary in Game.player_joint_ops():
		var ally: String = String(o["b"]) if String(o["a"]) == Game.PLAYER_TOWN else String(o["a"])
		jl.append("Joint attack with %s on %s: %s" % [Game.owner_name(ally), Game._op_place(o), Game.format_clock(Game.joint_countdown(o))])
	_joint_label.text = "\n".join(jl)
	_joint_label.visible = not jl.is_empty()
	var shown: Array[Dictionary] = []
	for m: Dictionary in Game.voice.feed:
		if String(m["kind"]).begins_with("campaign_") and Game.campaign.story_skipped:
			continue
		if Game.clock - float(m["t"]) <= SHOW_S:
			shown.append(m)
	while shown.size() > MAX_LINES:
		shown.pop_front()
	var key: String = ""
	for m: Dictionary in shown:
		key += "%d:%s:%s|" % [int(float(m["t"]) * 10.0), String(m["owner"]), String(m["kind"])]
	if key == _shown_lines:
		return
	_shown_lines = key
	for c: Node in _lines.get_children():
		_lines.remove_child(c)
		c.queue_free()
	for m: Dictionary in shown:
		_lines.add_child(_line_row(m))


func _line_row(m: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "Card"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(row)
	var owner: String = String(m["owner"])
	var crest: TextureRect = _crest(row, 22)
	crest.modulate = _color(owner)
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("normal_font_size", UiTheme.SMALL_TEXT)
	l.text = "[color=#%s][b]%s:[/b][/color] %s" % [_color(owner).to_html(false), Game.owner_name(owner), String(m["text"])]
	row.add_child(l)
	if String(m["kind"]).begins_with("campaign_"):
		var skip := Button.new()
		skip.name = "SkipStory"
		skip.text = "Skip story"
		skip.theme_type_variation = "TextLink"
		skip.size_flags_horizontal = Control.SIZE_SHRINK_END
		skip.pressed.connect(func() -> void:
			Game.campaign.story_skipped = true
			refresh())
		column.add_child(skip)
	return panel

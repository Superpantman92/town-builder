class_name ArmyCards
extends VBoxContainer
## Issue #191: easy army management. One card per formed army of the player:
## drag a unit stack onto another card (mouse or touch), or pick a count on
## the slider and "Move to army ▾"; Split half / Split off the picked count;
## "Merge into ▾"; and a "Rally" toggle (new recruits join the rally army,
## else the home army). Armies away from home only trade troops with armies
## standing at the same place (Game.transfer_block_reason).

var _dirty: bool = true
var _status: Label


func _ready() -> void:
	name = "ArmyCards"
	add_theme_constant_override("separation", 6)
	Game.armies_changed.connect(mark_dirty)
	Game.army_removed.connect(func(_id: int) -> void: mark_dirty())
	Game.army_sent.connect(func(_a: Army) -> void: mark_dirty())
	Game.training_finished.connect(func(_t: String, _u: String, _c: int) -> void: mark_dirty())


func mark_dirty() -> void:
	_dirty = true


func _process(_delta: float) -> void:
	if _dirty and is_visible_in_tree():
		rebuild()


func player_armies() -> Array[Army]:
	var out: Array[Army] = []
	for a: Army in Game.armies_of(Game.PLAYER_TOWN):
		if a.name != "":
			out.append(a)
	return out


func rebuild() -> void:
	_dirty = false
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_size_override("font_size", 11)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for a: Army in player_armies():
		add_child(_card(a))
	add_child(_status)


func say(text: String) -> void:
	if _status != null:
		_status.text = text


## Moves `count` of `unit` from army `src` to `dst`; the UI's single path.
func move(src: int, dst: int, unit: String, count: int) -> bool:
	var reason: String = Game.transfer_block_reason(src, dst, unit, count)
	if reason != "":
		say(reason)
		return false
	var ok: bool = Game.transfer_units(src, dst, {unit: count})
	say("Moved %d %s" % [count, String(Defs.unit(unit).get("name", unit))] if ok else "Can't move")
	mark_dirty()
	return ok


func _card(a: Army) -> Control:
	var card := DropCard.new()
	card.army_id = a.id
	card.owner_cards = self
	card.name = "Card%d" % a.id
	card.theme_type_variation = "Card"
	var col := VBoxContainer.new()
	card.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := Label.new()
	var here: Town = Game.site(a.location())
	title.text = "%s · %d · %s" % [a.name, a.size(), here.display_name if here != null else a.order_name()]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var t: Town = Game.town(a.origin)
	var rally := CheckButton.new()
	rally.name = "Rally"
	rally.text = "Rally"
	rally.focus_mode = Control.FOCUS_NONE
	rally.tooltip_text = "Set as rally army: new recruits join it (else the home army)"
	rally.button_pressed = t != null and t.rally_army == a.id
	rally.toggled.connect(func(on: bool) -> void:
		Game.set_rally_army(a.origin, a.id if on else -1)
		mark_dirty())
	head.add_child(rally)
	var tools := HFlowContainer.new()
	col.add_child(tools)
	var half := _btn(tools, "Split half", "Split half of every stack into a new army", func() -> void:
		var na: Army = Game.split_half(a.id)
		say("Split into %s" % na.name if na != null else "Can't split (army cap or too small)")
		mark_dirty())
	half.name = "SplitHalf"
	var partners: Array[Army] = Game.transfer_partners(a.id)
	var merge := OptionButton.new()
	merge.name = "MergeInto"
	merge.focus_mode = Control.FOCUS_NONE
	merge.tooltip_text = "Merge this army into another standing at the same place"
	merge.add_item("Merge into ▾")
	for p: Army in partners:
		merge.add_item(p.name)
	merge.disabled = partners.is_empty()
	merge.item_selected.connect(func(i: int) -> void:
		if i > 0:
			say("Merged" if Game.merge_armies(a.id, partners[i - 1].id) else "Can't merge")
			mark_dirty())
	tools.add_child(merge)
	for u: String in a.units:
		col.add_child(_stack_row(a, u, partners))
	return card


func _stack_row(a: Army, u: String, partners: Array[Army]) -> Control:
	var row := HBoxContainer.new()
	row.name = "Stack_%s" % u
	var n: int = int(a.units[u])
	var lbl := StackLabel.new()
	lbl.army_id = a.id
	lbl.unit = u
	lbl.text = "%d %s" % [n, String(Defs.unit(u).get("name", u))]
	lbl.tooltip_text = "Drag onto another army card to move the picked count"
	lbl.custom_minimum_size = Vector2(110, 28)
	lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	lbl.mouse_default_cursor_shape = Control.CURSOR_DRAG
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.name = "Count"
	slider.min_value = 1
	slider.max_value = maxi(n, 1)
	slider.step = 1
	slider.value = maxi(n / 2, 1)
	slider.custom_minimum_size = Vector2(90, 28)
	slider.tooltip_text = "How many to move or split off"
	row.add_child(slider)
	lbl.slider = slider
	var cnt := Label.new()
	cnt.text = str(int(slider.value))
	slider.value_changed.connect(func(v: float) -> void: cnt.text = str(int(v)))
	row.add_child(cnt)
	var to := OptionButton.new()
	to.name = "MoveTo"
	to.focus_mode = Control.FOCUS_NONE
	to.tooltip_text = "Move the picked count to another army at the same place"
	to.add_item("Move to army ▾")
	for p: Army in partners:
		to.add_item(p.name)
	to.disabled = partners.is_empty()
	to.item_selected.connect(func(i: int) -> void:
		if i > 0:
			move(a.id, partners[i - 1].id, u, int(slider.value)))
	row.add_child(to)
	_btn(row, "Split", "Split the picked count off into a new army", func() -> void:
		var na: Army = Game.split_army(a.id, {u: int(slider.value)})
		say("Split into %s" % na.name if na != null else "Can't split (army cap, or it would empty the army)")
		Game.armies_changed.emit())
	return row


func _btn(parent: Control, text: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 28)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## A unit stack you can drag (mouse, or touch emulated as mouse).
class StackLabel:
	extends Label
	var army_id: int = -1
	var unit: String = ""
	var slider: HSlider

	func _get_drag_data(_at: Vector2) -> Variant:
		var count: int = int(slider.value) if slider != null else 1
		var preview := Label.new()
		preview.text = "%d %s" % [count, String(Defs.unit(unit).get("name", unit))]
		set_drag_preview(preview)
		return {"kind": "army_stack", "army": army_id, "unit": unit, "count": count}


## An army card that accepts dropped stacks.
class DropCard:
	extends PanelContainer
	var army_id: int = -1
	var owner_cards: ArmyCards

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Dictionary and String((data as Dictionary).get("kind", "")) == "army_stack" \
			and int(data["army"]) != army_id \
			and Game.transfer_block_reason(int(data["army"]), army_id, String(data["unit"]), int(data["count"])) == ""

	func _drop_data(_at: Vector2, data: Variant) -> void:
		owner_cards.move(int(data["army"]), army_id, String(data["unit"]), int(data["count"]))

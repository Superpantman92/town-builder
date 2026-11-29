extends PanelContainer
## Army picker (C2): Raid / Capture from a town card, or Intercept an enemy
## army. One row per free army (plus the garrison for Raid / Capture) with
## ETA and a Favourable / Even / Risky band; click a row, then Send.

signal sent(army: Army)

var kind: String = "raid"
var target: String = ""
var enemy_id: int = -1
var options: Array[Dictionary] = []
var picked: int = -1
var _title: Label
var _list: VBoxContainer
var _send: Button
var _burn: CheckBox
var _group := ButtonGroup.new()


func _ready() -> void:
	name = "ArmyPicker"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -220
	offset_right = 220
	offset_top = -230
	offset_bottom = -60
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var col := VBoxContainer.new()
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", UiTheme.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var close := Button.new()
	UiTheme.set_button_icon(close, "close")
	close.tooltip_text = "Cancel (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	head.add_child(close)
	_list = VBoxContainer.new()
	_list.name = "Options"
	col.add_child(_list)
	_burn = CheckBox.new()
	_burn.text = "Burn fields"
	_burn.tooltip_text = "Raids set looted fields on fire (output 0 until repaired)"
	_burn.focus_mode = Control.FOCUS_NONE
	col.add_child(_burn)
	_send = Button.new()
	_send.name = "Send"
	_send.theme_type_variation = "GoldButton"
	_send.text = "Send"
	_send.tooltip_text = "Send the picked army (Enter)"
	_send.focus_mode = Control.FOCUS_NONE
	_send.pressed.connect(confirm)
	col.add_child(_send)
	hide()


func open(p_kind: String, p_target: String, p_enemy: int = -1) -> void:
	kind = p_kind
	target = p_target
	enemy_id = p_enemy
	var s: Town = Game.site(target)
	var where: String = s.display_name if s != null else "the road"
	_title.text = {"raid": "Raid %s", "capture": "Capture %s", "intercept": "Intercept on %s"}[kind] % where
	if kind == "intercept":
		var e: Army = Game.army(enemy_id)
		_title.text = "Intercept %s" % (e.name if e != null and e.name != "" else "the enemy army")
	_burn.visible = kind == "raid"
	# A fresh choice per open: the checkbox mirrors the army that will be
	# picked, and unchecking it must be able to turn burn off again.
	_burn.button_pressed = false
	options = ActionCatalog.picker_options(kind, target, enemy_id)
	for c: Node in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	picked = -1
	for i: int in options.size():
		var o: Dictionary = options[i]
		var b := Button.new()
		b.name = "Option%d" % i
		b.toggle_mode = true
		b.button_group = _group
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var reason: String = String(o.get("reason", ""))
		b.text = "%s · ETA %s · %s" % [o["label"], Game.format_clock(ceilf(float(o["eta"]))), o["band"]]
		b.disabled = reason != ""
		b.tooltip_text = reason if reason != "" else "Outcome estimate: %s" % o["band"]
		var band_col: Color = {"Favourable": UiTheme.GREEN, "Even": UiTheme.AMBER, "Risky": UiTheme.RED}.get(o["band"], UiTheme.TEXT)
		b.add_theme_color_override("font_color", band_col)
		b.pressed.connect(func() -> void: pick(i))
		_list.add_child(b)
		if picked < 0 and reason == "":
			picked = i
			b.set_pressed_no_signal(true)
	if options.is_empty():
		var l := Label.new()
		l.text = "No army available"
		l.add_theme_color_override("font_color", UiTheme.RED)
		_list.add_child(l)
	_send.disabled = picked < 0
	show()


func pick(i: int) -> void:
	picked = i
	_send.disabled = picked < 0


## "Send (Enter)" in the tooltip is a real binding while the picker is open.
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if k.pressed and not k.echo and (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER):
		confirm()
		get_viewport().set_input_as_handled()


func confirm() -> Army:
	if picked < 0 or picked >= options.size():
		return null
	if kind == "intercept" and not Game.army_visible(Game.army(enemy_id), Game.PLAYER_TOWN):
		hide()
		return null
	var a: Army = ActionCatalog.send_picked(kind, target, options[picked])
	if a != null:
		if kind == "raid":
			Game.set_burn_fields(a.id, _burn.button_pressed)
		if int(options[picked]["army"]) >= 0 and kind != "intercept":
			AlertBus.notify_launch(a)
		hide()
		sent.emit(a)
	return a

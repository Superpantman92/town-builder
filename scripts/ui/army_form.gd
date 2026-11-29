extends PanelContainer
## New Army / Split form: one slider per unit type, Confirm / Cancel.
## Goes through Game.create_army / Game.split_army.

signal formed(army: Army)

## "new" or "split".
var mode: String = "new"
var army_id: int = -1
var _sliders: Dictionary = {}
var _col: VBoxContainer


func _ready() -> void:
	name = "ArmyForm"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -180
	offset_right = 180
	offset_top = -150
	offset_bottom = 90
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	_col = VBoxContainer.new()
	add_child(_col)
	hide()


func open(p_mode: String, p_army: int = -1) -> void:
	mode = p_mode
	army_id = p_army
	for c: Node in _col.get_children():
		_col.remove_child(c)
		c.queue_free()
	_sliders.clear()
	var a: Army = Game.army(army_id)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	title.text = "New Army" if mode == "new" or a == null else "Split %s" % a.name
	_col.add_child(title)
	var source: Dictionary = Game.player_town().units if mode == "new" or a == null else a.units
	for u: String in Defs.unit_order:
		if int(source.get(u, 0)) <= 0:
			continue
		var row := HBoxContainer.new()
		_col.add_child(row)
		var l := Label.new()
		l.custom_minimum_size.x = 130
		row.add_child(l)
		var s := HSlider.new()
		s.name = "Slider_" + u
		s.min_value = 0
		s.max_value = int(source[u])
		s.step = 1
		s.value = int(source[u]) if mode == "new" else 0
		s.custom_minimum_size.x = 160
		s.focus_mode = Control.FOCUS_NONE
		s.value_changed.connect(func(val: float) -> void: l.text = "%s %d" % [Defs.unit(u)["name"], int(val)])
		l.text = "%s %d" % [Defs.unit(u)["name"], int(s.value)]
		row.add_child(s)
		_sliders[u] = s
	var row2 := HBoxContainer.new()
	_col.add_child(row2)
	var ok := Button.new()
	ok.name = "Confirm"
	ok.theme_type_variation = "GoldButton"
	ok.text = "Confirm"
	ok.tooltip_text = "Form the army"
	ok.focus_mode = Control.FOCUS_NONE
	ok.pressed.connect(confirm)
	row2.add_child(ok)
	var cancel := Button.new()
	cancel.name = "Cancel"
	cancel.text = "Cancel"
	cancel.tooltip_text = "Cancel (Esc)"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(hide)
	row2.add_child(cancel)
	show()


func units() -> Dictionary:
	var out: Dictionary = {}
	for u: String in _sliders:
		var n: int = int((_sliders[u] as HSlider).value)
		if n > 0:
			out[u] = n
	return out


func set_value(unit_id: String, value: int) -> void:
	if _sliders.has(unit_id):
		(_sliders[unit_id] as HSlider).value = value


func confirm() -> Army:
	var a: Army = null
	if mode == "new":
		a = Game.create_army(Game.player_town_id(), units())
	elif Game.army(army_id) != null:
		a = Game.split_army(army_id, units())
	if a != null:
		hide()
		formed.emit(a)
	return a

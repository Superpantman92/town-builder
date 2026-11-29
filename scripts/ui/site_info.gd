extends PanelContainer
## Small card for a clicked rival town, fort or the Exchange: name, owner,
## colour, wall, and a "Send army" button for sites you do not own.

signal send_army_requested(target: String)

var site_id: String = ""
var _send: Button

var _name: Label
var _owner: Label
var _swatch: ColorRect


func _ready() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	_swatch = ColorRect.new()
	_swatch.custom_minimum_size = Vector2(28, 28)
	row.add_child(_swatch)
	var col := VBoxContainer.new()
	row.add_child(col)
	_name = Label.new()
	_name.add_theme_font_size_override("font_size", 18)
	col.add_child(_name)
	_owner = Label.new()
	col.add_child(_owner)
	_send = Button.new()
	_send.name = "SendArmy"
	_send.text = "Send army"
	_send.focus_mode = Control.FOCUS_NONE
	_send.pressed.connect(func() -> void: send_army_requested.emit(site_id))
	row.add_child(_send)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	row.add_child(close)


func show_site(p_site_id: String) -> void:
	site_id = p_site_id
	var t: Town = Game.site(site_id)
	_send.visible = t != null and t.owner != "player"
	if t != null:
		_name.text = t.display_name
		var kind: String = "Fort" if t.is_fort else "Town"
		if t.owner == "player":
			_owner.text = "%s, yours. Wall L%d. Garrison: %s" % [kind, t.level("wall"), MilitaryTab.units_text(t.units)]
		else:
			_owner.text = "%s of %s. Wall L%d  (intel needs a Watchtower — phase 4)" % [kind, Game.owner_name(t.owner), t.level("wall")]
		_swatch.color = t.color
	else:
		_name.text = String(Game.roads.nodes[site_id]["name"])
		_owner.text = "Neutral"
		_swatch.color = Palette.NEUTRAL
	show()

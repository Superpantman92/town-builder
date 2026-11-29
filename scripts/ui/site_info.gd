extends PanelContainer
## Small card for a clicked rival town, fort or the Exchange: name, owner, colour.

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
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	row.add_child(close)


func show_site(site_id: String) -> void:
	var t: Town = Game.town(site_id)
	if t != null:
		_name.text = t.display_name
		_owner.text = "%s  (intel needs a Watchtower — phase 4)" % Game.owner_name(t.owner)
		_swatch.color = t.color
	else:
		_name.text = String(Game.roads.nodes[site_id]["name"])
		_owner.text = "Neutral"
		_swatch.color = Palette.NEUTRAL
	show()

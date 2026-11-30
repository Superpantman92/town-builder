extends Control
## Adds an illustrated tooltip to an ordinary button, label or container.

var icon_id: String


func _make_custom_tooltip(for_text: String) -> Object:
	var row := HBoxContainer.new()
	row.theme = UiTheme.get_theme()
	row.add_child(UiTheme.icon_rect(icon_id, 40))
	var text := Label.new()
	text.text = for_text
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 240
	row.add_child(text)
	return row

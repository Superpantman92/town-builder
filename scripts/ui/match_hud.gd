class_name MatchHud
extends CanvasLayer
## Each CanvasLayer has its own visibility. Preserve the pause and advisor layers
## when temporarily taking the match interface out of the camera view.

var _layers: Dictionary[CanvasLayer, bool] = {}
var _focus: Control


func conceal() -> void:
	if not _layers.is_empty():
		return
	_focus = get_viewport().gui_get_focus_owner()
	if _focus != null:
		_focus.release_focus()
	_layers[self] = visible
	hide()
	for layer: CanvasLayer in find_children("*", "CanvasLayer", true, false):
		_layers[layer] = layer.visible
		layer.hide()


func restore() -> void:
	for layer: CanvasLayer in _layers:
		if is_instance_valid(layer):
			layer.visible = _layers[layer]
	_layers.clear()
	if is_instance_valid(_focus) and _focus.is_visible_in_tree():
		_focus.grab_focus()
	_focus = null

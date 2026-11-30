class_name UiAccessibility
extends CanvasLayer
## Applies text size to explicit font overrides and holds a focused control's
## tooltip in the root viewport for as long as it keeps keyboard focus.

const FONT_ITEMS: Array[StringName] = [&"font_size", &"normal_font_size", &"bold_font_size",
	&"italics_font_size", &"bold_italics_font_size", &"mono_font_size"]
const FONT_BASE := &"accessibility_font_base"
const PANEL_BASE := &"accessibility_panel_base"

var _text_scale: float = 1.0
var _high_contrast: bool = false
var _focused: Control
var _tip: PanelContainer
var _text: Label
var _tip_limit: float = 0.0
var _tip_font_size: int = 0


func _ready() -> void:
	layer = 100
	_tip = PanelContainer.new()
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.theme = UiTheme.get_theme()
	_tip.theme_type_variation = "FocusTooltip"
	_tip.hide()
	add_child(_tip)
	_text = Label.new()
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.theme_type_variation = "TooltipLabel"
	_tip.add_child(_text)
	get_viewport().gui_focus_changed.connect(_on_focus)
	get_tree().node_added.connect(_on_node_added)
	refresh()
	set_process(false)


func refresh() -> void:
	if _text_scale == Settings.text_scale and _high_contrast == Settings.high_contrast:
		return
	_text_scale = Settings.text_scale
	_high_contrast = Settings.high_contrast
	UiTheme.apply_accessibility()
	_refresh_tree(get_tree().root)


func _refresh_tree(node: Node) -> void:
	if node is Control:
		_refresh_control(node)
	for child: Node in node.get_children():
		_refresh_tree(child)


func _on_node_added(node: Node) -> void:
	if node is Control and (_text_scale != 1.0 or _high_contrast):
		_refresh_control.call_deferred(node)


func _refresh_control(control: Control) -> void:
	if not is_instance_valid(control) or not control.is_inside_tree():
		return
	var sizes: Dictionary = control.get_meta(FONT_BASE, {})
	for item: StringName in FONT_ITEMS:
		if not control.has_theme_font_size_override(item):
			continue
		var current: int = control.get_theme_font_size(item)
		var previous: Vector2i = sizes.get(item, Vector2i(current, current))
		var base: int = previous.x if previous.y == current else current
		var adjusted: int = UiTheme.text_size(base)
		sizes[item] = Vector2i(base, adjusted)
		if current != adjusted:
			control.add_theme_font_size_override(item, adjusted)
	if not sizes.is_empty():
		control.set_meta(FONT_BASE, sizes)
	if control.has_theme_stylebox_override("panel"):
		var panel: StyleBoxFlat = control.get_theme_stylebox("panel") as StyleBoxFlat
		if panel != null:
			if not panel.has_meta(PANEL_BASE):
				panel.set_meta(PANEL_BASE, [panel.bg_color, panel.border_color])
			var original: Array = panel.get_meta(PANEL_BASE)
			if (original[0] as Color).get_luminance() < 0.25:
				panel.bg_color = Color("#101012") if _high_contrast else original[0]
				panel.border_color = Color("#f5e6aa") if _high_contrast else original[1]


func _on_focus(control: Control) -> void:
	_focused = control
	set_process(control != null)
	_update_tip()


func _process(_delta: float) -> void:
	_update_tip()


func _update_tip() -> void:
	if not is_instance_valid(_focused) or not _focused.is_visible_in_tree() or not _focused.has_focus():
		_tip.hide()
		set_process(false)
		return
	var message: String = _focused.tooltip_text.strip_edges()
	if message.is_empty():
		_tip.hide()
		return
	var view: Vector2 = get_viewport().get_visible_rect().size
	var rect: Rect2 = _canvas_rect(_focused)
	var panel: Node = _focused.get_parent()
	while panel != null and not panel is ScreenPanel:
		panel = panel.get_parent()
	var side: float = 0.0
	var limit: float = minf(340.0, view.x - 32.0)
	var dock: Rect2
	if panel is ScreenPanel:
		dock = _canvas_rect(panel)
		var right: float = view.x - dock.end.x
		var left: float = dock.position.x
		var room: float = maxf(right, left)
		if room >= 240.0:
			side = 1.0 if right >= left else -1.0
			limit = minf(limit, room - 32.0)
	var size_px: int = _text.get_theme_font_size("font_size")
	if _text.text != message or not _tip.visible or limit != _tip_limit or size_px != _tip_font_size:
		_tip_limit = limit
		_tip_font_size = size_px
		_text.text = message
		var font: Font = _text.get_theme_font("font")
		var width: float = 0.0
		for line: String in message.split("\n"):
			width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x)
		_text.custom_minimum_size.x = minf(width + 4.0, limit)
		_tip.reset_size()
		_tip.show()
	var at := Vector2(rect.position.x, rect.end.y + 6.0)
	if side != 0.0:
		at.x = dock.end.x + 6.0 if side > 0.0 else dock.position.x - _tip.size.x - 6.0
		at.y = rect.position.y
	elif at.y + _tip.size.y > view.y - 6.0:
		at.y = rect.position.y - _tip.size.y - 6.0
	_tip.position = at.clamp(Vector2(6.0, 6.0), (view - _tip.size - Vector2(6.0, 6.0)).max(Vector2(6.0, 6.0)))


static func _canvas_rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

class_name UiAccessibility
extends CanvasLayer
## Applies text size and displays one tooltip for the current input target.

const TIP_TEXT := &"managed_tooltip"
const TIP_WIDTH := 340.0
const TIP_MARGIN := 6.0
const HOVER_DELAY := 0.3

const FONT_ITEMS: Array[StringName] = [&"font_size", &"normal_font_size", &"bold_font_size",
	&"italics_font_size", &"bold_italics_font_size", &"mono_font_size"]
const FONT_BASE := &"accessibility_font_base"
const PANEL_BASE := &"accessibility_panel_base"

var _text_scale: float = 1.0
var _high_contrast: bool = false
var _focused: Control
var _hovered: Control
var _hover_age: float = 0.0
var _pointer_mode: bool = true
var _window_focused: bool = true
var _pointer_present: bool = false
var _tip: Panel
var _text: Label


func _ready() -> void:
	layer = 100
	_tip = Panel.new()
	_tip.name = "AnchoredTooltip"
	_tip.clip_contents = true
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
	var window: Window = get_window()
	window.focus_exited.connect(_on_window_blur)
	window.focus_entered.connect(func() -> void: _window_focused = true)
	window.mouse_exited.connect(func() -> void:
		if _pointer_mode:
			_cancel_pointer())
	get_tree().node_added.connect(_on_node_added)
	refresh()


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


## Move a control's help text to the anchored tooltip so the native popup
## cannot open a second copy. Text can be updated while the control is live.
static func set_tip(control: Control, message: String) -> void:
	control.set_meta(TIP_TEXT, message)
	control.tooltip_text = ""


static func text_for(control: Control) -> String:
	return String(control.get_meta(TIP_TEXT, control.tooltip_text)).strip_edges()


func _on_focus(control: Control) -> void:
	_focused = control
	if not _pointer_mode:
		_tip.hide()


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_pointer_mode = true
		_pointer_present = true
		if event is InputEventMouseButton and event.is_pressed():
			_hover_age = 0.0
			_tip.hide()
	elif event is InputEventKey and event.is_pressed():
		if _pointer_mode:
			_tip.hide()
		_pointer_mode = false
		_focused = get_viewport().gui_get_focus_owner()


func _on_window_blur() -> void:
	_window_focused = false
	_focused = null
	_cancel_pointer()


func _cancel_pointer() -> void:
	_pointer_present = false
	_hovered = null
	_hover_age = 0.0
	if _tip != null:
		_tip.hide()


func _process(delta: float) -> void:
	var target: Control
	if _window_focused:
		if _pointer_mode and _pointer_present:
			var hovered: Control = get_viewport().gui_get_hovered_control()
			while hovered != null and not hovered.has_meta(TIP_TEXT):
				hovered = hovered.get_parent_control()
			if not is_instance_valid(_hovered) or hovered != _hovered:
				_hovered = hovered
				_hover_age = 0.0
			_hover_age += delta
			if _hover_age >= HOVER_DELAY:
				target = hovered
		elif not _pointer_mode and is_instance_valid(_focused) and _focused.has_focus():
			target = _focused

	if not is_instance_valid(target) or not target.is_visible_in_tree():
		_tip.hide()
		return
	var view: Rect2 = get_viewport().get_visible_rect().grow(-TIP_MARGIN)
	var rect: Rect2 = _canvas_rect(target)
	var ancestor: Control = target
	while ancestor != null:
		if UiMotion.is_closing(ancestor):
			_tip.hide()
			return
		if ancestor.clip_contents:
			rect = rect.intersection(_canvas_rect(ancestor))
		ancestor = ancestor.get_parent_control()
	var message: String = text_for(target)
	if message.is_empty() or not rect.has_area() or not view.intersects(rect):
		_tip.hide()
		return
	if _pointer_mode and not rect.has_point(get_viewport().get_mouse_position()):
		_tip.hide()
		return
	_show_tip(message, rect.intersection(view), view)


func _show_tip(message: String, anchor: Rect2, view: Rect2) -> void:
	var style: StyleBox = _tip.get_theme_stylebox("panel", "FocusTooltip")
	var padding: Vector2 = style.get_minimum_size()
	var font_size: int = _text.get_theme_font_size("font_size")
	if _text.text != message or _tip.get_meta("font_size", 0) != font_size or _tip.get_meta("view_size", Vector2.ZERO) != view.size:
		_tip.set_meta("font_size", font_size)
		_tip.set_meta("view_size", view.size)
		var font: Font = _text.get_theme_font("font")
		var width: float = 0.0
		for line: String in message.split("\n"):
			width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		_text.text = message
		_text.position = style.get_offset()
		_text.size.x = minf(ceilf(width) + 2.0, maxf(1.0, minf(TIP_WIDTH, view.size.x) - padding.x))
		var height: float = _text.get_line_count() * _text.get_line_height()
		height += maxi(0, _text.get_line_count() - 1) * _text.get_theme_constant("line_spacing")
		_text.size.y = minf(height, maxf(1.0, view.size.y - padding.y))
		_tip.size = _text.size + padding
	var at := Vector2(anchor.position.x, anchor.end.y + TIP_MARGIN)
	if at.y + _tip.size.y > view.end.y:
		at.y = anchor.position.y - _tip.size.y - TIP_MARGIN
	_tip.position = at.clamp(view.position, (view.end - _tip.size).max(view.position))
	_tip.show()


static func _canvas_rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

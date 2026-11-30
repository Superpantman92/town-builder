class_name ScreenPanel
extends PanelContainer
## A centred glass panel with a Cinzel title, an X (Esc) and scrolling
## content. Sized to `wanted` but always fits inside the viewport with a
## margin, so nothing spills off-screen at 1280x720 with 150% UI scale or at
## 4K. Base for Settings, How to Play, Credits, New Game and the sub-screen modal.

signal closed

const MARGIN := 16.0

var wanted: Vector2 = Vector2(720, 480)
var content: VBoxContainer
var title_label: Label
var close_button: Button
var head: HBoxContainer
var scroll: ScrollContainer


func _init(p_title: String = "", p_size: Vector2 = Vector2(720, 480)) -> void:
	wanted = p_size
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var col := VBoxContainer.new()
	col.name = "Column"
	col.add_theme_constant_override("separation", UiTheme.GAP)
	add_child(col)
	head = HBoxContainer.new()
	head.name = "Head"
	col.add_child(head)
	title_label = Label.new()
	title_label.name = "Title"
	title_label.theme_type_variation = "Heading"
	title_label.text = p_title
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	close_button = Button.new()
	close_button.name = "Close"
	UiTheme.set_button_icon(close_button, "close")
	UiAccessibility.set_tip(close_button, "Close (Esc)")
	close_button.accessibility_name = "Close " + p_title
	close_button.custom_minimum_size = Vector2.ONE * TouchMap.CONTROL_TARGET if TouchMap.available() else Vector2(40, 36)
	close_button.pressed.connect(close)
	head.add_child(close_button)
	var rule := HSeparator.new()
	rule.name = "Rule"
	col.add_child(rule)
	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.focus_mode = Control.FOCUS_ALL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	content = VBoxContainer.new()
	content.name = "Content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", UiTheme.GAP)
	scroll.add_child(content)


func _ready() -> void:
	get_viewport().size_changed.connect(fit)
	visibility_changed.connect(fit)
	fit()


## Size the panel to `wanted`, clamped to the (scaled) viewport.
func fit() -> void:
	if not is_inside_tree():
		return
	var vp: Vector2 = get_viewport_rect().size
	var s := Vector2(minf(wanted.x, vp.x - MARGIN * 2.0), minf(wanted.y, vp.y - MARGIN * 2.0))
	offset_left = -s.x / 2.0
	offset_right = s.x / 2.0
	offset_top = -s.y / 2.0
	offset_bottom = s.y / 2.0


func open() -> void:
	fit()
	UiMotion.reveal(self)
	scroll.set_deferred("scroll_vertical", 0)
	var initial: Control = _first_control(content)
	(initial if initial != null else scroll).grab_focus()


static func _first_control(parent: Node) -> Control:
	for node: Node in parent.get_children():
		var control := node as Control
		if control == null or not control.is_visible_in_tree():
			continue
		if control.focus_mode == Control.FOCUS_ALL and (not control is BaseButton or not (control as BaseButton).disabled):
			return control
		var nested: Control = _first_control(control)
		if nested != null:
			return nested
	return null


func close() -> void:
	UiMotion.dismiss(self, closed.emit)


## A wrapped body label.
func add_text(text: String, font_size: int = 14) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", font_size)
	content.add_child(l)
	return l


## A small Cinzel sub-heading.
func add_heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Heading"
	l.add_theme_font_size_override("font_size", 16)
	content.add_child(l)
	return l

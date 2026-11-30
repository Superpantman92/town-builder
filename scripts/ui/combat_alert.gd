extends PanelContainer
## A single, click-through flash for combat events.

const HOLD_TIME := 2.0
const BANNER_SIZE := Vector2(340, 64)
const ENTER_SCALE := Vector2(0.92, 0.92)
const EXIT_SCALE := Vector2(1.04, 1.04)

var title: Label
var _swords: TextureRect
var _panel: StyleBoxFlat
var _hold: Timer


func _ready() -> void:
	name = "CombatAlert"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	custom_minimum_size = BANNER_SIZE
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -BANNER_SIZE.x / 2.0
	offset_right = BANNER_SIZE.x / 2.0
	offset_top = -BANNER_SIZE.y / 2.0
	offset_bottom = BANNER_SIZE.y / 2.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	resized.connect(_center_pivot)
	_center_pivot()
	_panel = UiTheme.box(UiTheme.FILL, UiTheme.FRAME, 1, 6)
	_panel.border_width_top = 2
	_panel.border_width_bottom = 2
	_panel.shadow_color = Color(0, 0, 0, 0.55)
	_panel.shadow_size = 8
	add_theme_stylebox_override("panel", _panel)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	_swords = TextureRect.new()
	_swords.texture = UiTheme.icon("attack")
	_swords.custom_minimum_size = Vector2(30, 30)
	_swords.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_swords.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_swords.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_swords.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_swords)
	title = Label.new()
	title.name = "Title"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_override("font", UiTheme.font(true))
	title.add_theme_font_size_override("font_size", 26)
	row.add_child(title)
	_hold = Timer.new()
	_hold.one_shot = true
	add_child(_hold)
	_hold.timeout.connect(func() -> void: UiMotion.dismiss(self, Callable(), EXIT_SCALE))
	AlertBus.raid_incoming.connect(_incoming_raid)
	AlertBus.capture_incoming.connect(_incoming_capture)
	AlertBus.raid_launched.connect(_launched_raid)
	AlertBus.capture_launched.connect(_launched_capture)
	AlertBus.tile_raided.connect(_tile_raided)
	hide()


## The same alert can occupy the left column while battle commands are open.
func fit_width(width: float) -> void:
	var narrow: bool = width < BANNER_SIZE.x
	custom_minimum_size = Vector2(minf(width, BANNER_SIZE.x), BANNER_SIZE.y)
	title.add_theme_font_size_override("font_size", 18 if narrow else 26)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if narrow else TextServer.OVERRUN_NO_TRIMMING
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_FILL
	size = custom_minimum_size


func _center_pivot() -> void:
	pivot_offset = size / 2.0


func _incoming_raid(_target: String) -> void:
	Sfx.horn()
	_flash("RAID", UiTheme.RED)


func _incoming_capture(_target: String) -> void:
	Sfx.capture_warning()
	_flash("CAPTURE PARTY", Color("#FFAA5C"))


func _launched_raid() -> void:
	Sfx.raid_launch()
	_flash("RAID", UiTheme.GREEN)


func _launched_capture() -> void:
	Sfx.capture_launch()
	_flash("CAPTURE", Color("#7CB8FF"))


func _tile_raided(gold: int) -> void:
	_flash("RAID LOOT +%s" % Currency.format(gold), UiTheme.GOLD_LIGHT)


func _flash(text: String, color: Color) -> void:
	title.text = text
	title.add_theme_color_override("font_color", color)
	_swords.modulate = color
	_panel.bg_color = UiTheme.FILL.lerp(color, 0.12)
	_panel.border_color = color
	UiMotion.fade_in(self, 0.0, 0.0, ENTER_SCALE)
	show()
	_hold.start(HOLD_TIME + UiMotion.SCALE_FADE_TIME)

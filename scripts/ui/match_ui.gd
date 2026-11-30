extends Control
## Phase C match UI (docs/PHASE_C_ADDENDUM.md C1, C2, C4): Civ top bar,
## AoE bottom command panel (portrait | 5x3 action grid | minimap), queue
## chips, toasts, the target-mode hint bar, and the pop-ups (sub-screen
## modal, army picker, New Army / Split form, log, armies list, menu).
## Owns the selection; every action is a visible button in the grid and
## goes through ActionCatalog.

signal army_selected(army_id: int)
## HUD Army button: same as Space (main.gd select_army).
signal select_army_requested

const GRID_COLS := 5
const GRID_SLOTS := 15

var selection: Dictionary = ActionCatalog.sel_none()
## "attack" / "raid" while waiting for a target click, else "".
var pending: String = ""
var _route_waypoint: String = ""
## Set by main.
var camera_rig: Node3D
var route_preview: Node3D
var trade_parent: Control
var toast_parent: Control

var top_bar: PanelContainer
var panel: PanelContainer
var grid: GridContainer
var minimap: Control
var queue_chips: HBoxContainer
var _queue_scroll: ScrollContainer
var toasts: VBoxContainer
## Combat v2 battle report list / panel.
var report_panel: Control
## Issue #170: live battle panel (click a battle, the minimap X or ".").
var battle_panel: BattlePanel
var siege_panel: SiegePanel
## Keyboard shortcut reference (F1 by default).
var hotkey_overlay: HotkeyOverlay
## Issue #170: event log filter buttons and the shown category.
var log_filters: HBoxContainer
var log_category: String = LogFilter.ALL
var hint: PanelContainer
var modal: PanelContainer
var picker: PanelContainer
var form: PanelContainer
var log_panel: PanelContainer
var advisor_panel: ScreenPanel
var armies_popup: PanelContainer
var army_cards: ArmyCards
var menu_popup: Control
var trade_strip: Control
var place_trade_panel: Control
var buttons: Dictionary = {}
var _grid_ids: Array[String] = []
var _portrait_title: Label
var _town_switch: Button
var _portrait_sub: Label
var _portrait_lines: Label
var _portrait_bar: ProgressBar
var _portrait_bar_text: Label
var _banner: TextureRect
var queue_bar: PanelContainer
var _queue_icon: TextureRect
var _queue_text: Label
var _queue_progress: ProgressBar
var _queue_job: Variant
var _hint_label: Label
var _log_label: Label
var _log_reports: VBoxContainer
var _armies_list: VBoxContainer
var _timer: float = 0.0
## Build mode (issue #139): map-first building. The camera frames the managed
## town, free plots glow (main.gd's BuildHighlights) and a click on one opens
## its filtered build grid.
signal build_mode_changed(on: bool)
var build_mode: bool = false
var build_bar: PanelContainer
var build_button: Button
var plot_tip: PanelContainer
var _plot_tip_label: RichTextLabel
var _build_bar_label: Label
var _camera_before: Dictionary = {}


func _ready() -> void:
	name = "MatchUI"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	top_bar = preload("res://scripts/ui/top_bar.gd").new()
	add_child(top_bar)
	top_bar.armies_pressed.connect(func() -> void: _toggle(armies_popup))
	top_bar.diplomacy_pressed.connect(func() -> void: open_modal("diplomacy"))
	top_bar.log_pressed.connect(func() -> void: _toggle(log_panel))
	top_bar.menu_pressed.connect(func() -> void: _toggle(menu_popup))
	_build_panel()
	toasts = preload("res://scripts/ui/toasts.gd").new()
	(toast_parent if toast_parent != null else self).add_child(toasts)
	_build_hint()
	_build_build_mode_ui()
	trade_strip = preload("res://scripts/ui/trade_strip.gd").new()
	trade_strip.connect("place_trade_pressed", open_place_trade)
	(trade_parent if trade_parent != null else self).add_child(trade_strip)
	trade_strip.visible = Game.campaign.allows("market")
	if trade_parent != null:
		trade_strip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	modal = preload("res://scripts/ui/sub_modal.gd").new()
	modal.connect("place_trade_requested", open_place_trade)
	add_child(modal)
	modal.visibility_changed.connect(_refresh_action_buttons)
	modal.tabs.tab_changed.connect(func(_index: int) -> void: _refresh_action_buttons())
	modal.build_tab.placed.connect(_on_build_placed)
	picker = preload("res://scripts/ui/army_picker.gd").new()
	add_child(picker)
	picker.sent.connect(func(a: Army) -> void:
		if a.name != "":
			select(ActionCatalog.sel_army(a.id)))
	form = preload("res://scripts/ui/army_form.gd").new()
	add_child(form)
	form.formed.connect(func(a: Army) -> void: select(ActionCatalog.sel_army(a.id)))
	place_trade_panel = preload("res://scripts/ui/place_trade_panel.gd").new()
	add_child(place_trade_panel)
	place_trade_panel.connect("closed", _on_place_trade_closed)
	_build_log()
	_build_armies_popup()
	_build_menu()
	_build_advisor()
	hotkey_overlay = HotkeyOverlay.new()
	hotkey_overlay.theme = UiTheme.get_theme()
	hotkey_overlay.hide()
	(get_node("AdvisorLayer") as CanvasLayer).add_child(hotkey_overlay)
	battle_panel = BattlePanel.new()
	battle_panel.theme = UiTheme.get_theme()
	add_child(battle_panel)
	move_child(battle_panel, modal.get_index())
	# Issue #212: siege camp / invested town panel.
	siege_panel = SiegePanel.new()
	siege_panel.theme = UiTheme.get_theme()
	siege_panel.match_ui = self
	add_child(siege_panel)
	move_child(siege_panel, modal.get_index())
	# Modal dialogs sit above the map HUD even while a combat alert is animating.
	for popup: Control in [modal, picker, form, log_panel, armies_popup, menu_popup, place_trade_panel]:
		popup.z_index = 10
	PurchaseFeedback.new().setup(self, top_bar.chips["gold"], top_bar.refresh)
	Game.army_removed.connect(_on_army_removed)
	Game.advisor_report_delivered.connect(_open_advisor)
	Game.event_log_updated.connect(_on_logged.bind(""))
	select(ActionCatalog.sel_none())


func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	SiteLabel.hidden_by_ui = false


## True while the pause menu or any centred modal / pop-up is open.
func overlay_open() -> bool:
	return (hotkey_overlay != null and hotkey_overlay.visible) or modal.visible or picker.visible or form.visible or menu_popup.visible or place_trade_panel.visible or advisor_panel.visible or (report_panel != null and report_panel.visible)


# --- Layout -----------------------------------------------------------------

func _build_panel() -> void:
	# Phase D: no full-width slab. A transparent strip holds three floating
	# pieces like the mockup: town card + queue bar (left), the 2-row action
	# grid (centre) and the framed minimap (right).
	panel = PanelContainer.new()
	panel.name = "CommandPanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -184.0 if TouchMap.available() else -UiTheme.PANEL_H
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxEmpty.new()
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	var row := HBoxContainer.new()
	row.name = "Zones"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	# LEFT: scrollable queue chips, town card and queue progress.
	var touch: bool = TouchMap.available()
	var left := VBoxContainer.new()
	left.name = "Portrait"
	left.custom_minimum_size.x = 180.0 if touch else UiTheme.CARD_W
	left.size_flags_horizontal = Control.SIZE_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_END
	left.add_theme_constant_override("separation", 6)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left)
	_queue_scroll = ScrollContainer.new()
	_queue_scroll.name = "QueueScroll"
	_queue_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_queue_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_queue_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	left.add_child(_queue_scroll)
	queue_chips = preload("res://scripts/ui/queue_chips.gd").new()
	_queue_scroll.add_child(queue_chips)
	_queue_scroll.hide()
	var card := PanelContainer.new()
	card.name = "TownCard"
	card.clip_contents = true
	var csb := UiTheme.panel_box()
	csb.set_content_margin_all(12)
	card.add_theme_stylebox_override("panel", csb)
	left.add_child(card)
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", UiTheme.GAP if touch else 12)
	card.add_child(lrow)
	_banner = TextureRect.new()
	_banner.name = "Crest"
	_banner.texture = UiTheme.icon("crest")
	_banner.custom_minimum_size = Vector2(27, 30) if touch else Vector2(36, 40)
	_banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_banner.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	lrow.add_child(_banner)
	var lcol := VBoxContainer.new()
	lcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lcol.add_theme_constant_override("separation", 2)
	lrow.add_child(lcol)
	_portrait_title = Label.new()
	_portrait_title.name = "Title"
	_portrait_title.theme_type_variation = "Heading"
	_portrait_title.add_theme_font_size_override("font_size", 16 if touch else 18)
	_portrait_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lcol.add_child(_portrait_title)
	# Town list: when you hold more than one town, cycle the managed town.
	_town_switch = Button.new()
	_town_switch.name = "TownSwitch"
	_town_switch.theme_type_variation = "TextLink"
	_town_switch.focus_mode = Control.FOCUS_NONE
	_town_switch.tooltip_text = "Manage your next town (Build, Train and the top bar follow it)"
	_town_switch.pressed.connect(cycle_managed_town)
	lcol.add_child(_town_switch)
	_portrait_sub = Label.new()
	_portrait_sub.name = "Subtitle"
	_portrait_sub.add_theme_font_size_override("font_size", 12)
	_portrait_sub.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.8))
	_portrait_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lcol.add_child(_portrait_sub)
	_portrait_lines = Label.new()
	_portrait_lines.name = "Lines"
	_portrait_lines.add_theme_font_size_override("font_size", 12)
	_portrait_lines.add_theme_constant_override("line_spacing", 3)
	_portrait_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_portrait_lines.max_lines_visible = 3 if touch else 5
	lcol.add_child(_portrait_lines)
	_portrait_bar = ProgressBar.new()
	_portrait_bar.name = "Bar"
	_portrait_bar.max_value = 1.0
	_portrait_bar.show_percentage = false
	_portrait_bar.custom_minimum_size.y = 6
	lcol.add_child(_portrait_bar)
	_portrait_bar_text = Label.new()
	_portrait_bar_text.add_theme_font_size_override("font_size", 11)
	lcol.add_child(_portrait_bar_text)
	_build_queue_bar(left)
	# CENTRE: action grid (5 columns, 2 rows for a town), no backing slab.
	var mid := CenterContainer.new()
	mid.name = "Actions"
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_END
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(mid)
	grid = GridContainer.new()
	grid.name = "Grid"
	grid.columns = GRID_COLS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	mid.add_child(grid)
	# RIGHT: square minimap in a gold-framed panel.
	var right := AspectRatioContainer.new()
	right.name = "MinimapZone"
	var minimap_size: float = 108.0 if touch else UiTheme.MINIMAP
	right.custom_minimum_size = Vector2(minimap_size, minimap_size)
	right.size_flags_vertical = Control.SIZE_SHRINK_END
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(right)
	var frame := Panel.new()
	frame.name = "Frame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(frame)
	minimap = preload("res://scripts/ui/minimap.gd").new()
	right.add_child(minimap)
	# Issue #150: clicking the player's party on the minimap selects it.
	minimap.connect("army_clicked", func(id: int) -> void: select(ActionCatalog.sel_army(id)))
	minimap.connect("battle_clicked", open_battle_panel)


## Training / build queue bar under the town card (mockup: "3 Footman 00:09").
func _build_queue_bar(parent: Control) -> void:
	queue_bar = PanelContainer.new()
	queue_bar.name = "QueueBar"
	var sb := UiTheme.panel_box()
	sb.content_margin_left = 10
	sb.content_margin_right = 6
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	queue_bar.add_theme_stylebox_override("panel", sb)
	parent.add_child(queue_bar)
	var qrow := HBoxContainer.new()
	queue_bar.add_child(qrow)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	qrow.add_child(col)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	col.add_child(line)
	_queue_icon = TextureRect.new()
	_queue_icon.custom_minimum_size = Vector2(14, 14)
	_queue_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_queue_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_queue_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_queue_icon.modulate = UiTheme.GOLD
	line.add_child(_queue_icon)
	_queue_text = Label.new()
	_queue_text.name = "Text"
	_queue_text.add_theme_font_size_override("font_size", 12)
	_queue_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_queue_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_queue_text)
	_queue_progress = ProgressBar.new()
	_queue_progress.name = "Progress"
	_queue_progress.max_value = 1.0
	_queue_progress.show_percentage = false
	_queue_progress.custom_minimum_size.y = 8
	col.add_child(_queue_progress)
	# Training is only at the Military / Siege Workshop (#144, #158):
	# this button selects your army instead, like Space.
	var open_b := Button.new()
	open_b.name = "SelectArmy"
	UiTheme.set_button_icon(open_b, "new_army", 16)
	Settings.changed.connect(_refresh_army_shortcut.bind(open_b))
	_refresh_army_shortcut(open_b)
	open_b.focus_mode = Control.FOCUS_NONE
	open_b.custom_minimum_size = Vector2(32, 30)
	open_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	open_b.pressed.connect(func() -> void: select_army_requested.emit())
	qrow.add_child(open_b)
	open_b.visible = Game.campaign.allows("military")


func _refresh_queue_bar() -> void:
	var list: Array[Dictionary] = preload("res://scripts/ui/queue_chips.gd").entries()
	var e: Dictionary = {}
	for x: Dictionary in list:
		if String(x.get("icon", "")) == "train":
			e = x
			break
	if e.is_empty() and not list.is_empty():
		e = list[0]
	var job: Variant = e.get("job")
	var changed: bool = not is_same(_queue_job, job)
	_queue_job = job
	if changed:
		UiMotion.fade_in(queue_bar, 0.55)
	if e.is_empty():
		_queue_icon.texture = UiTheme.icon("train")
		_queue_text.text = "Queue empty"
		_queue_text.modulate = Color(1, 1, 1, 0.6)
		UiMotion.set_progress(_queue_progress, 0.0, changed)
		return
	_queue_icon.texture = UiTheme.icon(String(e.get("icon", "train")))
	_queue_text.text = String(e["text"])
	_queue_text.modulate = Color.WHITE
	UiMotion.set_progress(_queue_progress, float(e["progress"]), changed)


func _build_hint() -> void:
	hint = PanelContainer.new()
	hint.name = "HintBar"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiTheme.panel_box()
	sb.border_color = UiTheme.GOLD
	hint.add_theme_stylebox_override("panel", sb)
	_hint_label = Label.new()
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_child(_hint_label)
	hint.hide()
	add_child(hint)


func _popup(p_name: String, w: float, h: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = p_name
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.offset_left = -w - 8
	p.offset_right = -8
	p.offset_top = UiTheme.TOP_BAR_H + 6
	p.offset_bottom = UiTheme.TOP_BAR_H + 6 + h
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.hide()
	add_child(p)
	return p


func _build_log() -> void:
	log_panel = _popup("LogPanel", 420, 320)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	log_panel.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	# Issue #170: category filters.
	log_filters = HBoxContainer.new()
	log_filters.name = "LogFilters"
	rows.add_child(log_filters)
	var group := ButtonGroup.new()
	for cat: String in [LogFilter.ALL] + LogFilter.CATEGORIES:
		var fb := Button.new()
		fb.name = cat.capitalize()
		fb.text = String(LogFilter.NAMES[cat])
		fb.toggle_mode = true
		fb.button_group = group
		fb.button_pressed = cat == log_category
		fb.focus_mode = Control.FOCUS_NONE
		fb.add_theme_font_size_override("font_size", 11)
		fb.tooltip_text = "Show every line" if cat == LogFilter.ALL else "Show only %s lines" % String(LogFilter.NAMES[cat]).to_lower()
		fb.pressed.connect(set_log_category.bind(cat))
		log_filters.add_child(fb)
	_log_reports = VBoxContainer.new()
	rows.add_child(_log_reports)
	_log_label = Label.new()
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_label.add_theme_font_size_override("font_size", 12)
	rows.add_child(_log_label)


func _refresh_log() -> void:
	for child: Node in _log_reports.get_children():
		_log_reports.remove_child(child)
		child.queue_free()
	for i: int in range(Game.advisor_reports.size() - 1, -1, -1):
		var report: Dictionary = Game.advisor_reports[i]
		var button := Button.new()
		button.text = "[%s] Read Advisor Report" % Game.format_clock(report["at"])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_open_advisor.bind(report))
		_log_reports.add_child(button)
	_refresh_log_events()


func _on_logged(_line: String) -> void:
	if log_panel.visible:
		_refresh_log_events()


func _refresh_log_events() -> void:
	var lines: Array[String] = LogFilter.filter(Game.events, log_category)
	_log_label.text = "\n".join(lines) if not lines.is_empty() else "Nothing yet"


## Issue #170: shows only one category of log lines ("all" for every line).
func set_log_category(cat: String) -> void:
	log_category = cat
	for b: Node in log_filters.get_children():
		(b as Button).set_pressed_no_signal(b.name == cat.capitalize())
	_refresh_log_events()


func _open_advisor(report: Dictionary) -> void:
	log_panel.hide()
	if get_viewport_rect().size.x < 1120.0:
		trade_strip.hide()
	advisor_panel.call("show_report", report)


func _build_armies_popup() -> void:
	armies_popup = _popup("ArmiesPopup", 480, 420)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	armies_popup.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	_armies_list = VBoxContainer.new()
	col.add_child(_armies_list)
	# Issue #191: drag stacks between army cards, Move to / Split / Merge / Rally.
	army_cards = ArmyCards.new()
	col.add_child(army_cards)


func _build_advisor() -> void:
	# The report opens over the tutorial and attack banner, below the pause menu.
	var layer := CanvasLayer.new()
	layer.name = "AdvisorLayer"
	layer.layer = 4
	add_child(layer)
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0, 0, 0, 0.20)
	backdrop.hide()
	layer.add_child(backdrop)
	advisor_panel = preload("res://scripts/ui/advisor_panel.gd").new()
	advisor_panel.theme = UiTheme.get_theme()
	layer.add_child(advisor_panel)
	advisor_panel.visibility_changed.connect(func() -> void: backdrop.visible = advisor_panel.visible)
	Game.match_ended.connect(func(_won: bool) -> void: advisor_panel.close())
	# Combat v2 battle reports (issue #153) share the advisor layer.
	report_panel = preload("res://scripts/ui/battle_report_panel.gd").new()
	report_panel.theme = UiTheme.get_theme()
	layer.add_child(report_panel)
	# Only your own battles pop a toast; watched ones just go on the list.
	Game.battle_report_filed.connect(func(r: Dictionary) -> void:
		if int(r.get("won", -1)) >= 0:
			toasts.push_report(r))
	toasts.report_clicked.connect(report_panel.show_report)


func _build_menu() -> void:
	# Own layer so the pause menu sits above the banner, offers and tutorial.
	var layer := CanvasLayer.new()
	layer.name = "PauseLayer"
	layer.layer = 5
	add_child(layer)
	menu_popup = preload("res://scripts/ui/pause_menu.gd").new()
	menu_popup.theme = UiTheme.get_theme()
	layer.add_child(menu_popup)


func _toggle(p: Control) -> void:
	close_place_trade()
	if p == menu_popup:
		log_panel.hide()
		armies_popup.hide()
		if p.visible and not UiMotion.is_closing(p):
			p.call("close")
		else:
			p.call("open")
		return
	var show_it: bool = not p.visible
	menu_popup.call("close")
	for other: Control in [log_panel, armies_popup]:
		if other != p:
			other.hide()
	p.visible = show_it
	if p == log_panel:
		_refresh_log()
	elif p == armies_popup:
		_refresh_armies_list()
		army_cards.mark_dirty()


func _refresh_armies_list() -> void:
	for c: Node in _armies_list.get_children():
		_armies_list.remove_child(c)
		c.queue_free()
	var list: Array[Army] = Game.armies_of(Game.PLAYER_TOWN)
	for a: Army in list:
		if a.name == "":
			continue
		var b := Button.new()
		b.name = "Army%d" % a.id
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s · %d units · %s" % [a.name, a.size(), a.order_name()]
		b.tooltip_text = "Select %s and centre the camera on it" % a.name
		b.pressed.connect(func() -> void:
			select(ActionCatalog.sel_army(a.id))
			if camera_rig != null:
				camera_rig.call("focus", a.position(Game.roads))
			armies_popup.hide())
		_armies_list.add_child(b)
	if _armies_list.get_child_count() == 0:
		var l := Label.new()
		l.text = "No armies yet. Select your town and press New Army (N)."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_armies_list.add_child(l)


# --- Selection --------------------------------------------------------------

func toggle_hotkey_overlay() -> void:
	hotkey_overlay.toggle()


## Issue #170: opens the live battle panel on a visible engagement.
func open_battle_panel(engagement_id: int) -> bool:
	var e: Engagement = Game.engagement(engagement_id)
	if e == null or not Game.engagement_visible(e, Game.PLAYER_TOWN):
		return false
	battle_panel.open_for(engagement_id)
	return true


func select(sel: Dictionary) -> void:
	# Clicking one of your towns (or its buildings) makes it the managed town.
	if sel.get("kind", "") in ["own_town", "building", "plot"]:
		Game.select_player_town(String(sel.get("site", "")))
	# Selecting a raiding army recalls it: it stops, heads home and banks the
	# captured gold on arrival (section 12 F).
	if sel.get("kind", "") == "own_army":
		var raiding: Army = Game.army(int(sel.get("army", -1)))
		if raiding != null and raiding.state == Army.State.RAIDING:
			Game.recall_army(raiding.id)
	selection = sel
	cancel_target()
	var ids: Array[String] = ActionCatalog.actions_for(sel)
	if ids != _grid_ids:
		_grid_ids = ids
		for c: Node in grid.get_children():
			grid.remove_child(c)
			c.queue_free()
		buttons.clear()
		for id: String in ids.slice(0, GRID_SLOTS):
			var b := ActionButton.new(id)
			b.action_pressed.connect(press)
			grid.add_child(b)
			buttons[id] = b
	army_selected.emit(int(sel.get("army", -1)) if sel.get("kind", "") == "own_army" else -1)
	refresh()
	_show_current_route()


func deselect() -> void:
	select(ActionCatalog.sel_none())


func selected_army() -> Army:
	if selection.get("kind", "") != "own_army":
		return null
	return Game.army(int(selection["army"]))


func _on_army_removed(id: int) -> void:
	if int(selection.get("army", -1)) == id:
		deselect()


func _process(delta: float) -> void:
	SiteLabel.hidden_by_ui = overlay_open()
	_queue_scroll.visible = not SiteLabel.hidden_by_ui and queue_chips.get_combined_minimum_size().x > 0.0
	# Toasts share the top-right corner with the centred pop-ups: hide them meanwhile.
	toasts.visible = advisor_panel.visible or not (modal.visible or picker.visible or form.visible or log_panel.visible or armies_popup.visible or menu_popup.visible or place_trade_panel.visible)
	# At narrow scaled sizes the centred modal can reach the right edge; give it
	# the stage while it is open and bring the offer strip back afterwards.
	var narrow: bool = get_viewport_rect().size.x < 1120.0
	trade_strip.visible = Game.campaign.allows("market") and not place_trade_panel.visible \
		and not ((modal.visible or advisor_panel.visible) and narrow)
	_timer += delta
	if _timer >= 0.25:
		_timer = 0.0
		refresh()


## Town list: the player's held towns in map order.
static func held_towns() -> Array[String]:
	var out: Array[String] = []
	for id: String in Game.town_order:
		if (Game.towns[id] as Town).owner == Game.PLAYER_TOWN:
			out.append(id)
	return out


## Selects the next town the player holds and shows it.
func cycle_managed_town() -> void:
	var held: Array[String] = held_towns()
	if held.is_empty():
		return
	var i: int = held.find(Game.player_town_id())
	var next: String = held[(i + 1) % held.size()]
	Game.select_player_town(next)
	select(ActionCatalog.sel_site(next))


func refresh() -> void:
	var held_list: Array[String] = held_towns()
	_town_switch.visible = held_list.size() > 1
	_town_switch.text = "Towns %d/%d: next" % [held_list.find(Game.player_town_id()) + 1, held_list.size()]
	if selection.get("kind", "") in ["own_army", "enemy_army"] \
			and not Game.army_visible(Game.army(int(selection["army"])), Game.PLAYER_TOWN):
		deselect()
		return
	# A selected own town that has fallen (or a stale capital summary) resets
	# to the town the player still manages.
	if selection.get("kind", "") in ["none", "own_town", "building", "plot"]:
		var held: Town = Game.town(String(selection.get("site", "")))
		if held == null or held.owner != Game.PLAYER_TOWN or (selection.get("kind", "") == "none" and held.id != Game.player_town_id()):
			if Game.player_town() != null and Game.player_town().owner == Game.PLAYER_TOWN:
				deselect()
				return
	var p: Dictionary = InfoText.portrait(selection)
	_portrait_title.text = String(p["title"])
	_portrait_sub.text = String(p["subtitle"])
	_portrait_lines.text = "\n".join(p["lines"])
	_banner.modulate = p["color"]
	var bar: float = float(p["bar"])
	_portrait_bar.visible = bar >= 0.0
	_portrait_bar_text.visible = bar >= 0.0
	_portrait_bar.value = bar
	_portrait_bar_text.text = String(p["bar_text"])
	_refresh_queue_bar()
	_refresh_action_buttons()


func _refresh_action_buttons() -> void:
	var active_tab: String = modal.current() if modal.visible else ""
	for id: String in buttons:
		(buttons[id] as ActionButton).update_for(selection, active_tab == id)
	# Keep the dotted route and its ETA in step with the march (the 0.25 s
	# refresh loop drives this; orders only set the first frame).
	_show_current_route()


# --- Actions ----------------------------------------------------------------

## Grid button or hotkey. Returns what happened (see ActionCatalog.run).
func press(id: String, via_hotkey: bool = false) -> String:
	var button: ActionButton = buttons.get(id)
	var result: String = ActionCatalog.run(selection, id)
	if result == "blocked":
		if via_hotkey and button != null:
			UiJuice.reject(button)
		else:
			Sfx.error()
		var reason: String = ActionCatalog.disabled_reason(selection, id)
		if reason != "":
			Game.log_event("%s: %s" % [ActionCatalog.label(id), reason])
		return result
	if button != null and via_hotkey:
		UiJuice.activate(button)
	if id in ["upgrade", "repair", "build_population"] and button != null:
		PurchaseFeedback.play(self, PurchaseFeedback.center(button))
	if result.begins_with("modal:"):
		open_modal(result.substr(6))
	elif result == "build_mode":
		toggle_build_mode()
	elif result == "advisor":
		_open_advisor(Game.advisor_reports.back() if not Game.advisor_reports.is_empty() else {})
	elif result.begins_with("target:"):
		begin_target(result.substr(7))
	elif result.begins_with("picker:"):
		var kind: String = result.substr(7)
		if kind == "intercept":
			picker.call("open", kind, "", int(selection["army"]))
		else:
			picker.call("open", kind, String(selection["site"]))
	elif result.begins_with("form:"):
		form.call("open", result.substr(5), int(selection.get("army", -1)))
	elif result.begins_with("panel:"):
		open_place_trade()
	elif result.begins_with("select_army:"):
		select(ActionCatalog.sel_army(int(result.substr(12))))
	elif result == "deselect":
		deselect()
	refresh()
	_show_current_route()
	return result


func open_modal(tab: String) -> void:
	if not Game.campaign.allows(ActionCatalog.feature_for(tab)):
		return
	close_place_trade()
	if get_viewport_rect().size.x < 1120.0:
		trade_strip.hide()
	modal.call("open", tab, selection)


## Opens the right-side Place Trade panel; the offer strip steps aside.
func open_place_trade() -> void:
	if not Game.campaign.allows("market"):
		return
	if modal.visible:
		modal.call("close")
	for p: Control in [advisor_panel, picker, form, log_panel, armies_popup]:
		p.hide()
	trade_strip.hide()
	place_trade_panel.call("open")


func close_place_trade() -> void:
	if place_trade_panel != null and place_trade_panel.visible:
		place_trade_panel.hide()
	if trade_strip != null and Game.campaign.allows("market"):
		trade_strip.show()
		trade_strip.call("refresh")


func _on_place_trade_closed() -> void:
	trade_strip.show()
	trade_strip.call("refresh")


## Hotkeys for the current selection's buttons. True when handled.
func handle_key(keycode: int) -> bool:
	if keycode == KEY_ESCAPE:
		return back_out()
	if menu_popup.visible:
		# The pause menu swallows game keys.
		return true
	if advisor_panel.visible:
		return false
	var id: String = ActionCatalog.action_for_key(selection, keycode)
	if id == "" and keycode == ActionCatalog.key_code("build"):
		# Q enters / leaves build mode from any selection.
		UiJuice.activate(build_button)
		toggle_build_mode()
		return true
	if id == "":
		return false
	press(id, true)
	return true


## Esc: close a pop-up, else cancel target mode, else deselect. False when
## there was nothing to back out of (main then opens the menu).
func back_out() -> bool:
	# The top-bar market popovers own Esc first.
	if top_bar != null and bool(top_bar.call("close_popovers")):
		return true
	if menu_popup.visible:
		menu_popup.call("back")
		return true
	if advisor_panel.visible:
		advisor_panel.close()
		return true
	if report_panel.visible:
		report_panel.close()
		return true
	if place_trade_panel.visible:
		close_place_trade()
		return true
	if hotkey_overlay != null and hotkey_overlay.visible:
		hotkey_overlay.close()
		return true
	if battle_panel != null and battle_panel.visible:
		battle_panel.close()
		return true
	for p: Control in [picker, form, modal, log_panel, armies_popup]:
		if p.visible:
			if p == modal:
				p.call("close")
			else:
				p.hide()
			return true
	if pending != "":
		cancel_target()
		return true
	if build_mode:
		exit_build_mode()
		return true
	if selection.get("kind", "none") != "none":
		deselect()
		return true
	return false


# --- Target mode (Attack / Raid wait for a click) -----------------------------

func begin_target(order: String) -> void:
	pending = order
	_route_waypoint = ""
	_target_hint()
	hint.show()
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)


func cancel_target() -> void:
	pending = ""
	_route_waypoint = ""
	if hint != null:
		hint.hide()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _target_hint() -> void:
	var verb: String = "raid" if pending == "raid" else "attack"
	_hint_label.text = "Click a town to %s. Esc to cancel" % verb
	if Game.map_style == MapGen.CLASSIC:
		_hint_label.text += " · Pick a road junction for a detour" if _route_waypoint == "" \
			else " · Via %s (click again to clear)" % _waypoint_name(_route_waypoint)


static func _waypoint_name(id: String) -> String:
	var name_at_node: String = Game.roads.nodes[id]["name"]
	if name_at_node == "":
		name_at_node = MapOverlay.node_name(id)
	return name_at_node if name_at_node != "" else "road junction"


func choose_route_waypoint(id: String) -> bool:
	if pending == "" or Game.map_style != MapGen.CLASSIC \
			or Game.roads.nodes.get(id, {}).get("kind", "") != "waypoint":
		return false
	_route_waypoint = "" if _route_waypoint == id else id
	hover_target("")
	return true


## Left-click while targeting. True when the order went out.
func click_target(site_id: String) -> bool:
	var a: Army = selected_army()
	var order: int = Army.Order.RAID if pending == "raid" else Army.Order.ATTACK
	var verb: String = pending
	var via: String = _route_waypoint
	if a != null and site_id != "" and via != "" and Game.preview_order(a.id, order, site_id, via).is_empty():
		_hint_label.text = "No route through %s. Choose another junction." % _waypoint_name(via)
		return false
	cancel_target()
	if a == null or site_id == "":
		return false
	var ok: bool = Game.issue_order(a.id, order, site_id, via)
	if ok:
		AlertBus.notify_launch(a)
	else:
		Game.log_event("%s can't %s: %s" % [a.name, verb, Game.order_block_reason(a.id, order, site_id, via)])
	refresh()
	_show_current_route()
	return ok


## Mouse over a site while targeting: dotted route preview with ETA.
func hover_target(site_id: String) -> void:
	var a: Army = selected_army()
	if pending == "" or a == null or route_preview == null:
		return
	var order: int = Army.Order.RAID if pending == "raid" else Army.Order.ATTACK
	var pv: Dictionary = {}
	if site_id != "":
		pv = Game.preview_order(a.id, order, site_id, _route_waypoint)
	elif _route_waypoint != "":
		pv = Game.preview_order(a.id, Army.Order.HALT, _route_waypoint)
	if pv.is_empty() or (pv["path"] as Array).is_empty():
		_show_current_route()
		_target_hint()
		if site_id != "" and _route_waypoint != "":
			_hint_label.text = "No route through %s. Choose another junction." % _waypoint_name(_route_waypoint)
		return
	var r: Dictionary = pv["route"]
	route_preview.call("show_route", r["path"], float(r["travelled"]), float(pv["eta"]))
	if site_id == "":
		_target_hint()
		return
	_hint_label.text = "%s %s · ETA %s · %s. Esc to cancel" % ["Raid" if pending == "raid" else "Attack",
		Game.site(site_id).display_name if Game.site(site_id) != null else site_id,
		Game.format_clock(float(pv["eta"])), ActionCatalog.outcome_band(a.units, site_id)]
	if _route_waypoint != "":
		_hint_label.text += " · Via %s" % _waypoint_name(_route_waypoint)
	if String(pv.get("terrain_text", "")) != "":
		# Combat v3 (issue #161): where the fight would be.
		_hint_label.text += " · " + String(pv["terrain_text"])


func _show_current_route() -> void:
	if route_preview == null:
		return
	var a: Army = selected_army()
	if a != null and a.state == Army.State.MARCHING:
		route_preview.call("show_route", a.path, a.travelled, Game.army_eta(a))
	else:
		route_preview.call("clear")


## Right-click shortcut with an own army selected: repeats a visible button
## (Attack on a rival site, Defend Walls on your own, Halt on a road point).
func right_click(site_id: String, road_node: String) -> bool:
	var a: Army = selected_army()
	if a == null:
		return false
	var s: Town = Game.site(site_id)
	if s != null and s.owner != Game.PLAYER_TOWN:
		begin_target("attack")
		return click_target(site_id)
	if s != null:
		return Game.issue_order(a.id, Army.Order.DEFEND_WALLS, site_id)
	if road_node != "":
		var ok: bool = Game.issue_order(a.id, Army.Order.HALT, road_node)
		_show_current_route()
		return ok
	return false


# --- Build mode (issue #139) -----------------------------------------------

func _build_build_mode_ui() -> void:
	# HUD Build button: always one click from build mode, above the minimap.
	build_button = Button.new()
	build_button.name = "BuildModeButton"
	build_button.theme_type_variation = "GoldButton"
	UiTheme.set_button_icon(build_button, "build")
	build_button.text = "Build"
	Settings.changed.connect(_refresh_build_shortcut)
	_refresh_build_shortcut()
	build_button.focus_mode = Control.FOCUS_NONE
	build_button.custom_minimum_size.y = TouchMap.CONTROL_TARGET if TouchMap.available() else 42.0
	build_button.pressed.connect(toggle_build_mode)
	add_child(build_button)
	# Build-mode bar: what to do, the zone legend and a Done button.
	build_bar = PanelContainer.new()
	build_bar.name = "BuildBar"
	var sb := UiTheme.panel_box()
	sb.border_color = UiTheme.GOLD
	build_bar.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	build_bar.add_child(row)
	var title := Label.new()
	title.text = "BUILD MODE"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
	row.add_child(title)
	var legend := VBoxContainer.new()
	legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend.add_theme_constant_override("separation", 0)
	row.add_child(legend)
	var zones := HFlowContainer.new()
	zones.add_theme_constant_override("h_separation", UiTheme.GAP)
	legend.add_child(zones)
	for z: Array in [[UiTheme.ZONE_INSIDE, "Inside the walls"], [UiTheme.ZONE_OUTSIDE, "Outside +25%"], [UiTheme.ZONE_LOCKED, "Locked"]]:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		zones.add_child(chip)
		var sw := ColorRect.new()
		sw.color = z[0]
		sw.custom_minimum_size = Vector2(12, 12)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.add_child(sw)
		var zl := Label.new()
		zl.text = z[1]
		zl.add_theme_font_size_override("font_size", 12)
		chip.add_child(zl)
	_build_bar_label = Label.new()
	_build_bar_label.name = "Hint"
	_build_bar_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_bar_label.add_theme_font_size_override("font_size", 11)
	_build_bar_label.add_theme_color_override("font_color", UiTheme.MUTED)
	legend.add_child(_build_bar_label)
	var done := Button.new()
	done.name = "Done"
	done.text = "Done"
	done.theme_type_variation = "GoldButton"
	done.tooltip_text = "Leave build mode (Esc / right-click)"
	done.focus_mode = Control.FOCUS_NONE
	done.custom_minimum_size = Vector2(72, TouchMap.CONTROL_TARGET) if TouchMap.available() else Vector2(84, 34)
	done.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	done.pressed.connect(exit_build_mode)
	row.add_child(done)
	build_bar.hide()
	add_child(build_bar)
	# Plot tooltip that follows the mouse in build mode.
	plot_tip = PanelContainer.new()
	plot_tip.name = "PlotTip"
	plot_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plot_tip.add_theme_stylebox_override("panel", UiTheme.panel_box())
	_plot_tip_label = RichTextLabel.new()
	_plot_tip_label.bbcode_enabled = true
	_plot_tip_label.fit_content = true
	_plot_tip_label.scroll_active = false
	_plot_tip_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_plot_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plot_tip_label.add_theme_font_size_override("normal_font_size", 12)
	_plot_tip_label.add_theme_font_size_override("bold_font_size", 14)
	plot_tip.add_child(_plot_tip_label)
	plot_tip.hide()
	add_child(plot_tip)


func toggle_build_mode() -> void:
	if build_mode:
		exit_build_mode()
	else:
		enter_build_mode()


## Build mode: frame the managed town, light up its free plots.
func enter_build_mode() -> void:
	var t: Town = Game.player_town()
	if t == null:
		Sfx.error()
		return
	cancel_target()
	if modal.visible:
		modal.call("close")
	build_mode = true
	_refresh_build_bar()
	UiMotion.reveal(build_bar)
	UiMotion.select_button(build_button)
	if camera_rig != null:
		_camera_before = {"position": camera_rig.position, "distance": float(camera_rig.get("distance"))}
		camera_rig.call("glide", Game.roads.position_of(t.id), BUILD_MODE_DISTANCE)
	Sfx.build_mode(true)
	build_mode_changed.emit(true)


## Leaves build mode: highlights off, the camera goes back where it was.
func exit_build_mode() -> void:
	if not build_mode:
		return
	build_mode = false
	plot_tip.hide()
	UiMotion.dismiss(build_bar)
	UiMotion.select_button(build_button)
	if camera_rig != null and not _camera_before.is_empty():
		camera_rig.call("glide", _camera_before["position"], float(_camera_before["distance"]))
	_camera_before = {}
	Sfx.build_mode(false)
	build_mode_changed.emit(false)


## Close enough to read the 16 plots, far enough to see the whole field ring.
const BUILD_MODE_DISTANCE := 78.0


func _refresh_build_bar() -> void:
	var t: Town = Game.player_town()
	if t == null or _build_bar_label == null:
		return
	var free: int = 0
	for p: Dictionary in t.plots:
		if p["building"] == "":
			free += 1
	var left: int = t.plot_cap() - t.plots_used()
	var main: String = ("Click a glowing plot  ·  Plots %d/%d" % [t.plots_used(), t.plot_cap()]) if left > 0 \
		else "Plots %d/%d: upgrade the Town Hall for more" % [t.plots_used(), t.plot_cap()]
	_build_bar_label.text = main.replace("Click", "Tap") if TouchMap.available() \
		else main + "  ·  Walls: upgrade from the Town Hall"


## Mouse over plot `index` of the managed town (-1 = none) at `screen`.
func hover_plot(index: int, screen: Vector2) -> void:
	var t: Town = Game.player_town()
	if not build_mode or t == null or index < 0 or index >= t.plots.size():
		plot_tip.hide()
		return
	var was: bool = plot_tip.visible and int(plot_tip.get_meta("plot", -1)) == index
	_plot_tip_label.text = plot_tip_text(t, index)
	plot_tip.set_meta("plot", index)
	plot_tip.reset_size()
	var vp: Vector2 = get_viewport_rect().size
	var at: Vector2 = screen + Vector2(18, 18)
	at.x = minf(at.x, vp.x - plot_tip.size.x - 8)
	at.y = minf(at.y, vp.y - plot_tip.size.y - 8)
	plot_tip.position = at
	if not was:
		plot_tip.show()
		UiMotion.fade_in(plot_tip, 0.2)
		Sfx.hover()


## Tooltip for plot `i`: zone, what it is good for, what stands there.
static func plot_tip_text(t: Town, i: int) -> String:
	var p: Dictionary = t.plots[i]
	var inside: bool = bool(p["inside"])
	var col: String = (UiTheme.ZONE_INSIDE if inside else UiTheme.ZONE_OUTSIDE).to_html(false)
	var lines: PackedStringArray = []
	lines.append("[b][color=#%s]%s[/color][/b]  ·  Plot %d" % [col, "Inside the walls" if inside else "Outside the walls", i + 1])
	lines.append("Safe until the town is captured" if inside else "+25% output  ·  Raiders can burn it")
	var b: String = String(p["building"])
	if b != "":
		var d: Dictionary = Defs.building(b)
		var lv: int = int(p["level"])
		lines.append("[b]%s[/b] %s" % [d["name"], "under construction" if lv <= 0 else "L%d" % lv])
		if bool(p["burned"]):
			lines.append("[color=#%s]Burned: repair it to produce again[/color]" % UiTheme.RED.to_html(false))
		lines.append("[color=#%s]Click to manage[/color]" % UiTheme.MUTED.to_html(false))
	elif t.plots_used() >= t.plot_cap():
		lines.append("[color=#%s]Locked: Plots %d/%d, upgrade the Town Hall[/color]" % [UiTheme.ZONE_LOCKED.to_html(false), t.plots_used(), t.plot_cap()])
	else:
		lines.append("For: %s" % ("economic and civic buildings" if inside else "Woodcutter, Quarry, Iron Mine, Farm"))
		lines.append("[color=#%s]Click to build[/color]" % UiTheme.GOLD_LIGHT.to_html(false))
	return "\n".join(lines)


## Left-click on plot `index` of the managed town in build mode. An empty
## plot opens its filtered build grid; a built one is selected. Returns what
## happened: "grid", "selected", "locked" or "".
func pick_plot(index: int) -> String:
	var t: Town = Game.player_town()
	if t == null or index < 0 or index >= t.plots.size():
		return ""
	plot_tip.hide()
	var sel: Dictionary = ActionCatalog.sel_building(t.id, Town.plot_target(index))
	if t.plots[index]["building"] != "":
		select(sel)
		Sfx.plot_pick()
		return "selected"
	if t.plots_used() >= t.plot_cap():
		Sfx.error()
		Game.log_event("Plots %d/%d: upgrade the Town Hall to build more" % [t.plots_used(), t.plot_cap()])
		return "locked"
	select(sel)
	Sfx.plot_pick()
	open_modal("build")
	return "grid"


func _on_build_placed(index: int, building_id: String) -> void:
	modal.call("close")
	var t: Town = Game.player_town()
	if t != null and index >= 0 and index < t.plots.size():
		Game.log_event("%s started %s the walls" % [Defs.building(building_id)["name"], "inside" if bool(t.plots[index]["inside"]) else "outside"])
	select(ActionCatalog.sel_none())
	if build_mode:
		_refresh_build_bar()


func _refresh_army_shortcut(button: Button) -> void:
	button.tooltip_text = "Select your army (%s)" % OS.get_keycode_string(Keybinds.code_for("select_army", KEY_SPACE))


func _refresh_build_shortcut() -> void:
	UiAccessibility.set_tip(build_button,
		"Build mode (%s): pick a glowing plot on the map" % ActionCatalog.key_label("build"))

extends Control
## Phase C match UI (docs/PHASE_C_ADDENDUM.md C1, C2, C4): Civ top bar,
## AoE bottom command panel (portrait | 5x3 action grid | minimap), queue
## chips, toasts, the target-mode hint bar, and the pop-ups (sub-screen
## modal, army picker, New Army / Split form, log, armies list, menu).
## Owns the selection; every action is a visible button in the grid and
## goes through ActionCatalog.

signal army_selected(army_id: int)

const GRID_COLS := 5
const GRID_SLOTS := 15

var selection: Dictionary = ActionCatalog.sel_none()
## "attack" / "raid" while waiting for a target click, else "".
var pending: String = ""
## Set by main.
var camera_rig: Node3D
var route_preview: Node3D

var top_bar: PanelContainer
var panel: PanelContainer
var grid: GridContainer
var minimap: Control
var queue_chips: HBoxContainer
var toasts: VBoxContainer
var hint: PanelContainer
var modal: PanelContainer
var picker: PanelContainer
var form: PanelContainer
var log_panel: PanelContainer
var armies_popup: PanelContainer
var menu_popup: Control
var trade_strip: Control
var place_trade_panel: Control
var buttons: Dictionary = {}
var _grid_ids: Array[String] = []
var _portrait_title: Label
var _portrait_sub: Label
var _portrait_lines: Label
var _portrait_bar: ProgressBar
var _portrait_bar_text: Label
var _banner: Label
var _hint_label: Label
var _log_label: Label
var _armies_list: VBoxContainer
var _timer: float = 0.0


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
	queue_chips = preload("res://scripts/ui/queue_chips.gd").new()
	queue_chips.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	queue_chips.offset_left = 8
	queue_chips.offset_top = -UiTheme.PANEL_H - 40
	queue_chips.offset_bottom = -UiTheme.PANEL_H - 6
	queue_chips.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(queue_chips)
	toasts = preload("res://scripts/ui/toasts.gd").new()
	toasts.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	toasts.offset_left = -UiTheme.STRIP_W - 330
	toasts.offset_right = -UiTheme.STRIP_W - 8
	toasts.offset_top = UiTheme.TOP_BAR_H + 8
	toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(toasts)
	_build_hint()
	trade_strip = preload("res://scripts/ui/trade_strip.gd").new()
	trade_strip.set("top_bar", top_bar)
	trade_strip.connect("place_trade_pressed", open_place_trade)
	add_child(trade_strip)
	modal = preload("res://scripts/ui/sub_modal.gd").new()
	modal.connect("place_trade_requested", open_place_trade)
	add_child(modal)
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
	Game.army_removed.connect(_on_army_removed)
	select(ActionCatalog.sel_none())


func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	SiteLabel.hidden_by_ui = false


## True while the pause menu or any centred modal / pop-up is open.
func overlay_open() -> bool:
	return modal.visible or picker.visible or form.visible or menu_popup.visible or place_trade_panel.visible


# --- Layout -----------------------------------------------------------------

func _build_panel() -> void:
	panel = PanelContainer.new()
	panel.name = "CommandPanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -UiTheme.PANEL_H
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var sb := UiTheme.panel_box()
	sb.set_corner_radius_all(0)
	sb.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	var row := HBoxContainer.new()
	row.name = "Zones"
	panel.add_child(row)
	# LEFT ~30%: portrait.
	var left := PanelContainer.new()
	left.name = "Portrait"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 30
	left.clip_contents = true
	row.add_child(left)
	var lrow := HBoxContainer.new()
	left.add_child(lrow)
	_banner = Label.new()
	_banner.name = "Banner"
	_banner.custom_minimum_size = Vector2(56, 0)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_banner.add_theme_font_size_override("font_size", 44)
	lrow.add_child(_banner)
	var lcol := VBoxContainer.new()
	lcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lrow.add_child(lcol)
	_portrait_title = Label.new()
	_portrait_title.name = "Title"
	_portrait_title.theme_type_variation = "Heading"
	_portrait_title.add_theme_font_size_override("font_size", 18)
	_portrait_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lcol.add_child(_portrait_title)
	_portrait_sub = Label.new()
	_portrait_sub.name = "Subtitle"
	_portrait_sub.add_theme_font_size_override("font_size", 12)
	_portrait_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lcol.add_child(_portrait_sub)
	_portrait_lines = Label.new()
	_portrait_lines.name = "Lines"
	_portrait_lines.add_theme_font_size_override("font_size", 12)
	_portrait_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_portrait_lines.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_portrait_lines.clip_text = true
	lcol.add_child(_portrait_lines)
	_portrait_bar = ProgressBar.new()
	_portrait_bar.name = "Bar"
	_portrait_bar.max_value = 1.0
	_portrait_bar.show_percentage = false
	_portrait_bar.custom_minimum_size.y = 8
	lcol.add_child(_portrait_bar)
	_portrait_bar_text = Label.new()
	_portrait_bar_text.add_theme_font_size_override("font_size", 11)
	lcol.add_child(_portrait_bar_text)
	# MIDDLE ~45%: 5x3 action grid.
	var mid := CenterContainer.new()
	mid.name = "Actions"
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 45
	row.add_child(mid)
	grid = GridContainer.new()
	grid.name = "Grid"
	grid.columns = GRID_COLS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	mid.add_child(grid)
	# RIGHT ~25%: square minimap.
	var right := AspectRatioContainer.new()
	right.name = "MinimapZone"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 25
	row.add_child(right)
	minimap = preload("res://scripts/ui/minimap.gd").new()
	right.add_child(minimap)


func _build_hint() -> void:
	hint = PanelContainer.new()
	hint.name = "HintBar"
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_left = -220
	hint.offset_right = 220
	hint.offset_top = -UiTheme.PANEL_H - 44
	hint.offset_bottom = -UiTheme.PANEL_H - 8
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiTheme.panel_box()
	sb.border_color = UiTheme.GOLD
	hint.add_theme_stylebox_override("panel", sb)
	_hint_label = Label.new()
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
	_log_label = Label.new()
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_label.add_theme_font_size_override("font_size", 12)
	scroll.add_child(_log_label)


func _build_armies_popup() -> void:
	armies_popup = _popup("ArmiesPopup", 320, 220)
	_armies_list = VBoxContainer.new()
	armies_popup.add_child(_armies_list)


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
	var show_it: bool = not p.visible
	for other: Control in [log_panel, armies_popup, menu_popup]:
		other.hide()
	p.visible = show_it
	if p == log_panel:
		_log_label.text = "\n".join(Game.events) if not Game.events.is_empty() else "Nothing yet"
	elif p == armies_popup:
		_refresh_armies_list()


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

func select(sel: Dictionary) -> void:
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
	# Toasts share the top-right corner with the centred pop-ups: hide them meanwhile.
	toasts.visible = not (modal.visible or picker.visible or form.visible or log_panel.visible or armies_popup.visible or menu_popup.visible or place_trade_panel.visible)
	# At narrow scaled sizes the centred modal can reach the right edge; give it
	# the stage while it is open and bring the offer strip back afterwards.
	var narrow: bool = get_viewport_rect().size.x < 1120.0
	trade_strip.visible = not place_trade_panel.visible and not (modal.visible and narrow)
	_timer += delta
	if _timer >= 0.25:
		_timer = 0.0
		refresh()


func refresh() -> void:
	if selection.get("kind", "") in ["own_army", "enemy_army"] and Game.army(int(selection["army"])) == null:
		deselect()
		return
	var p: Dictionary = InfoText.portrait(selection)
	_portrait_title.text = String(p["title"])
	_portrait_sub.text = String(p["subtitle"])
	_portrait_lines.text = "\n".join(p["lines"])
	_banner.text = UiTheme.banner_shape(String(p["owner"]))
	_banner.add_theme_color_override("font_color", p["color"])
	var bar: float = float(p["bar"])
	_portrait_bar.visible = bar >= 0.0
	_portrait_bar_text.visible = bar >= 0.0
	_portrait_bar.value = bar
	_portrait_bar_text.text = String(p["bar_text"])
	for id: String in buttons:
		(buttons[id] as ActionButton).update_for(selection)


# --- Actions ----------------------------------------------------------------

## Grid button or hotkey. Returns what happened (see ActionCatalog.run).
func press(id: String) -> String:
	var result: String = ActionCatalog.run(selection, id)
	if result == "blocked":
		var reason: String = ActionCatalog.disabled_reason(selection, id)
		if reason != "":
			Game.log_event("%s: %s" % [ActionCatalog.label(id), reason])
		return result
	if result.begins_with("modal:"):
		open_modal(result.substr(6))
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
	close_place_trade()
	if get_viewport_rect().size.x < 1120.0:
		trade_strip.hide()
	modal.call("open", tab, selection)


## Opens the right-side Place Trade panel; the offer strip steps aside.
func open_place_trade() -> void:
	if modal.visible:
		modal.hide()
	for p: Control in [picker, form, log_panel, armies_popup]:
		p.hide()
	trade_strip.hide()
	place_trade_panel.call("open")


func close_place_trade() -> void:
	if place_trade_panel != null and place_trade_panel.visible:
		place_trade_panel.hide()
	if trade_strip != null:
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
	var id: String = ActionCatalog.action_for_key(selection, keycode)
	if id == "":
		return false
	press(id)
	return true


## Esc: close a pop-up, else cancel target mode, else deselect. False when
## there was nothing to back out of (main then opens the menu).
func back_out() -> bool:
	if menu_popup.visible:
		menu_popup.call("back")
		return true
	if place_trade_panel.visible:
		close_place_trade()
		return true
	for p: Control in [picker, form, modal, log_panel, armies_popup]:
		if p.visible:
			p.hide()
			return true
	if pending != "":
		cancel_target()
		return true
	if selection.get("kind", "none") != "none":
		deselect()
		return true
	return false


# --- Target mode (Attack / Raid wait for a click) -----------------------------

func begin_target(order: String) -> void:
	pending = order
	_hint_label.text = "Click a town to %s. Esc to cancel" % ("raid" if order == "raid" else "attack")
	hint.show()
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)


func cancel_target() -> void:
	pending = ""
	if hint != null:
		hint.hide()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## Left-click while targeting. True when the order went out.
func click_target(site_id: String) -> bool:
	var a: Army = selected_army()
	var order: int = Army.Order.RAID if pending == "raid" else Army.Order.ATTACK
	var verb: String = pending
	cancel_target()
	if a == null or site_id == "":
		return false
	var ok: bool = Game.issue_order(a.id, order, site_id)
	if not ok:
		Game.log_event("%s can't %s: %s" % [a.name, verb, Game.order_block_reason(a.id, order, site_id)])
	refresh()
	_show_current_route()
	return ok


## Mouse over a site while targeting: dotted route preview with ETA.
func hover_target(site_id: String) -> void:
	var a: Army = selected_army()
	if pending == "" or a == null or route_preview == null:
		return
	var order: int = Army.Order.RAID if pending == "raid" else Army.Order.ATTACK
	var pv: Dictionary = Game.preview_order(a.id, order, site_id) if site_id != "" else {}
	if pv.is_empty() or (pv["path"] as Array).is_empty():
		_show_current_route()
		return
	var r: Dictionary = pv["route"]
	route_preview.call("show_route", r["path"], float(r["travelled"]), float(pv["eta"]))
	_hint_label.text = "%s %s · ETA %s · %s. Esc to cancel" % ["Raid" if pending == "raid" else "Attack",
		Game.site(site_id).display_name if Game.site(site_id) != null else site_id,
		Game.format_clock(float(pv["eta"])), ActionCatalog.outcome_band(a.units, site_id)]


func _show_current_route() -> void:
	if route_preview == null:
		return
	var a: Army = selected_army()
	if a != null and a.state == Army.State.MARCHING:
		route_preview.call("show_route", a.path, a.travelled, a.eta())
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

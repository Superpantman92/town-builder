extends Control
## Phase A army UI (placeholder styling; Phase C restyles): the roster rail
## (left), the New Army / Split panel with per-unit sliders, the command bar
## (bottom centre, A R O W H B X) and the right-click [Attack] [Raid] radial.
## Every action goes through Game.create_army / split / merge / issue_order.

signal army_selected(army_id: int)

const ORDER_BAR: Array[int] = [Army.Order.ATTACK, Army.Order.RAID, Army.Order.DEFEND_OUTSKIRTS,
	Army.Order.DEFEND_WALLS, Army.Order.HALT, Army.Order.RETURN, Army.Order.RETREAT]
const KEYS := {KEY_A: Army.Order.ATTACK, KEY_R: Army.Order.RAID, KEY_O: Army.Order.DEFEND_OUTSKIRTS,
	KEY_W: Army.Order.DEFEND_WALLS, KEY_H: Army.Order.HALT, KEY_B: Army.Order.RETURN, KEY_X: Army.Order.RETREAT}

var selected_id: int = -1
## ATTACK or RAID while waiting for a left-click on the target, else NONE.
var pending_order: int = Army.Order.NONE
## Set by main: shows dotted routes with an ETA chip.
var route_preview: Node3D

var rail: VBoxContainer
var bar: HBoxContainer
var forms: PanelContainer
var radial: PanelContainer
var _bar_buttons: Dictionary = {}
var _sliders: Dictionary = {}
var _form_title: Label
## "new" or "split".
var _form_mode: String = "new"
var _hint: Label
var _radial_target: String = ""
var _refresh_timer: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_rail()
	_build_bar()
	_build_form()
	_build_radial()
	Game.army_removed.connect(func(id: int) -> void:
		if id == selected_id:
			select(-1))
	refresh()


func _panel(p_name: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = p_name
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.082, 0.102, 0.133, 0.88)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	return p


func _build_rail() -> void:
	var p: PanelContainer = _panel("RosterRail")
	p.anchor_top = 0.0
	p.offset_left = 8
	p.offset_top = 150
	p.offset_right = 228
	rail = VBoxContainer.new()
	rail.name = "Cards"
	p.add_child(rail)


func _build_bar() -> void:
	var p: PanelContainer = _panel("CommandBar")
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = -300
	p.offset_right = 300
	p.offset_top = -64
	p.offset_bottom = -8
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	p.add_child(v)
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_hint)
	bar = HBoxContainer.new()
	bar.name = "Orders"
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(bar)
	for o: int in ORDER_BAR:
		var b := Button.new()
		b.name = Army.ORDER_NAMES[o].replace(" ", "")
		b.text = "%s %s" % [Army.ORDER_ICONS[o], Army.ORDER_KEYS[o]]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(command.bind(o))
		bar.add_child(b)
		_bar_buttons[o] = b
	p.visible = false


func _build_form() -> void:
	forms = _panel("ArmyForm")
	forms.offset_left = 236
	forms.offset_top = 150
	forms.offset_right = 520
	forms.visible = false


func _build_radial() -> void:
	radial = _panel("Radial")
	radial.visible = false
	var h := HBoxContainer.new()
	h.name = "Buttons"
	radial.add_child(h)
	for o: int in [Army.Order.ATTACK, Army.Order.RAID]:
		var b := Button.new()
		b.name = Army.ORDER_NAMES[o]
		b.text = "%s %s" % [Army.ORDER_ICONS[o], Army.ORDER_NAMES[o]]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			send_to(o, _radial_target)
			radial.visible = false)
		b.mouse_entered.connect(func() -> void: preview(o, _radial_target))
		h.add_child(b)


func _process(delta: float) -> void:
	_refresh_timer += delta
	if _refresh_timer >= 0.25:
		_refresh_timer = 0.0
		refresh()


func selected_army() -> Army:
	return Game.army(selected_id)


func select(army_id: int) -> void:
	selected_id = army_id
	pending_order = Army.Order.NONE
	radial.visible = false
	army_selected.emit(army_id)
	refresh()
	_show_current_route()


func _show_current_route() -> void:
	if route_preview == null:
		return
	var a: Army = selected_army()
	if a != null and a.state == Army.State.MARCHING:
		route_preview.show_route(a.path, a.travelled, a.eta())
	else:
		route_preview.clear()


# --- Roster rail -----------------------------------------------------------

func refresh() -> void:
	if rail == null:
		return
	for c: Node in rail.get_children():
		rail.remove_child(c)
		c.queue_free()
	var t: Town = Game.player_town()
	var g := Label.new()
	g.name = "Garrison"
	g.text = "Garrison: %d units" % (t.unit_count() if t != null else 0)
	g.tooltip_text = "Trained units muster here. Idle garrison defends the walls."
	rail.add_child(g)
	for a: Army in Game.armies_of(Game.PLAYER_TOWN):
		if a.name == "":
			continue
		var b := Button.new()
		b.name = "Army%d" % a.id
		b.toggle_mode = true
		b.button_pressed = a.id == selected_id
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var tail: String = "ETA " + Game.format_clock(ceilf(a.eta())) if a.state == Army.State.MARCHING else Army.STATE_NAMES[a.state]
		if a.engagement_id >= 0:
			tail = "⚔ In battle"
		elif a.state == Army.State.RAIDING:
			tail = "Raiding %d%%" % roundi(Game.raid_progress(a) * 100.0)
		b.text = "%s %s · %d · %d%% · %s" % [a.order_icon() if a.order_icon() != "" else "⚐", a.name, a.size(), roundi(a.strength() * 100.0), tail]
		b.tooltip_text = "%s: %s" % [a.name, a.order_name()]
		b.pressed.connect(select.bind(a.id))
		rail.add_child(b)
	var cap: int = Game.army_cap(Game.PLAYER_TOWN)
	var add := Button.new()
	add.name = "NewArmy"
	add.text = "+ New Army (%d/%d)" % [Game.armies_of_town(Game.PLAYER_TOWN).size(), cap]
	add.focus_mode = Control.FOCUS_NONE
	add.disabled = Game.armies_of_town(Game.PLAYER_TOWN).size() >= cap or t == null or t.unit_count() == 0
	add.tooltip_text = "Form an army from the garrison (cap 2, +1 per Barracks level from L3, max 4)"
	add.pressed.connect(open_form.bind("new"))
	rail.add_child(add)
	var a2: Army = selected_army()
	if a2 != null:
		var toggles := HBoxContainer.new()
		rail.add_child(toggles)
		var burn := CheckBox.new()
		burn.name = "BurnFields"
		burn.text = "Burn fields"
		burn.tooltip_text = "Raids set looted fields on fire (output 0 until repaired)"
		burn.focus_mode = Control.FOCUS_NONE
		burn.button_pressed = a2.burn_fields
		burn.toggled.connect(func(on: bool) -> void: Game.set_burn_fields(a2.id, on))
		toggles.add_child(burn)
		var last := CheckBox.new()
		last.name = "FightToTheLast"
		last.text = "Fight to the last"
		last.tooltip_text = "Never retreat on its own (normally the army runs home at 25% strength)"
		last.focus_mode = Control.FOCUS_NONE
		last.button_pressed = a2.fight_to_last
		last.toggled.connect(func(on: bool) -> void: Game.set_fight_to_last(a2.id, on))
		toggles.add_child(last)
	if a2 != null and a2.state != Army.State.MARCHING and a2.engagement_id < 0:
		var row := HBoxContainer.new()
		rail.add_child(row)
		var split := Button.new()
		split.name = "Split"
		split.text = "Split"
		split.focus_mode = Control.FOCUS_NONE
		split.disabled = a2.size() < 2
		split.pressed.connect(open_form.bind("split"))
		row.add_child(split)
		for other: Army in Game.armies_of(Game.PLAYER_TOWN):
			if other != a2 and Game.co_located(a2, other) and other.origin == a2.origin:
				var m := Button.new()
				m.name = "MergeInto%d" % other.id
				m.text = "Merge → %s" % other.name
				m.focus_mode = Control.FOCUS_NONE
				m.pressed.connect(func() -> void:
					if Game.merge_armies(a2.id, other.id):
						select(other.id))
				row.add_child(m)
		if a2.location() == a2.origin:
			var d := Button.new()
			d.name = "Disband"
			d.text = "Disband"
			d.focus_mode = Control.FOCUS_NONE
			d.pressed.connect(func() -> void: Game.disband_army(a2.id))
			row.add_child(d)
	_refresh_bar()


func _refresh_bar() -> void:
	var a: Army = selected_army()
	(bar.get_parent().get_parent() as Control).visible = a != null
	if a == null:
		return
	for o: int in _bar_buttons:
		var b: Button = _bar_buttons[o]
		var reason: String = ""
		if o != Army.Order.ATTACK and o != Army.Order.RAID:
			reason = Game.order_block_reason(a.id, o)
		elif a.order_locked():
			reason = Game.order_block_reason(a.id, o, "")
		b.disabled = reason != ""
		b.tooltip_text = "%s (%s)%s" % [Army.ORDER_NAMES[o], Army.ORDER_KEYS[o], "\n" + reason if reason != "" else ""]
	if pending_order != Army.Order.NONE:
		_hint.text = "%s: left-click a target town (Esc cancels)" % Army.ORDER_NAMES[pending_order]
	else:
		_hint.text = "%s · %s · %d units" % [a.name, a.order_name(), a.size()]


# --- New Army / Split form --------------------------------------------------

func open_form(mode: String) -> void:
	_form_mode = mode
	for c: Node in forms.get_children():
		forms.remove_child(c)
		c.queue_free()
	_sliders.clear()
	var v := VBoxContainer.new()
	forms.add_child(v)
	_form_title = Label.new()
	_form_title.text = "New Army" if mode == "new" else "Split %s" % selected_army().name
	v.add_child(_form_title)
	var source: Dictionary = Game.player_town().units if mode == "new" else selected_army().units
	for u: String in source:
		var row := HBoxContainer.new()
		v.add_child(row)
		var l := Label.new()
		l.custom_minimum_size.x = 120
		row.add_child(l)
		var s := HSlider.new()
		s.name = "Slider_" + u
		s.min_value = 0
		s.max_value = int(source[u])
		s.step = 1
		s.value = int(source[u]) if mode == "new" else 0
		s.custom_minimum_size.x = 120
		s.value_changed.connect(func(val: float) -> void: l.text = "%s %d" % [Defs.unit(u)["name"], int(val)])
		l.text = "%s %d" % [Defs.unit(u)["name"], int(s.value)]
		row.add_child(s)
		_sliders[u] = s
	var row2 := HBoxContainer.new()
	v.add_child(row2)
	var ok := Button.new()
	ok.name = "Confirm"
	ok.text = "Confirm"
	ok.pressed.connect(confirm_form)
	row2.add_child(ok)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(func() -> void: forms.visible = false)
	row2.add_child(cancel)
	forms.visible = true


func form_units() -> Dictionary:
	var out: Dictionary = {}
	for u: String in _sliders:
		var n: int = int((_sliders[u] as HSlider).value)
		if n > 0:
			out[u] = n
	return out


func set_form_value(unit_id: String, value: int) -> void:
	if _sliders.has(unit_id):
		(_sliders[unit_id] as HSlider).value = value


func confirm_form() -> Army:
	var a: Army = null
	if _form_mode == "new":
		a = Game.create_army(Game.PLAYER_TOWN, form_units())
	elif selected_army() != null:
		a = Game.split_army(selected_id, form_units())
	if a != null:
		forms.visible = false
		select(a.id)
	return a


# --- Orders -----------------------------------------------------------------

## Command bar / hotkey. ATTACK and RAID wait for a target click.
func command(order: int) -> void:
	var a: Army = selected_army()
	if a == null:
		return
	if order == Army.Order.ATTACK or order == Army.Order.RAID:
		pending_order = order
		_refresh_bar()
		return
	Game.issue_order(a.id, order)
	_show_current_route()
	refresh()


func send_to(order: int, target: String) -> bool:
	var a: Army = selected_army()
	pending_order = Army.Order.NONE
	if a == null or target == "":
		return false
	var ok: bool = Game.issue_order(a.id, order, target)
	if not ok:
		Game.log_event("%s can't %s: %s" % [a.name, Army.ORDER_NAMES[order].to_lower(), Game.order_block_reason(a.id, order, target)])
	_show_current_route()
	refresh()
	return ok


func preview(order: int, target: String) -> void:
	var a: Army = selected_army()
	if a == null or route_preview == null:
		return
	var pv: Dictionary = Game.preview_order(a.id, order, target)
	if pv.is_empty() or (pv["path"] as Array).is_empty():
		return
	var r: Dictionary = pv["route"]
	route_preview.show_route(r["path"], float(r["travelled"]), float(pv["eta"]))


## Right-click on a site with an army selected: radial for enemy towns.
func open_radial(site_id: String, screen_pos: Vector2) -> bool:
	var a: Army = selected_army()
	var s: Town = Game.site(site_id)
	if a == null or s == null or s.owner == a.owner or Game.diplomacy.allied(s.owner, a.owner):
		return false
	_radial_target = site_id
	radial.position = screen_pos + Vector2(-90, -60)
	radial.visible = true
	preview(Army.Order.RAID, site_id)
	return true


## Right-click on a road point with an army selected: "Hold here" (HALT at
## the nearest road node within `radius`). Returns true when ordered.
func hold_here(ground: Vector3, radius: float = 14.0) -> bool:
	var a: Army = selected_army()
	if a == null:
		return false
	var best: String = ""
	var best_d: float = radius
	for id: String in Game.roads.nodes:
		var d: float = Vector2(ground.x, ground.z).distance_to(Vector2(Game.roads.position_of(id).x, Game.roads.position_of(id).z))
		if d < best_d:
			best_d = d
			best = id
	if best == "":
		return false
	return send_to(Army.Order.HALT, best)


## Left-click on a site while ATTACK / RAID waits for a target.
func click_target(site_id: String) -> bool:
	if pending_order == Army.Order.NONE:
		return false
	return send_to(pending_order, site_id)


func handle_key(keycode: int) -> bool:
	if selected_army() == null:
		return false
	if keycode == KEY_ESCAPE and (pending_order != Army.Order.NONE or radial.visible or forms.visible):
		pending_order = Army.Order.NONE
		radial.visible = false
		forms.visible = false
		_show_current_route()
		return true
	if KEYS.has(keycode):
		command(int(KEYS[keycode]))
		return true
	return false

extends PanelContainer
## Army picker (C2): Raid / Capture from a town card, or Intercept an enemy
## army. One row per free army (plus the garrison for Raid / Capture) with
## ETA and a Favourable / Even / Risky band; click a row, then Send.
##
## Raids can hold up to 5 outer tiles (section 12 F). "Add tile" appends the
## target town's next richest outer plot; the panel shows total cost vs loot.

signal sent(army: Army)

var kind: String = "raid"
var target: String = ""
var enemy_id: int = -1
var options: Array[Dictionary] = []
var picked: int = -1
## Raid-only: [{town_id, plot}, ...] in visit order.
var targets: Array[Dictionary] = []
var _title: Label
var _list: VBoxContainer
var _send: Button
var _add_tile: Button
var _targets_label: Label
var _deal: Label
var _group := ButtonGroup.new()


func _ready() -> void:
	name = "ArmyPicker"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -240
	offset_right = 240
	offset_top = -260
	offset_bottom = -50
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var col := VBoxContainer.new()
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", UiTheme.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var close := Button.new()
	UiTheme.set_button_icon(close, "close")
	close.tooltip_text = "Cancel (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	head.add_child(close)
	_list = VBoxContainer.new()
	_list.name = "Options"
	col.add_child(_list)
	var target_row := HBoxContainer.new()
	col.add_child(target_row)
	_targets_label = Label.new()
	_targets_label.name = "Targets"
	_targets_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_targets_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_targets_label.add_theme_font_size_override("font_size", 11)
	target_row.add_child(_targets_label)
	_add_tile = Button.new()
	_add_tile.name = "AddTile"
	_add_tile.text = "+ Add tile"
	_add_tile.tooltip_text = "Add the next outer plot of this town (max 5). Shift-click a town to add tiles too."
	_add_tile.focus_mode = Control.FOCUS_NONE
	_add_tile.pressed.connect(add_tile)
	target_row.add_child(_add_tile)
	_deal = Label.new()
	_deal.name = "Deal"
	_deal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_deal.add_theme_font_size_override("font_size", 11)
	_deal.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.8))
	col.add_child(_deal)
	_send = Button.new()
	_send.name = "Send"
	_send.theme_type_variation = "GoldButton"
	_send.text = "Send"
	_send.tooltip_text = "Send the picked army (Enter)"
	_send.focus_mode = Control.FOCUS_NONE
	_send.pressed.connect(confirm)
	col.add_child(_send)
	hide()


func open(p_kind: String, p_target: String, p_enemy: int = -1) -> void:
	kind = p_kind
	target = p_target
	enemy_id = p_enemy
	var s: Town = Game.site(target)
	var where: String = s.display_name if s != null else "the road"
	_title.text = {"raid": "Raid %s", "capture": "Capture %s", "intercept": "Intercept on %s"}[kind] % where
	if kind == "intercept":
		var e: Army = Game.army(enemy_id)
		_title.text = "Intercept %s" % (e.name if e != null and e.name != "" else "the enemy army")
	targets.clear()
	if kind == "raid" and s != null and not s.is_fort:
		var order: Array[int] = Outskirts.richest_fields(s, int(Defs.mil("raid_max_fields")))
		if not order.is_empty():
			targets.append({"town_id": target, "plot": order[0]})
	_targets_label.visible = kind == "raid"
	_add_tile.visible = kind == "raid"
	_deal.visible = kind == "raid"
	options = ActionCatalog.picker_options(kind, target, enemy_id)
	for c: Node in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	picked = -1
	for i: int in options.size():
		var o: Dictionary = options[i]
		var b := Button.new()
		b.name = "Option%d" % i
		b.toggle_mode = true
		b.button_group = _group
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var reason: String = String(o.get("reason", ""))
		b.text = "%s · ETA %s · %s" % [o["label"], Game.format_clock(ceilf(float(o["eta"]))), o["band"]]
		b.disabled = reason != ""
		b.tooltip_text = reason if reason != "" else "Outcome estimate: %s" % o["band"]
		var band_col: Color = {"Favourable": UiTheme.GREEN, "Even": UiTheme.AMBER, "Risky": UiTheme.RED}.get(o["band"], UiTheme.TEXT)
		b.add_theme_color_override("font_color", band_col)
		b.pressed.connect(func() -> void: pick(i))
		_list.add_child(b)
		if picked < 0 and reason == "":
			picked = i
			b.set_pressed_no_signal(true)
	if options.is_empty():
		var l := Label.new()
		l.text = "No army available"
		l.add_theme_color_override("font_color", UiTheme.RED)
		_list.add_child(l)
	_refresh_targets()
	show()


func pick(i: int) -> void:
	picked = i
	_refresh_targets()


## Appends the target town's next richest outer plot not already in the list.
func add_tile() -> void:
	var t: Town = Game.site(target)
	if t == null or targets.size() >= int(Defs.econ("raid_max_targets")):
		return
	var used: Dictionary = {}
	for tgt: Dictionary in targets:
		used["%s:%d" % [tgt["town_id"], int(tgt["plot"])]] = true
	for plot: int in Outskirts.richest_fields(t, 10):
		var key: String = "%s:%d" % [target, plot]
		if not used.has(key):
			targets.append({"town_id": target, "plot": plot})
			break
	_refresh_targets()


func remove_last_tile() -> void:
	if not targets.is_empty():
		targets.pop_back()
	_refresh_targets()


func _units_for_picked() -> Dictionary:
	if picked < 0 or picked >= options.size():
		return {}
	if int(options[picked].get("army", -1)) >= 0:
		var a: Army = Game.army(int(options[picked]["army"]))
		return a.units.duplicate() if a != null else {}
	var home: Town = Game.player_town()
	return home.units.duplicate() if home != null else {}


func _refresh_targets() -> void:
	if kind != "raid":
		return
	var town: Town = Game.site(target)
	var parts: PackedStringArray = []
	for tgt: Dictionary in targets:
		var plot: int = int(tgt["plot"])
		var label: String = "plot %d" % (plot + 1)
		if town != null and plot >= 0 and plot < town.plots.size():
			var b: String = String(town.plots[plot]["building"])
			label = "%s #%d" % [Defs.building(b).get("name", "plot"), plot + 1]
		parts.append(label)
	_targets_label.text = "Tiles: " + (", ".join(parts) if not parts.is_empty() else "none") \
		+ (" (max %d)" % int(Defs.econ("raid_max_targets")))
	_add_tile.disabled = targets.size() >= int(Defs.econ("raid_max_targets")) or town == null
	if town != null and picked >= 0 and picked < options.size():
		var units: Dictionary = _units_for_picked()
		var plots: Array[int] = []
		for tgt: Dictionary in targets:
			plots.append(int(tgt["plot"]))
		var pv: Dictionary = Game.raid_preview(Game.player_town_id(), town.id, units, plots)
		var loot: Dictionary = pv.get("expected_loot", {})
		var loot_parts: PackedStringArray = []
		for r: String in Defs.RESOURCE_IDS:
			if float(loot.get(r, 0.0)) > 0.0:
				loot_parts.append(Currency.amount_text(r, float(loot[r])))
		var cost: int = int(pv.get("send_cost_gold", 0))
		_deal.text = "Reward %d%% · cost %s · expected loot %s" % [int(pv.get("reward_pct", 100)),
			Currency.format(cost), ", ".join(loot_parts) if not loot_parts.is_empty() else "nothing"]
	_send.disabled = picked < 0 or (kind == "raid" and targets.is_empty())


## "Send (Enter)" in the tooltip is a real binding while the picker is open.
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if k.pressed and not k.echo and (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER):
		confirm()
		get_viewport().set_input_as_handled()


func confirm() -> Army:
	if picked < 0 or picked >= options.size():
		return null
	if kind == "intercept" and not Game.army_visible(Game.army(enemy_id), Game.PLAYER_TOWN):
		hide()
		return null
	var a: Army = null
	if kind == "raid" and not targets.is_empty():
		var row: Dictionary = options[picked]
		if String(row.get("reason", "")) != "":
			return null
		var id: int = int(row.get("army", -1))
		if id >= 0:
			a = Game.army(id) if Game.issue_raid(id, targets) else null
		else:
			var home: Town = Game.player_town()
			a = Game.send_raid(home.id, targets, home.units.duplicate()) if home != null else null
	else:
		a = ActionCatalog.send_picked(kind, target, options[picked])
	if a != null:
		if int(options[picked]["army"]) >= 0 and kind != "intercept":
			AlertBus.notify_launch(a)
		hide()
		sent.emit(a)
	return a

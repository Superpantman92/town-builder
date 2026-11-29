extends PanelContainer
## "Send army" dialog: pick a target, unit counts, Raid or Capture, the burn
## toggle; shows path length, ETA and carry. Confirm calls Game.send_army,
## which issues a RAID / ATTACK order (the order API) for Raid / Capture.

var from_town: String = Game.PLAYER_TOWN
var _targets: OptionButton
var _target_ids: Array[String] = []
var _mode: OptionButton
var _burn: CheckBox
## unit id -> SpinBox
var _counts: Dictionary = {}
var _unit_box: VBoxContainer
var _info: Label
var _send: Button


func _ready() -> void:
	custom_minimum_size = Vector2(380, 0)
	var root := VBoxContainer.new()
	add_child(root)
	var head := HBoxContainer.new()
	root.add_child(head)
	var title := Label.new()
	title.text = "Send army"
	title.add_theme_font_size_override("font_size", 18)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	head.add_child(close)
	_targets = OptionButton.new()
	_targets.item_selected.connect(func(_i: int) -> void: _update_info())
	root.add_child(_targets)
	_mode = OptionButton.new()
	_mode.add_item("Raid", Army.Mode.RAID)
	_mode.add_item("Capture", Army.Mode.CAPTURE)
	_mode.item_selected.connect(func(_i: int) -> void: _update_info())
	root.add_child(_mode)
	_burn = CheckBox.new()
	_burn.text = "Burn up to 2 outer fields"
	root.add_child(_burn)
	_unit_box = VBoxContainer.new()
	root.add_child(_unit_box)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_font_size_override("font_size", 12)
	root.add_child(_info)
	_send = Button.new()
	_send.text = "Send"
	_send.focus_mode = Control.FOCUS_NONE
	_send.pressed.connect(confirm)
	root.add_child(_send)


## Opens the dialog for `p_from`, preselecting `target` when given.
func open(p_from: String, target: String = "") -> void:
	from_town = p_from
	var t: Town = Game.town(from_town)
	_targets.clear()
	_target_ids.clear()
	var ids: Array[String] = Game.town_order.duplicate()
	for f: String in Game.forts:
		ids.append(f)
	for id: String in ids:
		var s: Town = Game.site(id)
		if s.owner == t.owner:
			continue
		_target_ids.append(id)
		_targets.add_item("%s (%s)" % [s.display_name, Game.owner_name(s.owner)])
	var pick: int = maxi(_target_ids.find(target), 0)
	if not _target_ids.is_empty():
		_targets.select(pick)
	for c: Node in _unit_box.get_children():
		c.queue_free()
	_counts.clear()
	for u: String in Defs.unit_order:
		var have: int = int(t.units.get(u, 0))
		if have <= 0:
			continue
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = "%s (%d)" % [Defs.unit(u)["name"], have]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var spin := SpinBox.new()
		spin.min_value = 0
		spin.max_value = have
		spin.value = have
		spin.value_changed.connect(func(_v: float) -> void: _update_info())
		row.add_child(spin)
		_unit_box.add_child(row)
		_counts[u] = spin
	show()
	_update_info()


func target_id() -> String:
	if _target_ids.is_empty() or _targets.selected < 0:
		return ""
	return _target_ids[_targets.selected]


func picked_units() -> Dictionary:
	var out: Dictionary = {}
	for u: String in _counts:
		var n: int = int((_counts[u] as SpinBox).value)
		if n > 0:
			out[u] = n
	return out


func mode() -> Army.Mode:
	return _mode.get_selected_id() as Army.Mode


func set_mode(m: Army.Mode) -> void:
	_mode.select(_mode.get_item_index(m))
	_update_info()


func set_count(unit_id: String, n: int) -> void:
	if _counts.has(unit_id):
		(_counts[unit_id] as SpinBox).value = n


func _update_info() -> void:
	var target: String = target_id()
	_burn.visible = mode() == Army.Mode.RAID
	if target == "":
		_info.text = "No targets"
		_send.disabled = true
		return
	var units: Dictionary = picked_units()
	var path: Array[String] = Game.roads.shortest_path(from_town, target)
	var length: float = Game.roads.path_length(path)
	var speed: float = Army.march_speed(units)
	var lines: PackedStringArray = [
		"Road %d m  |  ETA %s  |  Carry %d" % [roundi(length), Game.format_clock(length / speed), int(Army.total_carry(units))],
	]
	var dest: Town = Game.site(target)
	if mode() == Army.Mode.CAPTURE:
		var wall: int = dest.level("wall")
		if wall >= int(Defs.mil("capture_needs_siege_engine_wall_level")) and int(units.get("siege_engine", 0)) <= 0:
			lines.append("Warning: Wall L%d, only a Siege Engine can breach it." % wall)
		lines.append("Capture needs %d units left after the battle." % int(Defs.mil("capture_min_units")))
	var reason: String = Game.send_block_reason(from_town, target, units, mode())
	if reason != "":
		lines.append(reason)
	_info.text = "\n".join(lines)
	_send.disabled = reason != ""


func confirm() -> Army:
	var a: Army = Game.send_army(from_town, target_id(), picked_units(), mode(), _burn.button_pressed)
	if a != null:
		hide()
	return a

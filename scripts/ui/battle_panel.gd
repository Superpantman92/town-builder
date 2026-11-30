class_name BattlePanel
extends PanelContainer
## Issue #170: compact live battle panel. Opens from a click on a battle on
## the map or the minimap, or with "." (latest battle). Shows both sides
## (commander, stance, veterancy, live unit counts per type with health and
## morale bars), the terrain, recent COUNTER! lines and a projected outcome
## bar, plus mid-battle commands for your armies: stance, Retreat, Commit
## reserves and Focus target (data/tactics.json). Refreshes 4x a second;
## the command buttons are only rebuilt when the armies in the fight change.

const REFRESH_S := 0.25

var engagement_id: int = -1
var title: Label
var info: Label
var outcome_bar: ProgressBar
var outcome_label: Label
var side_boxes: Array[VBoxContainer] = []
var events_label: Label
var commands: VBoxContainer
var reserves_button: Button
var _signature: String = ""
var _since: float = 0.0
var last_data: Dictionary = {}


func _ready() -> void:
	name = "BattlePanel"
	custom_minimum_size = Vector2(380, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	title = Label.new()
	title.name = "Title"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	head.add_child(title)
	var x := Button.new()
	x.name = "Close"
	UiTheme.set_button_icon(x, "close")
	x.tooltip_text = "Close (Esc)"
	x.focus_mode = Control.FOCUS_NONE
	x.custom_minimum_size = Vector2(32, 28)
	x.pressed.connect(close)
	head.add_child(x)
	info = Label.new()
	info.name = "Info"
	info.add_theme_font_size_override("font_size", 12)
	col.add_child(info)
	outcome_bar = ProgressBar.new()
	outcome_bar.name = "Outcome"
	outcome_bar.show_percentage = false
	outcome_bar.min_value = 0.0
	outcome_bar.max_value = 1.0
	outcome_bar.custom_minimum_size = Vector2(0, 10)
	outcome_bar.tooltip_text = "Projected outcome: share of the remaining fighting power (health x damage) on the left side"
	col.add_child(outcome_bar)
	outcome_label = Label.new()
	outcome_label.name = "OutcomeText"
	outcome_label.add_theme_font_size_override("font_size", 12)
	col.add_child(outcome_label)
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 8)
	col.add_child(sides)
	for i: int in 2:
		var b := VBoxContainer.new()
		b.name = "Side%d" % i
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_constant_override("separation", 2)
		sides.add_child(b)
		side_boxes.append(b)
	events_label = Label.new()
	events_label.name = "Events"
	events_label.add_theme_font_size_override("font_size", 11)
	events_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	events_label.modulate = Color(1.0, 0.85, 0.55)
	col.add_child(events_label)
	commands = VBoxContainer.new()
	commands.name = "Commands"
	commands.add_theme_constant_override("separation", 4)
	col.add_child(commands)
	hide()


func open_for(p_engagement_id: int) -> void:
	engagement_id = p_engagement_id
	_signature = ""
	refresh()
	if not visible:
		show()


func close() -> void:
	engagement_id = -1
	hide()


func _process(delta: float) -> void:
	if not visible:
		return
	_since += delta
	if _since >= REFRESH_S:
		_since = 0.0
		refresh()


func refresh() -> void:
	last_data = Game.battle_panel_data(engagement_id)
	if last_data.is_empty():
		close()
		return
	title.text = "%s at %s" % ["Siege" if bool(last_data["siege"]) else "Battle", String(last_data["place"])]
	var extra: PackedStringArray = [String(last_data["terrain"]), "%ds" % int(float(last_data["age"]))]
	if float(last_data["gate"]) >= 0.0:
		extra.append("gate %d%%" % roundi(float(last_data["gate"]) * 100.0))
	if float(last_data["capture"]) >= 0.0:
		extra.append("capture %d%%" % roundi(float(last_data["capture"]) * 100.0))
	info.text = " · ".join(extra)
	outcome_bar.value = float(last_data["projected"])
	outcome_label.text = BattleIntel.outcome_text(last_data)
	for i: int in 2:
		_fill_side(side_boxes[i], (last_data["sides"] as Array)[i])
	events_label.text = "\n".join(last_data["events"] as Array) if not (last_data["events"] as Array).is_empty() else ""
	var sig: String = _commands_signature(last_data)
	if sig != _signature:
		_signature = sig
		_build_commands(last_data)
	_update_reserves()


func _fill_side(box: VBoxContainer, side: Dictionary) -> void:
	for c: Node in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var head := Label.new()
	head.text = String(side["label"]) + (" (you)" if bool(side["mine"]) else "")
	head.add_theme_font_size_override("font_size", 13)
	head.modulate = UiTheme.GOLD if bool(side["mine"]) else Color(1, 0.75, 0.7)
	box.add_child(head)
	for a: Dictionary in side["armies"]:
		var l := Label.new()
		var bits: PackedStringArray = [String(a["name"]), String(a["stance_name"])]
		if String(a["commander"]) != "":
			bits.append(String(a["commander"]))
		if String(a["veterancy"]) != "":
			bits.append(String(a["veterancy"]))
		if bool(a["retreating"]):
			bits.append("retreating")
		if bool(a["focus"]):
			bits.append("focus")
		l.text = " · ".join(bits)
		l.add_theme_font_size_override("font_size", 11)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)
		for g: Dictionary in a["groups"]:
			box.add_child(_group_row(g))


func _group_row(g: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.tooltip_text = "%s: %d of %d standing, health %d%%, morale %d%%%s" % [String(g["name"]), int(g["alive"]),
		int(g["total"]), roundi(float(g["hp"]) * 100.0), roundi(float(g["morale"]) * 100.0), " (routed)" if bool(g["routed"]) else ""]
	var l := Label.new()
	l.text = "%s %d/%d" % [String(g["name"]), int(g["alive"]), int(g["total"])]
	l.add_theme_font_size_override("font_size", 11)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	row.add_child(l)
	for pair: Array in [[float(g["hp"]), Color(0.35, 0.8, 0.35)], [float(g["morale"]), Color(0.45, 0.6, 1.0)]]:
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.value = float(pair[0])
		bar.custom_minimum_size = Vector2(34, 6)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.modulate = pair[1]
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(bar)
	return row


static func _commands_signature(data: Dictionary) -> String:
	var bits: PackedStringArray = []
	for side: Dictionary in data["sides"]:
		for a: Dictionary in side["armies"]:
			if bool(a["mine"]) and int(a["id"]) >= 0:
				bits.append("%d:%s:%s:%s" % [int(a["id"]), String(a["stance"]), str(a["retreating"]), str(a["focus"])])
	return ",".join(bits)


func _build_commands(data: Dictionary) -> void:
	for c: Node in commands.get_children():
		commands.remove_child(c)
		c.queue_free()
	reserves_button = null
	var any: bool = false
	for side: Dictionary in data["sides"]:
		for a: Dictionary in side["armies"]:
			if not bool(a["mine"]) or int(a["id"]) < 0:
				continue
			any = true
			commands.add_child(_army_commands(a))
	if not any and int(data["my_side"]) < 0:
		return
	reserves_button = _cmd_button("CommitReserves", "Commit reserves", "", commit_reserves)
	commands.add_child(reserves_button)


func _army_commands(a: Dictionary) -> Control:
	var id: int = int(a["id"])
	var row := HFlowContainer.new()
	row.name = "Army%d" % id
	var l := Label.new()
	l.text = String(a["name"]) + ":"
	l.add_theme_font_size_override("font_size", 11)
	row.add_child(l)
	var done: bool = bool(a["retreating"])
	for st: String in Combat.stance_ids():
		var b := _cmd_button("Stance_" + st, Combat.stance_name(st), "", set_stance.bind(id, st))
		b.toggle_mode = true
		b.button_pressed = String(a["stance"]) == st
		b.disabled = done or String(a["stance"]) == st
		b.tooltip_text = "Leaving the field" if done else ("Already %s" % Combat.stance_name(st) if b.disabled else "Switch %s to %s" % [String(a["name"]), Combat.stance_name(st)])
		row.add_child(b)
	var reason: String = "" if not done else "Already leaving the field"
	if reason == "":
		reason = Game.order_block_reason(id, Army.Order.RETREAT)
	var r := _cmd_button("Retreat", "Retreat", "", retreat.bind(id))
	r.disabled = reason != ""
	r.tooltip_text = reason if reason != "" else "Pull %s out (free hits for the enemy while it runs; it heads home at +%d%% speed)" % [String(a["name"]),
		roundi((float(Defs.mil("retreat_speed_mult")) - 1.0) * 100.0)]
	row.add_child(r)
	var f := _cmd_button("Focus", "Focus target", "", toggle_focus.bind(id))
	f.toggle_mode = true
	f.button_pressed = bool(a["focus"])
	var freason: String = Game.focus_block_reason(id)
	f.disabled = done or freason != ""
	f.tooltip_text = freason if freason != "" else ("%s (enemy ranged / siege count as %d%% as far)" % [
		String(Tactics.value("focus_target", "tooltip", "")), roundi(float(Tactics.value("focus_target", "distance_mult", 0.4)) * 100.0)])
	row.add_child(f)
	return row


func _cmd_button(n: String, text: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	b.pressed.connect(cb)
	return b


func _update_reserves() -> void:
	if reserves_button == null:
		return
	var reason: String = Game.commit_reserves_block_reason(engagement_id)
	reserves_button.disabled = reason != ""
	if reason != "":
		reserves_button.tooltip_text = reason
	else:
		var c: Army = Game.reserve_candidates(engagement_id)[0]
		reserves_button.tooltip_text = "Send %s (%d units, nearest idle army) to join" % [c.name, c.size()]


func set_stance(army_id: int, stance_id: String) -> bool:
	var ok: bool = Game.set_army_stance(army_id, stance_id)
	refresh()
	return ok


func retreat(army_id: int) -> bool:
	var ok: bool = Game.issue_order(army_id, Army.Order.RETREAT)
	refresh()
	return ok


func toggle_focus(army_id: int) -> bool:
	var a: Army = Game.army(army_id)
	var ok: bool = a != null and Game.set_focus_target(army_id, not a.focus_target)
	refresh()
	return ok


func commit_reserves() -> Army:
	var a: Army = Game.commit_reserves(engagement_id)
	refresh()
	return a

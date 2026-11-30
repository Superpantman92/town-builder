class_name CommandersList
extends VBoxContainer
## Combat v3 (issue #161): the "Commanders" list in the Military tab. One row
## per commander of the player: initials badge, name, level / XP, traits,
## status, which army they lead (pick from the drop-down) and, at level 3,
## the new-trait choice. A Hire button below (gold, at the Military).
## Fallen commanders are listed last in grey ("Sir Aldric fell at Greywatch").

const TRAIT_CHOICES := 3

var _rows: VBoxContainer
var _hire: Button
var _head: Label
var _sig: String = ""


func _init() -> void:
	name = "Commanders"
	add_theme_constant_override("separation", 4)
	add_child(HSeparator.new())
	_head = Label.new()
	_head.text = "Commanders"
	_head.add_theme_color_override("font_color", UiTheme.GOLD)
	add_child(_head)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	add_child(_rows)
	_hire = Button.new()
	_hire.name = "Hire"
	_hire.focus_mode = Control.FOCUS_NONE
	_hire.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hire.pressed.connect(_on_hire)
	add_child(_hire)


func _ready() -> void:
	Game.commanders_changed.connect(refresh)
	refresh()


func _exit_tree() -> void:
	if Game.commanders_changed.is_connected(refresh):
		Game.commanders_changed.disconnect(refresh)


## Rebuilds the rows when something changed (cheap signature check).
func refresh() -> void:
	var owner_id: String = Game.PLAYER_TOWN
	var town_id: String = Game.player_town_id()
	var reason: String = Game.commander_hire_block_reason(town_id)
	var cost: int = Game.commander_hire_cost(town_id)
	_hire.text = "Hire commander (%s)" % (Currency.format(cost) if cost > 0 else "free")
	_hire.disabled = reason != ""
	_hire.tooltip_text = UiTheme.action_tooltip(reason, "A new named commander with 1-2 traits. Leads an army without one.")
	var sig: String = ""
	for c: Commander in Game.commanders_of(owner_id, true):
		sig += "%d:%d:%d:%d:%d:%d:%d:%s|" % [c.id, c.level, roundi(c.xp), c.status, c.army_id, int(c.trait_pick_pending), ceili(c.wounded_left), ",".join(PackedStringArray(c.traits))]
	for a: Army in Game.armies_of(owner_id):
		sig += "a%d%s" % [a.id, a.name]
	if sig == _sig:
		return
	_sig = sig
	for ch: Node in _rows.get_children():
		_rows.remove_child(ch)
		ch.queue_free()
	var mine: Array[Commander] = Game.commanders_of(owner_id, true)
	if mine.is_empty():
		_rows.add_child(_small("No commanders yet. Your first army gets one for free."))
	for c: Commander in mine:
		if c.is_alive():
			_rows.add_child(_row(c))
	for c: Commander in mine:
		if not c.is_alive():
			var l: Label = _small(c.fate if c.fate != "" else "%s has fallen" % c.name)
			l.modulate = Color(1, 1, 1, 0.5)
			_rows.add_child(l)


static func status_text(c: Commander) -> String:
	match c.status:
		Commander.Status.WOUNDED:
			return "Wounded (%s)" % Game.format_clock(ceilf(c.wounded_left))
		Commander.Status.DEAD:
			return "Fallen"
	var a: Army = Game.army(c.army_id) if c.army_id >= 0 else null
	return "Leads %s" % a.name if a != null else "In reserve"


static func row_text(c: Commander) -> String:
	var nxt: String = ""
	if c.level < Commander.max_level():
		nxt = " (XP %d/%d)" % [roundi(c.xp), roundi(Commander.xp_for_level(c.level + 1))]
	return "%s · L%d%s · %s · %s" % [c.hero_name(), c.level, nxt, c.traits_text(), status_text(c)]


func _row(c: Commander) -> Control:
	var box := VBoxContainer.new()
	box.name = "Commander_%d" % c.id
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	row.add_child(badge(c))
	var l := Label.new()
	l.text = row_text(c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 12)
	var tips: PackedStringArray = []
	for t: String in c.traits:
		tips.append("%s: %s" % [Commander.trait_name(t), String(Commander.trait_def(t).get("short", ""))])
	tips.append("Battles %d · victories %d · kills %d" % [c.battles, c.victories, c.kills])
	l.tooltip_text = "\n".join(tips)
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(l)
	for t: String in c.traits:
		var picture: TextureRect = UiTheme.icon_rect(t, 24)
		picture.mouse_filter = Control.MOUSE_FILTER_PASS
		picture.tooltip_text = "%s — %s" % [Commander.trait_name(t), Commander.trait_def(t).get("short", "")]
		row.add_child(picture)
	var pick := OptionButton.new()
	pick.name = "Lead"
	pick.focus_mode = Control.FOCUS_NONE
	pick.add_theme_font_size_override("font_size", 12)
	pick.add_item("Reserve", -1)
	var sel: int = 0
	for a: Army in Game.armies_of(Game.PLAYER_TOWN):
		if a.name == "":
			continue
		pick.add_item(a.name, a.id)
		if a.id == c.army_id:
			sel = pick.item_count - 1
	pick.select(sel)
	pick.tooltip_text = "Which army this commander leads"
	pick.item_selected.connect(func(i: int) -> void:
		var aid: int = pick.get_item_id(i)
		if aid < 0:
			Game.unassign_commander(c.id)
		else:
			Game.assign_commander(c.id, aid)
		_sig = ""
		refresh())
	row.add_child(pick)
	if c.trait_pick_pending:
		var tr := HBoxContainer.new()
		tr.name = "TraitPick"
		tr.add_child(_small("New trait:"))
		for t: String in trait_choices(c):
			var b := Button.new()
			b.text = Commander.trait_name(t)
			b.icon = UiTheme.icon(t)
			b.add_theme_constant_override("icon_max_width", 24)
			UiTheme.illustrate_tooltip(b, t)
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_size_override("font_size", 12)
			b.tooltip_text = String(Commander.trait_def(t).get("short", ""))
			b.pressed.connect(func() -> void: Game.pick_commander_trait(c.id, t))
			tr.add_child(b)
		box.add_child(tr)
	return box


## Up to three traits on offer, a stable choice per commander.
static func trait_choices(c: Commander) -> Array[String]:
	var opts: Array[String] = c.trait_options()
	var out: Array[String] = []
	var i: int = c.id
	while out.size() < mini(TRAIT_CHOICES, opts.size()):
		var t: String = opts[i % opts.size()]
		if not out.has(t):
			out.append(t)
		i += 1
	return out


## A commander portrait with a readiness frame and initials for missing art.
static func badge(c: Commander) -> Control:
	var p := PanelContainer.new()
	p.name = "Badge"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.13, 0.08) if c.is_ready() else Color(0.3, 0.1, 0.1)
	sb.border_color = UiTheme.GOLD if c.is_ready() else Color(0.7, 0.3, 0.3)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_bottom_right = 12
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(36, 36)
	var picture: TextureRect = UiTheme.icon_rect("commander", 30)
	if picture.texture != null:
		p.add_child(picture)
		p.tooltip_text = c.name
		return p
	picture.free()
	var l := Label.new()
	l.text = c.initials()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", UiTheme.GOLD)
	p.add_child(l)
	return p


func _small(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 12)
	return l


func _on_hire() -> void:
	Game.hire_commander(Game.player_town_id())
	refresh()

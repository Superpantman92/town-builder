class_name EdictsPanel
extends ScreenPanel
## Issue #209: the Edicts & Mood panel. Lists your edicts (proclaim / revoke
## with cost, cooldown and the reason a button is disabled), the mood of each
## of your towns with its top 3 reasons, and every lord's Just <-> Tyrant
## reputation. Opened from the Crowns strip ("Edicts") or
## `get_tree().call_group("edicts_panel", "open_panel")`.

var _body: VBoxContainer
var _refresh_left: float = 0.0


func _init() -> void:
	super("Edicts & Mood", Vector2(760, 540))
	name = "EdictsPanel"
	add_to_group("edicts_panel")
	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.add_theme_constant_override("separation", 6)
	content.add_child(_body)
	hide()


func _ready() -> void:
	super()
	Game.town_life_changed.connect(_on_changed)


func _exit_tree() -> void:
	if Game.town_life_changed.is_connected(_on_changed):
		Game.town_life_changed.disconnect(_on_changed)


func _on_changed() -> void:
	if visible:
		refresh()


func open_panel() -> void:
	refresh()
	if not visible:
		open()


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = 1.0
		refresh()


## "Mood 62 (steady): Well fed +6, Taxes -4, Market fare +8".
static func mood_line(town_id: String) -> String:
	var tm: TownMood = Game.town_life
	var state: String = {"content": "content", "uneasy": "uneasy", "strike": "ON STRIKE", "": "steady"}[tm.band(town_id)]
	var parts: PackedStringArray = []
	for f: Dictionary in tm.top_reasons(town_id):
		parts.append("%s %+d" % [String(f["label"]), roundi(float(f["value"]))])
	return "Mood %d (%s)%s" % [roundi(tm.mood(town_id)), state, (": " + ", ".join(parts)) if not parts.is_empty() else ""]


## "+12 Fair" style reputation text.
static func reputation_text(owner: String) -> String:
	var r: float = Game.town_life.rep(owner)
	return "%+d %s" % [roundi(r), TownMood.standing_name(r)]


static func edict_line(owner: String, edict: String) -> String:
	var d: Dictionary = TownMood.edict_def(edict)
	var cost: Dictionary = d.get("cost", {})
	var cost_text: String = ""
	if not cost.is_empty():
		var bits: PackedStringArray = []
		for r: String in cost:
			bits.append("%d %s" % [int(cost[r]), r])
		cost_text = " Cost: %s." % ", ".join(bits)
	var state: String = ""
	if Game.town_life.is_active(owner, edict):
		state = " [IN FORCE]"
	else:
		var cd: float = Game.town_life.cooldown_left(owner, edict, Game.clock)
		if cd > 0.0:
			state = " [cooldown %ds]" % ceili(cd)
	return "%s%s - %s%s" % [String(d.get("name", edict)), state, String(d.get("text", "")), cost_text]


func refresh() -> void:
	for ch: Node in _body.get_children():
		_body.remove_child(ch)
		ch.queue_free()
	var me: String = Game.PLAYER_TOWN
	_heading("Your towns")
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		if t.owner == me and not t.is_fort:
			_line(t.display_name, 15, true)
			_line(mood_line(id))
	_heading("Edicts (%d of %d in force)" % [Game.town_life.active_of(me).size(), int(TownMood.num("rules", "max_active", 3))])
	for e: String in TownMood.edict_ids():
		_line(edict_line(me, e))
		var active: bool = Game.town_life.is_active(me, e)
		_button(("Revoke " if active else "Proclaim ") + String(TownMood.edict_def(e).get("name", e)),
			Game.edict_block_reason(me, e), func() -> void: Game.toggle_edict(me, e))
	_heading("Reputation")
	for o: String in Game.lords():
		if Game.towns_held(o) > 0:
			_line("%s: %s" % [Game.owner_name(o), reputation_text(o)])
	_line("Just lords (+%d) earn a crown and happier towns; tyrants (%d) lose one, are distrusted and cannot be Chancellor." % [
		int(TownMood.num("reputation", "just_at", 40.0)), int(TownMood.num("reputation", "tyrant_at", -40.0))])


func _heading(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Heading"
	l.add_theme_font_size_override("font_size", 17)
	_body.add_child(l)


func _line(text: String, size: int = 13, bold: bool = false) -> void:
	if text == "":
		return
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	if bold:
		l.add_theme_color_override("font_color", UiTheme.GOLD)
	_body.add_child(l)


func _button(text: String, why: String, fn: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = "GoldButton"
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = why != ""
	b.tooltip_text = why
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func() -> void:
		fn.call()
		refresh())
	_body.add_child(b)

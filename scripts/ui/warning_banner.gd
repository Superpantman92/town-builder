extends PanelContainer
## Incoming-attack banner (docs/REDESIGN_ARMIES_UI.md 1.9): red toast at the
## top centre while hostile armies march on your (or an ally's) towns. Shows
## what your Watchtower intel reveals and a live ETA countdown, with three
## one-click answers that send the garrison or the nearest home army:
## [Defend Outskirts] [Defend Walls] [Meet on road] (auto-picks the best
## intercept node).

var army_id: int = -1
var _text: Label
var _buttons: Dictionary = {}
var _style: StyleBoxFlat
## Army ids the player already answered.
var answered: Dictionary = {}

const CHOICES: Array[Array] = [
	["outskirts", "Defend Outskirts", "Garrison or nearest home army deploys in the field ring and engages raiders there (no wall bonus). No looting while it lives."],
	["walls", "Defend Walls", "Garrison or nearest home army mans the walls (wall bonus). Raiders may loot the outer fields."],
	["road", "Meet on road", "Garrison or nearest home army halts on the attacker's road at the best intercept node and blocks it."],
]


func _ready() -> void:
	name = "WarningBanner"
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.6, 0.08, 0.06, 0.92)
	_style.set_corner_radius_all(10)
	_style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", _style)
	var col := VBoxContainer.new()
	add_child(col)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 15)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(560, 0)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	for c: Array in CHOICES:
		var b := Button.new()
		b.name = "Respond_%s" % c[0]
		b.text = c[1]
		b.tooltip_text = c[2]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(respond.bind(String(c[0])))
		row.add_child(b)
		_buttons[c[0]] = b
	Game.attack_warned.connect(func(_a: Army, _t: String) -> void: refresh())
	hide()


func _process(_delta: float) -> void:
	refresh()


## The warned army to show: the first unanswered one, else the soonest.
func current() -> Army:
	var list: Array[Army] = Game.warnings_for(Game.PLAYER_TOWN)
	var pick: Army = null
	for a: Army in list:
		if not answered.has(a.id):
			return a
		if pick == null or a.eta() < pick.eta():
			pick = a
	return pick


func refresh() -> void:
	var a: Army = current()
	if a == null:
		hide()
		army_id = -1
		return
	show()
	army_id = a.id
	var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 180.0)
	_style.bg_color = Color(0.45 + 0.3 * pulse, 0.06, 0.05, 0.92)
	var r: Dictionary = Game.intel_report(a.id, Game.PLAYER_TOWN)
	var t: Town = Game.site(r.get("town", ""))
	var where: String = t.display_name if t != null else "?"
	var army_name: String = a.name if a.name != "" else "army"
	var status: String = ""
	if a.engagement_id >= 0:
		status = " · IN BATTLE"
	elif a.state == Army.State.RAIDING:
		status = " · RAIDING THE OUTSKIRTS"
	_text.text = "⚔ %s's %s → %s%s\n%s" % [Game.owner_name(a.owner), army_name, where, status, Intel.describe(r, Game.owner_name(a.owner))]
	var is_answered: bool = answered.has(a.id)
	for k: String in _buttons:
		(_buttons[k] as Button).visible = not is_answered


## One click: sends the garrison or nearest home army with that order.
func respond(kind: String) -> bool:
	if army_id < 0:
		return false
	var sent: Army = Game.respond_to_warning(army_id, kind)
	if sent == null:
		Game.log_event("No army or garrison free to answer the attack")
		return false
	answered[army_id] = true
	refresh()
	return true


## "Meet on road" (kept for older callers).
func meet() -> bool:
	return respond("road")

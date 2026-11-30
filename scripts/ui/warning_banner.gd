extends PanelContainer
## Incoming-attack banner (docs/REDESIGN_ARMIES_UI.md 1.9): red toast at the
## top centre while hostile armies march on your (or an ally's) towns. Shows
## what your Watchtower intel reveals and a live ETA countdown, with three
## one-click answers that send the garrison or the nearest home army:
## [Defend Outskirts] [Defend Walls] [Meet on road] (auto-picks the best
## intercept node).

var army_id: int = -1
## Headline identifies the threatened town; _text holds intel and ETA.
var title: Label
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
	add_to_group("alert_banner")
	_style = StyleBoxFlat.new()
	_style.bg_color = UiTheme.ALERT
	_style.border_color = Color(1.0, 0.45, 0.35, 0.55)
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(6)
	_style.content_margin_left = 20
	_style.content_margin_right = 20
	_style.content_margin_top = 8
	_style.content_margin_bottom = 10
	_style.shadow_color = Color(0, 0, 0, 0.45)
	_style.shadow_size = 8
	add_theme_stylebox_override("panel", _style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	add_child(col)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	var ic := TextureRect.new()
	ic.name = "Icon"
	ic.texture = UiTheme.icon("alert")
	ic.modulate = UiTheme.GOLD
	ic.custom_minimum_size = Vector2(18, 18)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ic)
	title = Label.new()
	title.name = "Title"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color("#FFF1DC"))
	head.add_child(title)
	_text = Label.new()
	_text.name = "Detail"
	_text.add_theme_font_size_override("font_size", 14)
	_text.add_theme_color_override("font_color", Color("#FFE3D2"))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_text)
	var row := HFlowContainer.new()
	row.name = "Responses"
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", UiTheme.GAP)
	col.add_child(row)
	var btn := UiTheme.box(Color(0.1, 0.09, 0.09, 0.92), Color(1, 1, 1, 0.18), 1, 6)
	btn.content_margin_top = 6
	btn.content_margin_bottom = 6
	var btn_hover := btn.duplicate() as StyleBoxFlat
	btn_hover.border_color = UiTheme.GOLD
	for c: Array in CHOICES:
		var b := Button.new()
		b.name = "Respond_%s" % c[0]
		b.text = c[1]
		b.tooltip_text = c[2]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", btn)
		b.add_theme_stylebox_override("hover", btn_hover)
		b.add_theme_stylebox_override("pressed", btn_hover)
		b.pressed.connect(respond.bind(String(c[0])))
		row.add_child(b)
		_buttons[c[0]] = b
	Game.attack_warned.connect(func(_a: Army, _t: String) -> void: refresh())
	hide()


func responses_fit(width: float) -> void:
	_buttons["walls"].text = "Defend" if width < 370.0 else "Defend Walls"
	_buttons["road"].text = "Intercept" if width < 370.0 else "Meet on road"


func _process(_delta: float) -> void:
	refresh()


## The warned army to show: the first unanswered one, else the soonest.
func current() -> Army:
	var list: Array[Army] = Game.warnings_for(Game.PLAYER_TOWN)
	var pick: Army = null
	for a: Army in list:
		if not answered.has(a.id):
			return a
		if pick == null or Game.army_eta(a) < Game.army_eta(pick):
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
	_style.bg_color = Color(0.46 + 0.12 * pulse, 0.08, 0.06, 0.9)
	var r: Dictionary = Game.intel_report(a.id, Game.PLAYER_TOWN)
	var t: Town = Game.site(r.get("town", ""))
	var where: String = t.display_name if t != null else "?"
	var attacker: String = Game.owner_name(r["attacker"]) if r.has("attacker") else ""
	title.text = "%s attacks %s" % [attacker, where] if attacker != "" else "Attack incoming at %s" % where
	_text.text = Intel.describe(r, "", false)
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

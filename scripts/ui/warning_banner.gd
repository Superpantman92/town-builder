extends PanelContainer
## Red banner at the top of the screen while hostile armies march on your
## (or an ally's) towns. Shows the intel your Watchtower level allows, a live
## countdown, the "can no longer be recalled" marker, and the defender
## choice: Meet on road (pick share of the garrison + intercept node) or
## Hold at town (default).

var army_id: int = -1
var _text: Label
var _nodes: OptionButton
var _share: OptionButton
var _meet: Button
var _hold: Button
var _style: StyleBoxFlat
## Army ids the player already answered (hold or meet).
var answered: Dictionary = {}


func _ready() -> void:
	name = "WarningBanner"
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.6, 0.08, 0.06, 0.92)
	_style.set_corner_radius_all(6)
	_style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", _style)
	var col := VBoxContainer.new()
	add_child(col)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 15)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(560, 0)
	col.add_child(_text)
	var row := HBoxContainer.new()
	col.add_child(row)
	_share = OptionButton.new()
	for s: String in ["All units", "Half the garrison"]:
		_share.add_item(s)
	_share.tooltip_text = "How much of the garrison marches out to meet them"
	_share.focus_mode = Control.FOCUS_NONE
	row.add_child(_share)
	_nodes = OptionButton.new()
	_nodes.tooltip_text = "Road node on the attacker's path where your army waits"
	_nodes.focus_mode = Control.FOCUS_NONE
	row.add_child(_nodes)
	_meet = Button.new()
	_meet.text = "Meet on road"
	_meet.tooltip_text = "Fight on the road with no walls. Win = outskirts safe."
	_meet.focus_mode = Control.FOCUS_NONE
	_meet.pressed.connect(meet)
	row.add_child(_meet)
	_hold = Button.new()
	_hold.text = "Hold at town"
	_hold.tooltip_text = "Default: defend behind your walls (wall bonus); raiders can plunder the outer fields."
	_hold.focus_mode = Control.FOCUS_NONE
	_hold.pressed.connect(func() -> void:
		answered[army_id] = true
		refresh())
	row.add_child(_hold)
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
	var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 180.0)
	_style.bg_color = Color(0.45 + 0.3 * pulse, 0.06, 0.05, 0.92)
	var r: Dictionary = Game.intel_report(a.id, Game.PLAYER_TOWN)
	var t: Town = Game.site(r.get("town", ""))
	var where: String = t.display_name if t != null else "?"
	_text.text = "⚔ %s → %s" % [Intel.describe(r, Game.owner_name(a.owner)), where]
	var is_answered: bool = answered.has(a.id)
	var mine: bool = t != null and t.owner == Game.PLAYER_TOWN
	_meet.visible = not is_answered and mine
	_hold.visible = not is_answered
	_nodes.visible = _meet.visible
	_share.visible = _meet.visible
	if a.id != army_id:
		army_id = a.id
		_fill_nodes(a)


func _fill_nodes(a: Army) -> void:
	_nodes.clear()
	var ahead: Array[String] = a.nodes_ahead()
	ahead.reverse()
	for n: String in ahead:
		var nm: String = String(Game.roads.nodes[n].get("name", ""))
		_nodes.add_item(nm if nm != "" else "Road %s" % n.trim_prefix("wp_"))
		_nodes.set_item_metadata(_nodes.item_count - 1, n)
	_meet.disabled = ahead.is_empty()


## Sends the chosen share of the threatened town's garrison to intercept.
func meet() -> bool:
	if army_id < 0 or _nodes.item_count == 0:
		return false
	var r: Dictionary = Game.intel_report(army_id, Game.PLAYER_TOWN)
	var t: Town = Game.town(r.get("town", ""))
	if t == null:
		return false
	var share: float = 1.0 if _share.selected <= 0 else 0.5
	var picked: Dictionary = {}
	for u: String in t.units:
		var n: int = int(ceil(int(t.units[u]) * share))
		if n > 0:
			picked[u] = n
	var node: String = _nodes.get_item_metadata(maxi(_nodes.selected, 0))
	if Game.meet_on_road(army_id, node, picked) == null:
		return false
	answered[army_id] = true
	refresh()
	return true

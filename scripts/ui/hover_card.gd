class_name HoverCard
extends PanelContainer
## Issue #177: a small card next to the mouse over an enemy (or neutral) town
## or fort: name, owner, the owner's crowns, the army size the player knows
## from intel (L4 inspect garrison, plus that lord's field armies in sight)
## and the treaty status with the player. `data_for` is pure for tests.

const OFFSET := Vector2(18, 14)

var site_id: String = ""
var _title: Label
var _body: Label


func _init() -> void:
	name = "HoverCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	theme_type_variation = &"Card"
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_title = Label.new()
	_title.add_theme_font_override("font", UiTheme.font(true))
	_title.add_theme_font_size_override("font_size", 15)
	box.add_child(_title)
	_body = Label.new()
	_body.add_theme_font_size_override("font_size", 12)
	box.add_child(_body)


## Card facts for `id` as seen by `viewer`, or {} for the viewer's own sites,
## the Exchange and unknown ids.
static func data_for(id: String, viewer: String = "player") -> Dictionary:
	var t: Town = Game.site(id)
	if t == null or t.owner == viewer:
		return {}
	var owner: String = t.owner
	var d: Dictionary = {"id": id, "name": t.display_name, "owner": owner, "fort": t.is_fort,
		"owner_name": "Neutral" if owner == "neutral" else Game.owner_name(owner),
		"crowns": Game.crowns_of(owner) if Game.lords().has(owner) else -1,
		"crown_target": Crowns.target(), "garrison": -1, "field": 0, "treaty": "", "color": MapOverlay.owner_color(owner)}
	var seen: Dictionary = Game.inspect_town(id, viewer)
	if not seen.is_empty():
		d["garrison"] = Town.count_units(seen["garrison"])
	for a: Army in Game.visible_armies(viewer):
		if a.owner == owner and owner != "neutral":
			d["field"] = int(d["field"]) + a.size()
	d["treaty"] = treaty_text(viewer, owner)
	return d


## "Allied", the active treaty names, "At war", or "No treaty".
static func treaty_text(viewer: String, owner: String) -> String:
	if owner == "neutral" or owner == "bandits":
		return "Neutral" if owner == "neutral" else "Hostile"
	var parts: PackedStringArray = []
	if Game.diplomacy.allied(viewer, owner):
		parts.append("Allied")
	for tr: Dictionary in Game.treaties.between(viewer, owner):
		var n: String = Treaties.kind_name(String(tr["kind"]))
		if not parts.has(n):
			parts.append(n)
	if parts.is_empty():
		return "At war" if Game.at_war(viewer, owner) else "No treaty"
	return ", ".join(parts)


## Body lines of a card.
static func lines(d: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	if d.is_empty():
		return out
	out.append("%s%s" % [String(d["owner_name"]), " (fort)" if bool(d["fort"]) else ""])
	if int(d["crowns"]) >= 0:
		out.append("Crowns: %d of %d" % [int(d["crowns"]), int(d["crown_target"])])
	if int(d["garrison"]) >= 0:
		out.append("Garrison: %d soldiers" % int(d["garrison"]))
	else:
		out.append("Garrison: unknown (Watchtower L%d to inspect)" % int(Intel.config()["inspect_level"]))
	if int(d["field"]) > 0:
		out.append("Field armies seen: %d soldiers" % int(d["field"]))
	out.append("Treaty: " + String(d["treaty"]))
	return out


## Shows the card for `id` near `mouse`, or hides it. True when shown.
func show_for(id: String, mouse: Vector2) -> bool:
	var d: Dictionary = data_for(id) if id != "" else {}
	if d.is_empty() or SiteLabel.hidden_by_ui:
		visible = false
		site_id = ""
		return false
	site_id = id
	_show_at(String(d["name"]), "\n".join(lines(d)), d["color"], mouse)
	return true


func show_route(edge: Array, mouse: Vector2) -> void:
	if edge.is_empty() or SiteLabel.hidden_by_ui:
		visible = false
		return
	site_id = ""
	var type: String = Terrain.route_type(edge[0], edge[1], Game.roads)
	_show_at(Terrain.route_name(type), Terrain.route_details(edge[0], edge[1], Game.roads), RoadStyle.color(type), mouse)


func _show_at(title: String, body: String, color: Color, mouse: Vector2) -> void:
	_title.text = title
	_title.add_theme_color_override("font_color", color.lightened(0.25))
	_body.text = body
	visible = true
	reset_size()
	var view: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	var p: Vector2 = mouse + OFFSET
	p.x = minf(p.x, view.x - size.x - 4.0)
	p.y = minf(p.y, view.y - size.y - 4.0)
	position = p

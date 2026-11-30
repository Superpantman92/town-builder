extends Control
## Square minimap (C1, right of the command panel): roads, sites tinted by
## owner with their banner shape, army dots, battle markers and the camera
## frustum. Drawn in camera orientation (up = the camera's forward). Click
## or drag to jump the camera.
##
## Issue #150 party tracking: every army the player may see (the same fog /
## intel rules as the 3D map: Game.visible_armies) is drawn in its owner's
## colour with one marker shape per mode (raid triangle, capture diamond,
## reinforce circle, returning square), a short heading line toward its
## target and a fading trail; a red ring pulses on the player's town while a
## hostile party marches on it. Every raid / capture launch the player can see
## (its army is in sight, or it targets a site the player watches) pings the
## origin and target, shows a short notice ("Raid: Greywatch -> Your town")
## and plays Sfx.party_alert (a louder horn when the player is the target).
## Clicking a party selects it (the player's own, via `army_clicked`) or
## centres the camera on it.

const EXTENT := 172.0
## Pixel radius of a party marker and its click radius.
const PARTY_R := 4.0
const PICK_R := 9.0
## Heading line length (px), trail samples and spacing (s).
const HEADING_LEN := 14.0
const TRAIL_POINTS := 6
const TRAIL_EVERY := 0.6
## Ping ripple length (s) and notice lifetime (s), most notices shown at once.
const PING_TIME := 1.6
const NOTICE_TIME := 5.0
const MAX_NOTICES := 3

## A party marker on the minimap was clicked: the player's own army id.
signal army_clicked(army_id: int)
## Issue #170: a click on a battle X opens the live battle panel.
signal battle_clicked(engagement_id: int)
## A raid / capture launch the player can see (tests and an AlertBus hook).
signal party_alert(army_id: int, text: String, about_player: bool)

## Set by the UI: the CameraRig (focus(), ground_at(), yaw_deg).
## Issue #209: ring colour for a town's mood band.
static func mood_color(town_id: String) -> Color:
	match Game.town_life.band(town_id):
		"content":
			return Color(0.35, 0.85, 0.4)
		"uneasy":
			return Color(1.0, 0.55, 0.15)
		"strike":
			return Color(0.95, 0.2, 0.15)
	return Color(0.95, 0.85, 0.35)


## Issue #202: trade-routes overlay toggle button.
## Issue #209: minimap mood tint (shared by every minimap).
static var show_mood: bool = false
var _mood_toggle: Button
var _routes_toggle: Button
var camera_rig: Node3D
var _timer: float = 0.0
var _trail_timer: float = 0.0
## army id -> Array[Vector3] recent positions (oldest first).
var _trails: Dictionary = {}
## "id:target" launches already announced.
var _announced: Dictionary = {}
## {"pos": Vector3, "age": float, "color": Color}
var pings: Array[Dictionary] = []
## {"text": String, "age": float, "color": Color}
var notices: Array[Dictionary] = []
var _notice_label: Label
## Issue #177: the legend overlay shows while the mouse is over the minimap.
var show_legend: bool = false


func _ready() -> void:
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Minimap: click to jump the camera, click a party to select / follow it (hover for the legend)"
	mouse_entered.connect(func() -> void:
		show_legend = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		show_legend = false
		queue_redraw())
	clip_contents = true
	_notice_label = Label.new()
	_notice_label.name = "Notices"
	_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_label.add_theme_font_size_override("font_size", 11)
	_notice_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_notice_label.add_theme_constant_override("outline_size", 4)
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_label.position = Vector2(4, 2)
	add_child(_notice_label)
	Game.attack_warned.connect(_on_attack_warned)
	Game.ally_under_attack.connect(_on_ally_attacked)
	Game.army_removed.connect(_forget_army)
	Game.match_started.connect(clear_alerts)
	Settings.changed.connect(queue_redraw)
	Game.late_game_changed.connect(queue_redraw)
	_routes_toggle = Button.new()
	_routes_toggle.name = "TradeRoutesToggle"
	_routes_toggle.text = "Trade"
	_routes_toggle.toggle_mode = true
	_routes_toggle.button_pressed = CaravanLayer.show_routes
	_routes_toggle.focus_mode = Control.FOCUS_NONE
	_routes_toggle.add_theme_font_size_override("font_size", 10)
	_routes_toggle.tooltip_text = "Trade-routes overlay: show where every visible caravan is heading"
	_routes_toggle.toggled.connect(set_trade_routes)
	add_child(_routes_toggle)
	# Issue #209: mood tint toggle.
	_mood_toggle = Button.new()
	_mood_toggle.name = "MoodToggle"
	_mood_toggle.text = "Mood"
	_mood_toggle.toggle_mode = true
	_mood_toggle.button_pressed = show_mood
	_mood_toggle.focus_mode = Control.FOCUS_NONE
	_mood_toggle.add_theme_font_size_override("font_size", 10)
	_mood_toggle.tooltip_text = "Mood tint: ring each town in its mood (green content, yellow steady, orange uneasy, red on strike)"
	_mood_toggle.toggled.connect(func(on: bool) -> void:
		show_mood = on
		queue_redraw())
	add_child(_mood_toggle)
	resized.connect(func() -> void:
		_routes_toggle.position = Vector2(size.x - _routes_toggle.size.x - 3, size.y - _routes_toggle.size.y - 3)
		_mood_toggle.position = Vector2(3, size.y - _mood_toggle.size.y - 3))


## Issue #202: trade-routes overlay toggle (also drives the 3D map overlay).
func set_trade_routes(on: bool) -> void:
	CaravanLayer.show_routes = on
	if _routes_toggle != null and _routes_toggle.button_pressed != on:
		_routes_toggle.set_pressed_no_signal(on)
	queue_redraw()


## Caravan id within PICK_R of minimap point `m`, or -1.
func caravan_at(m: Vector2) -> int:
	for c: Dictionary in Game.visible_caravans(Game.PLAYER_TOWN):
		if world_to_map(Game.trade_roads.position(c)).distance_to(m) <= PICK_R:
			return int(c["id"])
	return -1


func _draw_caravans() -> void:
	for c: Dictionary in Game.visible_caravans(Game.PLAYER_TOWN):
		var col: Color = owner_color(String(c["owner"]))
		var p: Vector2 = world_to_map(Game.trade_roads.position(c))
		if CaravanLayer.show_routes:
			var path: Array = c["path"]
			var pts: PackedVector2Array = [p]
			for k: int in range(int(c["edge"]) + 1, path.size()):
				pts.append(world_to_map(Game.roads.position_of(String(path[k]))))
			if pts.size() >= 2:
				draw_polyline(pts, Color(col, 0.7), 1.5, true)
		_draw_marker(p, "cart", col, 2.4)


func _process(delta: float) -> void:
	_timer += delta
	_trail_timer += delta
	_age_alerts(delta)
	scan_launches()
	if _trail_timer >= TRAIL_EVERY:
		_trail_timer = 0.0
		_sample_trails()
	# Pings animate every frame; otherwise a 5 Hz refresh is plenty.
	if not pings.is_empty() or _timer >= 0.2:
		_timer = 0.0
		queue_redraw()


func _axes() -> Array[Vector3]:
	var yaw: float = deg_to_rad(float(camera_rig.get("yaw_deg")) if camera_rig != null else -45.0)
	return [Vector3(cos(yaw), 0, -sin(yaw)), Vector3(sin(yaw), 0, cos(yaw))]


func world_to_map(p: Vector3) -> Vector2:
	var ax: Array[Vector3] = _axes()
	var s: float = minf(size.x, size.y) / (2.0 * maxf(EXTENT, Game.map_extent() + 12.0))
	return size / 2.0 + Vector2(p.dot(ax[0]), p.dot(ax[1])) * s


func map_to_world(m: Vector2) -> Vector3:
	var ax: Array[Vector3] = _axes()
	var s: float = minf(size.x, size.y) / (2.0 * maxf(EXTENT, Game.map_extent() + 12.0))
	var v: Vector2 = (m - size / 2.0) / s
	return ax[0] * v.x + ax[1] * v.y


func _route_visible(edge: Array) -> bool:
	return Terrain.route_type(edge[0], edge[1], Game.roads) != "track" or Game.track_charted(edge[0], edge[1])


func _get_tooltip(at: Vector2) -> String:
	if Game.roads == null:
		return tooltip_text
	var cid: int = caravan_at(at)
	if cid >= 0:
		return Game.caravan_text(Game.trade_roads.caravan(cid))
	for landmark: Dictionary in Game.map_data.get("landmarks", []):
		if at.distance_to(world_to_map(MapGen.point(landmark["pos"]))) <= 4.0:
			return String(landmark["name"])
	var edge: Array = []
	var nearest: float = 5.0
	for e: Array in Game.roads.edges:
		if not _route_visible(e):
			continue
		var a: Vector2 = world_to_map(Game.roads.position_of(e[0]))
		var b: Vector2 = world_to_map(Game.roads.position_of(e[1]))
		var d: float = at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b))
		if d < nearest:
			edge = e
			nearest = d
	if edge.is_empty():
		return tooltip_text
	var type: String = Terrain.route_type(edge[0], edge[1], Game.roads)
	return "%s\n%s" % [Terrain.route_name(type), Terrain.route_details(edge[0], edge[1], Game.roads)]


func _gui_input(event: InputEvent) -> void:
	var jump: bool = false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		jump = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventMouseMotion:
		jump = ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if event is InputEventMouseButton and jump:
		var battle: int = battle_at((event as InputEventMouse).position)
		if battle >= 0:
			if camera_rig != null:
				camera_rig.call("focus", (Game.engagement(battle) as Engagement).center)
			battle_clicked.emit(battle)
			accept_event()
			return
		var hit: Army = party_at((event as InputEventMouse).position)
		if hit != null:
			click_party(hit)
			accept_event()
			return
	if jump and camera_rig != null:
		camera_rig.call("focus", map_to_world((event as InputEventMouse).position))
		queue_redraw()
		accept_event()


# --- Party tracking (issue #150) ---------------------------------------------

## Parties the player can legitimately see right now (fog / intel rules).
func tracked_armies() -> Array[Army]:
	if Game.roads == null:
		return []
	return Game.visible_armies(Game.PLAYER_TOWN)


static func army_world_pos(a: Army) -> Vector3:
	return a.world_pos if a.off_road else a.position(Game.roads)


## Marker shape for an army's mode: "triangle" raid, "diamond" capture,
## "square" returning, "circle" reinforce / intercept / idle.
static func marker_shape(a: Army) -> String:
	match a.mode:
		Army.Mode.RAID:
			return "triangle"
		Army.Mode.CAPTURE:
			return "diamond"
		Army.Mode.RETURN:
			return "square"
	return "circle"


## Road node / site the party is heading for, or "".
static func party_target(a: Army) -> String:
	if a.order_target != "" and Game.roads.nodes.has(a.order_target):
		return a.order_target
	if a.target != "" and Game.roads.nodes.has(a.target):
		return a.target
	return ""


## Topmost visible party within PICK_R of minimap point `m`, or null.
func party_at(m: Vector2) -> Army:
	var best: Army = null
	var best_d: float = PICK_R
	for a: Army in tracked_armies():
		var d: float = world_to_map(army_world_pos(a)).distance_to(m)
		if d <= best_d:
			best = a
			best_d = d
	return best


## Visible engagement whose X is within PICK_R of minimap point `m`, or -1.
func battle_at(m: Vector2) -> int:
	for e: Engagement in Game.engagements:
		if Game.engagement_visible(e, Game.PLAYER_TOWN) and world_to_map(e.center).distance_to(m) <= PICK_R:
			return e.id
	return -1


## The player's own party is selected (and the camera follows); anyone else's
## just centres the camera on it.
func click_party(a: Army) -> void:
	if camera_rig != null:
		camera_rig.call("focus", army_world_pos(a))
	if a.owner == Game.PLAYER_TOWN:
		army_clicked.emit(a.id)
	queue_redraw()


func _sample_trails() -> void:
	var seen: Dictionary = {}
	for a: Army in tracked_armies():
		seen[a.id] = true
		var trail: Array = _trails.get(a.id, [])
		var p: Vector3 = army_world_pos(a)
		if trail.is_empty() or (trail[trail.size() - 1] as Vector3).distance_to(p) > 0.5:
			trail.append(p)
			while trail.size() > TRAIL_POINTS:
				trail.pop_front()
		_trails[a.id] = trail
	for id: int in _trails.keys():
		if not seen.has(id):
			_trails.erase(id)


func _on_attack_warned(a: Army, town_id: String) -> void:
	announce_launch(a, town_id)


## Catches every raid / capture launch, including fort attacks (which raise
## no town warning), the frame the order is given.
func scan_launches() -> void:
	if Game.roads == null:
		return
	for a: Army in Game.armies:
		if a.state != Army.State.MARCHING or (a.order != Army.Order.RAID and a.order != Army.Order.ATTACK):
			continue
		announce_launch(a, a.order_target)


## True when the player may know about `a` heading for `target`: its own
## party, a party in sight, or an attack on a site the player watches.
static func launch_visible(a: Army, target: String) -> bool:
	if a.owner == Game.PLAYER_TOWN or Game.army_visible(a, Game.PLAYER_TOWN):
		return true
	return target != "" and Game.watches(Game.PLAYER_TOWN, target) and Game.intel_level(Game.PLAYER_TOWN) >= 1


static func site_label(id: String) -> String:
	var s: Town = Game.site(id)
	if s == null:
		return String(Game.roads.nodes.get(id, {}).get("name", id))
	if s.owner == Game.PLAYER_TOWN:
		return "Your town" if Game.towns.has(id) else "Your %s" % s.display_name
	return s.display_name


## Pings, notice and sound for one launch; each army / target pair once.
## Returns true when it alerted.
func announce_launch(a: Army, target: String) -> bool:
	if a == null or target == "" or (a.mode != Army.Mode.RAID and a.mode != Army.Mode.CAPTURE):
		return false
	var key: String = "%d:%s" % [a.id, target]
	if _announced.has(key):
		return false
	if not launch_visible(a, target):
		return false
	_announced[key] = true
	var dest: Town = Game.site(target)
	var about_player: bool = dest != null and dest.owner == Game.PLAYER_TOWN and a.owner != Game.PLAYER_TOWN
	var c: Color = army_color(a)
	pings.append({"pos": Game.roads.position_of(a.origin) if Game.roads.nodes.has(a.origin) else army_world_pos(a), "age": 0.0, "color": c})
	pings.append({"pos": Game.roads.position_of(target), "age": 0.0, "color": UiTheme.RED if about_player else c})
	var from: Town = Game.site(a.origin)
	var from_name: String = from.display_name if from != null else Game.owner_name(a.owner)
	if a.owner == Game.PLAYER_TOWN:
		from_name = a.name if a.name != "" else "Your army"
	var text: String = "%s: %s -> %s" % ["Raid" if a.mode == Army.Mode.RAID else "Capture", from_name, site_label(target)]
	notices.append({"text": text, "age": 0.0, "color": UiTheme.RED if about_player else Color(1, 0.92, 0.7)})
	while notices.size() > MAX_NOTICES:
		notices.pop_front()
	_refresh_notices()
	Sfx.party_alert(about_player)
	party_alert.emit(a.id, text, about_player)
	# Optional AlertBus autoload (not on main yet): forward when present.
	var bus: Node = get_node_or_null("/root/AlertBus")
	if bus != null and bus.has_method("emit_alert"):
		bus.call("emit_alert", text, about_player)
	queue_redraw()
	return true


func _forget_army(id: int) -> void:
	_trails.erase(id)
	var prefix: String = "%d:" % id
	for key: String in _announced.keys():
		if key.begins_with(prefix):
			_announced.erase(key)


func clear_alerts() -> void:
	pings.clear()
	notices.clear()
	_announced.clear()
	_trails.clear()
	_refresh_notices()


func _age_alerts(delta: float) -> void:
	for p: Dictionary in pings:
		p["age"] = float(p["age"]) + delta
	pings.assign(pings.filter(func(p: Dictionary) -> bool: return float(p["age"]) < PING_TIME))
	var before: int = notices.size()
	for n: Dictionary in notices:
		n["age"] = float(n["age"]) + delta
	notices.assign(notices.filter(func(n: Dictionary) -> bool: return float(n["age"]) < NOTICE_TIME))
	if notices.size() != before or not notices.is_empty():
		_refresh_notices()


func _refresh_notices() -> void:
	if _notice_label == null:
		return
	var lines: PackedStringArray = []
	var alpha: float = 0.0
	var colour: Color = Color(1, 0.92, 0.7)
	for n: Dictionary in notices:
		lines.append(String(n["text"]))
		colour = n["color"]
		alpha = maxf(alpha, clampf((NOTICE_TIME - float(n["age"])) / 1.0, 0.0, 1.0))
	_notice_label.text = "\n".join(lines)
	_notice_label.size = Vector2(maxf(size.x - 8.0, 10.0), 0)
	_notice_label.add_theme_color_override("font_color", colour)
	_notice_label.modulate.a = alpha


func _draw_parties() -> void:
	var pulse: float = 0.0 if Settings.reduce_motion else 0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0)
	var threatened: Dictionary = {}
	for a: Army in tracked_armies():
		var c: Color = army_color(a)
		var p: Vector2 = world_to_map(army_world_pos(a))
		var trail: Array = _trails.get(a.id, [])
		for i: int in trail.size():
			var tc: Color = c
			tc.a = 0.15 + 0.5 * float(i + 1) / float(trail.size() + 1)
			draw_circle(world_to_map(trail[i]), 1.2, tc)
		var goal: String = party_target(a)
		if goal != "" and a.state == Army.State.MARCHING:
			var to: Vector2 = world_to_map(Game.roads.position_of(goal)) - p
			if to.length() > 1.0:
				draw_line(p, p + to.normalized() * minf(HEADING_LEN, to.length()), Color(c, 0.85), 1.5)
			var dest: Town = Game.site(goal)
			if dest != null and dest.owner == Game.PLAYER_TOWN and a.owner != Game.PLAYER_TOWN \
					and (a.mode == Army.Mode.RAID or a.mode == Army.Mode.CAPTURE):
				threatened[goal] = true
		_draw_marker(p, marker_shape(a), c.lightened(0.25), PARTY_R if a.name != "" or a.owner != Game.PLAYER_TOWN else PARTY_R * 0.7)
	for id: String in threatened:
		var tp: Vector2 = world_to_map(Game.roads.position_of(id))
		draw_arc(tp, 9.0 + 4.0 * pulse, 0, TAU, 24, Color(UiTheme.RED, 0.9 - 0.5 * pulse), 2.0)
	_draw_joint_ops(pulse)


## Issue #191: both armies of the player's joint attacks (gold rings, shown
## through the fog: the plan is shared) and a gold ring on the target.
func _draw_joint_ops(pulse: float) -> void:
	for o: Dictionary in Game.player_joint_ops():
		var tp: Vector2 = world_to_map(Game.roads.position_of(String(o["target"])))
		draw_arc(tp, 8.0 + 3.0 * pulse, 0, TAU, 24, Color(UiTheme.GOLD, 0.95), 2.0)
		for k: String in o["legs"]:
			var a: Army = Game.army(int(o["legs"][k]["army"]))
			if a == null:
				continue
			var p: Vector2 = world_to_map(army_world_pos(a))
			draw_arc(p, PARTY_R + 3.0, 0, TAU, 16, Color(UiTheme.GOLD, 0.9), 1.5)
			if a.owner != Game.PLAYER_TOWN:
				_draw_marker(p, marker_shape(a), army_color(a).lightened(0.25), PARTY_R)
			draw_line(p, tp, Color(UiTheme.GOLD, 0.35), 1.0)


## Issue #191: an ally under attack pings its town.
func _on_ally_attacked(_ally: String, town_id: String, _attacker_id: int) -> void:
	if Game.roads != null and Game.roads.nodes.has(town_id):
		pings.append({"pos": Game.roads.position_of(town_id), "age": 0.0, "color": UiTheme.GOLD})
		queue_redraw()


func _draw_marker(p: Vector2, shape: String, c: Color, r: float) -> void:
	var outline := Color(0, 0, 0, 0.8)
	var pts: PackedVector2Array = []
	match shape:
		"cart":
			# Issue #202 caravan: a small wagon (body + two wheels).
			draw_rect(Rect2(p + Vector2(-r * 1.4, -r * 0.8), Vector2(r * 2.8, r * 1.4)), c)
			draw_rect(Rect2(p + Vector2(-r * 1.4, -r * 0.8), Vector2(r * 2.8, r * 1.4)), outline, false, 1.0)
			draw_circle(p + Vector2(-r * 0.8, r * 0.75), r * 0.45, outline)
			draw_circle(p + Vector2(r * 0.8, r * 0.75), r * 0.45, outline)
			return
		"triangle":
			pts = [p + Vector2(0, -r * 1.3), p + Vector2(r * 1.15, r * 0.8), p + Vector2(-r * 1.15, r * 0.8)]
		"diamond":
			pts = [p + Vector2(0, -r * 1.3), p + Vector2(r * 1.1, 0), p + Vector2(0, r * 1.3), p + Vector2(-r * 1.1, 0)]
		"square":
			pts = [p + Vector2(-r, -r), p + Vector2(r, -r), p + Vector2(r, r), p + Vector2(-r, r)]
		_:
			draw_circle(p, r, c)
			draw_arc(p, r, 0, TAU, 12, outline, 1.0)
			return
	draw_colored_polygon(pts, c)
	var loop: PackedVector2Array = pts.duplicate()
	loop.append(pts[0])
	draw_polyline(loop, outline, 1.0)


func _draw_pings() -> void:
	for ping: Dictionary in pings:
		var t: float = 0.52 if Settings.reduce_motion else float(ping["age"]) / PING_TIME
		var p: Vector2 = world_to_map(ping["pos"])
		var c: Color = ping["color"]
		for k: int in 2:
			var tk: float = clampf(t * 1.4 - 0.35 * k, 0.0, 1.0)
			if tk <= 0.0:
				continue
			draw_arc(p, 4.0 + 18.0 * tk, 0, TAU, 24, Color(c, (1.0 - tk) * 0.95), 2.0)


static func army_color(a: Army) -> Color:
	return CrisisLayer.FOREIGN_COLOR if CrisisLayer.is_foreign(a) else owner_color(a.owner)


static func owner_color(owner: String) -> Color:
	return MapOverlay.owner_color(owner)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.24, 0.16, 1.0))
	if Game.roads == null:
		return
	var river: Dictionary = Game.map_data.get("river", {})
	var points: PackedVector2Array = []
	for p: Vector3 in MapScenery.river_points(river):
		points.append(world_to_map(p))
	if points.size() >= 2:
		var width: float = world_to_map(Vector3.RIGHT * float(river["width"])).distance_to(world_to_map(Vector3.ZERO))
		draw_polyline(points, MapScenery.WATER, width, true)
	var chokepoints: Array[Dictionary] = []
	var lines: Dictionary = {}
	for e: Array in Game.roads.edges:
		if not _route_visible(e):
			continue
		var from: Vector3 = Game.roads.position_of(e[0])
		var to: Vector3 = Game.roads.position_of(e[1])
		var type: String = Terrain.route_type(e[0], e[1], Game.roads)
		RoadStyle.collect(lines, world_to_map(from), world_to_map(to), type)
		if Terrain.route_def(type).get("chokepoint", false):
			if river.has("points") and type in ["ford", "bridge"]:
				var crossing: Array[Vector3] = MapScenery.river_crossing(from, to, river)
				if not crossing.is_empty():
					from = crossing[0]
					to = crossing[1]
			chokepoints.append({"point": world_to_map(from.lerp(to, 0.5)), "type": type})
	RoadStyle.draw_collected(self, lines)
	for marker: Dictionary in chokepoints:
		_draw_marker(marker["point"], "diamond", RoadStyle.color(marker["type"]), 2.6)
	_draw_landmarks()
	for id: String in Game.roads.nodes:
		var n: Dictionary = Game.roads.nodes[id]
		if n["kind"] == "waypoint":
			continue
		var s: Town = Game.site(id)
		var c: Color = owner_color(s.owner) if s != null else Color(0.9, 0.8, 0.4)
		var p: Vector2 = world_to_map(Game.roads.position_of(id))
		var r: float = 7.0 if n["kind"] == "town" else 5.0
		draw_circle(p, r, c)
		draw_arc(p, r, 0, TAU, 16, Color(0, 0, 0, 0.6), 1.0)
		if show_mood and s != null and n["kind"] == "town" and not s.is_fort:
			draw_arc(p, r + 2.5, 0, TAU, 20, mood_color(s.id), 2.5)
		if s != null:
			if Settings.accessible_palette:
				Palette.draw_lord_cue(self, s.owner, p, r * 0.62)
			var title: String = Game.title_of(s.owner)
			if title != "":
				var at: Vector2 = (p + Vector2(r - 1.0, -r - 6.0)).clamp(Vector2.ZERO, size - Vector2(12, 12))
				_draw_crest(title, at)
	_draw_caravans()
	_draw_parties()
	for e: Engagement in Game.engagements:
		if not Game.engagement_visible(e, Game.PLAYER_TOWN):
			continue
		var p: Vector2 = world_to_map(e.center)
		draw_line(p + Vector2(-5, -5), p + Vector2(5, 5), UiTheme.RED, 2.0)
		draw_line(p + Vector2(-5, 5), p + Vector2(5, -5), UiTheme.RED, 2.0)
	_draw_pings()
	_draw_frustum()
	if show_legend:
		_draw_legend()
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.BORDER, false, 1.0)


func _draw_landmarks() -> void:
	var landmarks: Array = Game.map_data.get("landmarks", [])
	if landmarks.is_empty():
		return
	var font: Font = UiTheme.font(false)
	var font_size: int = UiTheme.text_size(10)
	var color := Color("#f1dfb5")
	var occupied: Array[Rect2] = []
	for id: String in Game.roads.nodes:
		if Game.roads.nodes[id]["kind"] != "waypoint":
			var site: Vector2 = world_to_map(Game.roads.position_of(id))
			occupied.append(Rect2(site - Vector2(9.0, 9.0), Vector2(18.0, 18.0)))
	for marker: Dictionary in landmarks:
		var p: Vector2 = world_to_map(MapGen.point(marker["pos"]))
		var label: String = marker["name"]
		var width: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var label_x: float = clampf(p.x - width * 0.5, 2.0, maxf(2.0, size.x - width - 2.0))
		var label_pos: Vector2 = Vector2.INF
		for offset: float in [-6.0, 13.0, -17.0, 24.0, -28.0, 35.0]:
			var y: float = clampf(p.y + offset, 11.0, size.y - 3.0)
			var box := Rect2(label_x, y - 9.0, width, 12.0)
			if occupied.any(func(other: Rect2) -> bool: return box.intersects(other)):
				continue
			label_pos = Vector2(label_x, y)
			occupied.append(box)
			break
		_draw_marker(p, "diamond", color, 3.0)
		if label_pos == Vector2.INF:
			continue
		draw_string_outline(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color("#16201a"))
		draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## Issue #177: legend rows: every lord's colour, then the party marker
## shapes, the battle X and the camera frame. [{"label", "color", "shape"}]
static func legend_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o: String in Game.lords():
		if Game._first_town_of(o) == null and o != Game.PLAYER_TOWN:
			continue
		out.append({"label": "You" if o == Game.PLAYER_TOWN else Game.owner_name(o), "color": owner_color(o), "shape": "owner", "owner": o})
	out.append({"label": "Neutral fort", "color": owner_color("neutral"), "shape": "owner", "owner": "neutral"})
	out.append({"label": "Raid", "color": Color.WHITE, "shape": "triangle"})
	out.append({"label": "Capture", "color": Color.WHITE, "shape": "diamond"})
	out.append({"label": "Reinforce", "color": Color.WHITE, "shape": "circle"})
	out.append({"label": "Returning", "color": Color.WHITE, "shape": "square"})
	out.append({"label": "Battle", "color": UiTheme.RED, "shape": "battle"})
	out.append({"label": "Caravan", "color": Color.WHITE, "shape": "cart"})
	for type: String in RoadStyle.TYPES:
		out.append({"label": Terrain.route_name(type), "color": RoadStyle.color(type), "shape": "route", "type": type})
	return out


func _draw_legend() -> void:
	var rows: Array[Dictionary] = legend_entries()
	var font: Font = UiTheme.font(false)
	var fs: int = UiTheme.text_size(10)
	var row_h: float = fs + 2.0
	var cols: int = 2
	var per_col: int = ceili(rows.size() / float(cols))
	var col_w: float = size.x / cols
	var box := Rect2(Vector2(0, size.y - per_col * row_h - 6.0), Vector2(size.x, per_col * row_h + 6.0))
	draw_rect(box, Color(0.05, 0.06, 0.08, 0.82))
	for i: int in rows.size():
		var r: Dictionary = rows[i]
		var p := Vector2(box.position.x + 4.0 + col_w * (i / per_col), box.position.y + 3.0 + row_h * (i % per_col))
		var c: Vector2 = p + Vector2(5, row_h * 0.5)
		var inset: float = 13.0
		match String(r["shape"]):
			"owner":
				draw_circle(c, 4.5, r["color"])
				if Settings.accessible_palette:
					Palette.draw_lord_cue(self, r["owner"], c, 2.8)
				var title: String = Game.title_of(r["owner"])
				if title != "":
					_draw_crest(title, p + Vector2(12.0, 0.0))
					inset += 13.0
			"battle":
				draw_line(c + Vector2(-4, -4), c + Vector2(4, 4), r["color"], 2.0)
				draw_line(c + Vector2(-4, 4), c + Vector2(4, -4), r["color"], 2.0)
			"route":
				RoadStyle.draw_segment(self, c - Vector2(4, 0), c + Vector2(4, 0), r["type"])
			_:
				_draw_marker(c, String(r["shape"]), r["color"], 3.5)
		draw_string(font, p + Vector2(inset, row_h - 2.0), String(r["label"]), HORIZONTAL_ALIGNMENT_LEFT, col_w - inset - 3.0, fs, Color(0.92, 0.9, 0.84))


func _draw_crest(title: String, at: Vector2) -> void:
	var icon: Texture2D = UiTheme.icon(TitleCeremony.icon_id(title))
	if icon != null:
		draw_texture_rect(icon, Rect2(at, Vector2(12.0, 12.0)), false)


func _draw_frustum() -> void:
	if camera_rig == null or not camera_rig.is_inside_tree():
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var corners: Array[Vector2] = [Vector2(0, UiTheme.TOP_BAR_H), Vector2(vp.x, UiTheme.TOP_BAR_H),
		Vector2(vp.x, vp.y - UiTheme.PANEL_H), Vector2(0, vp.y - UiTheme.PANEL_H)]
	var pts: PackedVector2Array = []
	for c: Vector2 in corners:
		pts.append(world_to_map(camera_rig.call("ground_at", c)))
	pts.append(pts[0])
	draw_polyline(pts, Color(1, 1, 1, 0.85), 1.0)

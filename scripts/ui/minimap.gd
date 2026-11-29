extends Control
## Square minimap (C1, right of the command panel): roads, sites tinted by
## owner with their banner shape, army dots, battle markers and the camera
## frustum. Drawn in camera orientation (up = the camera's forward). Click
## or drag to jump the camera.

const EXTENT := 172.0

## Set by the UI: the CameraRig (focus(), ground_at(), yaw_deg).
var camera_rig: Node3D
var _timer: float = 0.0


func _ready() -> void:
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Minimap: click to jump the camera"
	clip_contents = true


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= 0.2:
		_timer = 0.0
		queue_redraw()


func _axes() -> Array[Vector3]:
	var yaw: float = deg_to_rad(float(camera_rig.get("yaw_deg")) if camera_rig != null else -45.0)
	return [Vector3(cos(yaw), 0, -sin(yaw)), Vector3(sin(yaw), 0, cos(yaw))]


func world_to_map(p: Vector3) -> Vector2:
	var ax: Array[Vector3] = _axes()
	var s: float = minf(size.x, size.y) / (2.0 * EXTENT)
	return size / 2.0 + Vector2(p.dot(ax[0]), p.dot(ax[1])) * s


func map_to_world(m: Vector2) -> Vector3:
	var ax: Array[Vector3] = _axes()
	var s: float = minf(size.x, size.y) / (2.0 * EXTENT)
	var v: Vector2 = (m - size / 2.0) / s
	return ax[0] * v.x + ax[1] * v.y


func _gui_input(event: InputEvent) -> void:
	var jump: bool = false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		jump = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventMouseMotion:
		jump = ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if jump and camera_rig != null:
		camera_rig.call("focus", map_to_world((event as InputEventMouse).position))
		queue_redraw()
		accept_event()


static func owner_color(owner: String) -> Color:
	if owner == Game.PLAYER_TOWN:
		return Color(0.25, 0.5, 1.0)
	var t: Town = Game._first_town_of(owner)
	if t != null:
		return t.color
	return Palette.NEUTRAL


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.24, 0.16, 1.0))
	if Game.roads == null:
		return
	for e: Array in Game.roads.edges:
		draw_line(world_to_map(Game.roads.position_of(e[0])), world_to_map(Game.roads.position_of(e[1])), Palette.ROAD, 2.0)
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
	for a: Army in Game.visible_armies(Game.PLAYER_TOWN):
		var c: Color = owner_color(a.owner)
		draw_circle(world_to_map(a.position(Game.roads)), 2.5, c.lightened(0.3))
	for e: Engagement in Game.engagements:
		if not Game.engagement_visible(e, Game.PLAYER_TOWN):
			continue
		var p: Vector2 = world_to_map(e.center)
		draw_line(p + Vector2(-5, -5), p + Vector2(5, 5), UiTheme.RED, 2.0)
		draw_line(p + Vector2(-5, 5), p + Vector2(5, -5), UiTheme.RED, 2.0)
	_draw_frustum()
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.BORDER, false, 1.0)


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

class_name MapOverlay
extends Node3D
## Issue #177 map readability: an owner-coloured territory tint under every
## town and fort (recoloured on capture), terrain icons (hill / forest / ford
## / bridge) on road nodes and road midpoints, and road-node name labels.
## Icons and road-node names show only at strategic zoom; town and fort names
## are SiteLabels (scaled with zoom). Tuning: data/atmosphere.json "map".

const ICON_TYPES: Array[String] = ["hill", "forest", "ford", "bridge"]

var camera_rig: Node3D
## site id -> MeshInstance3D territory disc.
var territories: Dictionary = {}
var territory_cues: Dictionary[String, MeshInstance3D] = {}
var _route_marks: MeshInstance3D
var _track_marks: Dictionary[String, MeshInstance3D] = {}
## Terrain icon sprites and road-node labels (shown at strategic zoom).
var icons: Array[Sprite3D] = []
var node_labels: Array[Label3D] = []
var strategic: bool = false
var _show_icons: bool = false
var _labels: Array[SiteLabel] = []
var _labels_dirty: bool = true


static func cfg() -> Dictionary:
	return DayNight.section("map")


## Owner colour for map tints (the player's blue, a lord's town colour, neutral).
static func owner_color(owner: String) -> Color:
	if owner == Game.PLAYER_TOWN:
		return Palette.lord(owner, Color(0.25, 0.5, 1.0))
	var t: Town = Game._first_town_of(owner)
	return Palette.lord(owner, t.color if t != null else Palette.NEUTRAL)


## True when the camera is far enough out for terrain icons.
static func icons_visible(distance: float) -> bool:
	return distance >= float(cfg().get("icons_from_distance", 150.0))


## Every terrain marker on the road map: [{"type", "pos", "where"}], one per
## typed node and one at the midpoint of each typed edge ("open" skipped).
static func terrain_markers(roads: RoadGraph) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if roads == null:
		return out
	for id: String in roads.nodes:
		var t: String = Terrain.of_node(id, roads)
		if ICON_TYPES.has(t) or t == "pass":
			out.append({"type": t, "pos": roads.position_of(id) + Vector3(0, 0, 4.5), "where": id})
	for e: Array in roads.edges:
		var t: String = Terrain.of_edge(e[0], e[1], roads)
		# An edge inheriting from a typed node doesn't need a second icon.
		if (not ICON_TYPES.has(t) and t != "pass") or t == Terrain.of_node(e[0], roads) or t == Terrain.of_node(e[1], roads):
			continue
		out.append({"type": t, "pos": (roads.position_of(e[0]) + roads.position_of(e[1])) / 2.0,
			"where": "%s|%s" % [e[0], e[1]]})
	return out


## Names for road nodes that have one (waypoints), from the atmosphere data.
static func node_name(id: String) -> String:
	return String((cfg().get("node_names", {}) as Dictionary).get(id, ""))


func _ready() -> void:
	name = "MapOverlay"
	build()
	Game.site_captured.connect(_on_captured)
	Game.match_started.connect(build)
	Settings.changed.connect(_recolor)
	get_tree().node_added.connect(_notice_label)
	get_tree().node_removed.connect(_notice_label)


func _exit_tree() -> void:
	if Game.site_captured.is_connected(_on_captured):
		Game.site_captured.disconnect(_on_captured)
	if Game.match_started.is_connected(build):
		Game.match_started.disconnect(build)
	if Settings.changed.is_connected(_recolor):
		Settings.changed.disconnect(_recolor)


func _notice_label(node: Node) -> void:
	if node is SiteLabel:
		_labels_dirty = true


func build() -> void:
	for c: Node in get_children():
		c.free()
	territories.clear()
	territory_cues.clear()
	_route_marks = null
	_track_marks.clear()
	icons.clear()
	_show_icons = false
	node_labels.clear()
	if Game.roads == null:
		return
	var q: int = Settings.graphics_quality
	var segs: int = int((cfg().get("territory_segments", [16, 32, 48]) as Array)[q])
	for id: String in Game.roads.nodes:
		var kind: String = String(Game.roads.nodes[id]["kind"])
		if kind != "town" and kind != "fort":
			continue
		var r: float = float(cfg().get("territory_radius_town" if kind == "town" else "territory_radius_fort", 40.0))
		var disc := MeshInstance3D.new()
		disc.layers = WorldDetail.HUD_LAYER
		disc.name = "Territory_" + id
		var m := CylinderMesh.new()
		m.top_radius = r
		m.bottom_radius = r
		m.height = 0.02
		m.radial_segments = segs
		m.rings = 1
		disc.mesh = m
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.render_priority = -1
		disc.material_override = mat
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position = Game.roads.position_of(id) + Vector3(0, 0.02, 0)
		add_child(disc)
		territories[id] = disc
	_recolor()
	var px: float = float(cfg().get("icon_size", 0.0006))
	for mk: Dictionary in terrain_markers(Game.roads):
		var s := Sprite3D.new()
		s.layers = WorldDetail.HUD_LAYER
		s.name = "Terrain_" + String(mk["where"]).replace("|", "_")
		var terrain_type: String = mk["type"]
		s.texture = UiTheme.icon("terrain_" + ("hill" if terrain_type == "pass" else terrain_type))
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.fixed_size = true
		s.pixel_size = px
		s.no_depth_test = true
		s.render_priority = 9
		s.position = (mk["pos"] as Vector3) + Vector3(0, 2.0, 0)
		s.set_meta("terrain", mk["type"])
		s.visible = false
		add_child(s)
		icons.append(s)
	if bool(cfg().get("node_labels", true)):
		for id: String in Game.roads.nodes:
			var entry: Dictionary = Game.roads.nodes[id]
			if entry["kind"] != "waypoint":
				continue
			var n: String = String(entry["name"])
			if n.is_empty():
				n = node_name(id)
			if n == "":
				continue
			var l := SiteLabel.new(n, 22, Color(0.95, 0.92, 0.82, 0.9), SiteLabel.Priority.ROAD)
			l.name = "NodeLabel_" + id
			l.position = Game.roads.position_of(id) + Vector3(0, 1.5, -3.5)
			add_child(l)
			node_labels.append(l)


## Territory alpha for the current preset.
static func territory_alpha() -> float:
	var a: Array = cfg().get("territory_alpha", [0.12, 0.13, 0.14])
	return float(a[clampi(Settings.graphics_quality, 0, a.size() - 1)])


func _recolor() -> void:
	for id: String in territories:
		var site: Town = Game.site(id)
		var owner: String = site.owner if site != null else "neutral"
		var disc: MeshInstance3D = territories[id]
		var tint: Color = owner_color(owner)
		(disc.material_override as StandardMaterial3D).albedo_color = Color(tint, territory_alpha())
		var cue: MeshInstance3D = territory_cues.get(id)
		if not Settings.accessible_palette:
			if cue != null:
				cue.hide()
			continue
		if cue == null:
			cue = MeshInstance3D.new()
			cue.layers = WorldDetail.HUD_LAYER
			cue.name = "TerritoryCue_" + id
			cue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cue.position = disc.position + Vector3.UP * 0.08
			add_child(cue)
			territory_cues[id] = cue
		if cue.get_meta("owner", "") != owner:
			cue.mesh = _territory_symbols(Palette.lord_shape(owner), (disc.mesh as CylinderMesh).top_radius)
			cue.set_meta("owner", owner)
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			material.albedo_color = tint
			cue.material_override = material
		cue.show()
	_update_route_marks()


static func _territory_symbols(shape: String, radius: float) -> ArrayMesh:
	var polygon: PackedVector2Array = Palette.marker_points(shape)
	var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 4:
		var offset: Vector2 = Vector2.from_angle((i + 0.5) * PI * 0.5) * (radius - 3.0)
		for index: int in triangles:
			var point: Vector2 = offset + polygon[index] * 2.2
			surface.add_vertex(Vector3(point.x, 0.0, point.y))
	return surface.commit()


func _update_route_marks() -> void:
	if Game.roads == null:
		return
	if Settings.accessible_palette and _route_marks == null:
		var pieces := Node3D.new()
		for edge: Array in Game.roads.edges:
			var from: String = edge[0]
			var to: String = edge[1]
			var type: String = Terrain.route_type(from, to, Game.roads)
			var a: Vector3 = Game.roads.position_of(from)
			var b: Vector3 = Game.roads.position_of(to)
			if type == "track":
				var track := Node3D.new()
				_add_route_marks(track, a, b, type)
				var mark := MeshInstance3D.new()
				mark.layers = WorldDetail.HUD_LAYER
				mark.mesh = MeshKit.primitive_mesh(track)
				track.free()
				mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mark.set_meta("ends", edge)
				add_child(mark)
				_track_marks[RoadGraph.edge_key(from, to)] = mark
			else:
				_add_route_marks(pieces, a, b, type)
		MeshKit.bake_primitives(self, pieces, "AccessibleRoadMarks")
		_route_marks = get_node_or_null("AccessibleRoadMarks")
		_route_marks.layers = WorldDetail.HUD_LAYER
	if _route_marks != null:
		_route_marks.visible = Settings.accessible_palette
	_update_track_marks()


static func _add_route_marks(parent: Node3D, a: Vector3, b: Vector3, type: String) -> void:
	var points: PackedVector2Array = RoadStyle.markings(MapScenery.flat(a), MapScenery.flat(b), type, true)
	for i: int in range(0, points.size(), 2):
		var f: Vector2 = points[i]
		var t: Vector2 = points[i + 1]
		var center: Vector2 = f.lerp(t, 0.5)
		var d: Vector2 = t - f
		MeshKit.box(parent, Vector3(0.42, 0.025, d.length()), Vector3(center.x, 0.16, center.y),
			RoadStyle.color(type), atan2(d.x, d.y))


func _update_track_marks() -> void:
	for mark: MeshInstance3D in _track_marks.values():
		var edge: Array = mark.get_meta("ends")
		mark.visible = Settings.accessible_palette and Game.track_charted(edge[0], edge[1])


func _on_captured(_site_id: String, _owner: String) -> void:
	_recolor()


func _process(_delta: float) -> void:
	if Settings.accessible_palette:
		_update_track_marks()
	var d: float = float(camera_rig.get("distance")) if camera_rig != null else 110.0
	set_strategic(icons_visible(d))
	_layout_labels(d)


func set_strategic(on: bool) -> void:
	strategic = on
	var show_icons: bool = on and not SiteLabel.hidden_by_ui
	if _show_icons != show_icons:
		_show_icons = show_icons
		for icon: Sprite3D in icons:
			icon.visible = _show_icons


func _layout_labels(zoom: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	if _labels_dirty:
		_labels.clear()
		for label: SiteLabel in get_tree().get_nodes_in_group(SiteLabel.GROUP):
			if label.get_viewport() == get_viewport():
				_labels.append(label)
		_labels.sort_custom(func(a: SiteLabel, b: SiteLabel) -> bool:
			return a.priority < b.priority if a.priority != b.priority else a.text.naturalnocasecmp_to(b.text) < 0)
		_labels_dirty = false
	var view: Rect2 = get_viewport().get_visible_rect()
	var screen_scale: float = SiteLabel.projection_scale(camera)
	var occupied: Array[Rect2] = []
	for label: SiteLabel in _labels:
		var rect: Rect2 = label.layout(camera, zoom, screen_scale)
		label.visible = rect.has_area() and view.encloses(rect) and not collides(rect, occupied)
		if label.visible:
			occupied.append(rect)
	if _show_icons:
		for icon: Sprite3D in icons:
			var position_3d: Vector3 = icon.global_position
			if camera.is_position_behind(position_3d):
				icon.hide()
				continue
			var footprint: Vector2 = icon.texture.get_size() * icon.pixel_size * screen_scale
			var rect := Rect2(camera.unproject_position(position_3d) - footprint * 0.5, footprint)
			icon.visible = view.encloses(rect) and not collides(rect, occupied)
			if icon.visible:
				occupied.append(rect)


static func collides(rect: Rect2, occupied: Array[Rect2]) -> bool:
	for used: Rect2 in occupied:
		if rect.intersects(used):
			return true
	return false

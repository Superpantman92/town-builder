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
## Terrain icon sprites and road-node labels (shown at strategic zoom).
var icons: Array[Sprite3D] = []
var node_labels: Array[Label3D] = []
var strategic: bool = false


static func cfg() -> Dictionary:
	return DayNight.section("map")


## Owner colour for map tints (the player's blue, a lord's town colour, neutral).
static func owner_color(owner: String) -> Color:
	if owner == Game.PLAYER_TOWN:
		return Color(0.25, 0.5, 1.0)
	var t: Town = Game._first_town_of(owner)
	return t.color if t != null else Palette.NEUTRAL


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


func _exit_tree() -> void:
	if Game.site_captured.is_connected(_on_captured):
		Game.site_captured.disconnect(_on_captured)
	if Game.match_started.is_connected(build):
		Game.match_started.disconnect(build)
	if Settings.changed.is_connected(_recolor):
		Settings.changed.disconnect(_recolor)


func build() -> void:
	for c: Node in get_children():
		c.free()
	territories.clear()
	icons.clear()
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
			var l := SiteLabel.new(n, 22, Color(0.95, 0.92, 0.82, 0.9))
			l.name = "NodeLabel_" + id
			l.position = Game.roads.position_of(id) + Vector3(0, 1.5, -3.5)
			l.visible = false
			l.set_meta("strategic_only", true)
			add_child(l)
			node_labels.append(l)


## Territory alpha for the current preset.
static func territory_alpha() -> float:
	var a: Array = cfg().get("territory_alpha", [0.12, 0.13, 0.14])
	return float(a[clampi(Settings.graphics_quality, 0, a.size() - 1)])


func _recolor() -> void:
	for id: String in territories:
		var s: Town = Game.site(id)
		var c: Color = owner_color(s.owner) if s != null else Palette.NEUTRAL
		c.a = territory_alpha()
		((territories[id] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = c


func _on_captured(_site_id: String, _owner: String) -> void:
	_recolor()


func _process(_delta: float) -> void:
	var d: float = float(camera_rig.get("distance")) if camera_rig != null else 110.0
	set_strategic(icons_visible(d))


func set_strategic(on: bool) -> void:
	if on == strategic and not icons.is_empty() and icons[0].visible == on:
		return
	strategic = on
	for s: Sprite3D in icons:
		s.visible = on and not SiteLabel.hidden_by_ui
	for l: Label3D in node_labels:
		l.set_meta("allowed", on)

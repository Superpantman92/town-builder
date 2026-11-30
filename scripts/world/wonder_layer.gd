class_name WonderLayer
extends Node3D
## Reuses each town's display for all stages, captures and abandoned projects.

signal completed(at: Vector3, owner: String)

const SITE := preload("res://scenes/art/wonder_site.tscn")
const SHAFT := preload("res://scripts/world/wonder_shaft.gdshader")
const OFFSET := 46.0
const CEREMONY_SECONDS := 3.2
const BANNER_ANCHORS := {"cathedral": Vector3(-1.85, 5.8, 5.89),
	"market_hall": Vector3(0.0, 6.45, 4.01), "citadel": Vector3(0.0, 7.4, 4.49)}

class Site:
	var root: Node3D
	var detail: MeshInstance3D
	var distant: MeshInstance3D
	var banner: MeshInstance3D
	var cloth: MeshInstance3D
	var type: String
	var stage: int = -1
	var owner: String
	var last_size: float = -1.0

var _sites: Dictionary[String, Site] = {}
var _seen_built: Dictionary = {}
var _ceremonies: Array[Dictionary] = []
var _refresh_left: float = 0.0
var _beam: MeshInstance3D
var _beam_material: ShaderMaterial
var _ceremony: Site
var _remaining: float = 0.0


func _ready() -> void:
	name = "WonderLayer"
	_seen_built = Game.late_game.built.duplicate()
	Game.late_game_event.connect(_on_event)
	Game.late_game_changed.connect(refresh)
	Game.site_captured.connect(func(_site: String, _owner: String) -> void: refresh())
	Game.match_started.connect(_on_match_started)
	Settings.changed.connect(_refresh_banners)
	refresh()


func _on_match_started() -> void:
	_seen_built.clear()
	_ceremonies.clear()
	_end_ceremony()
	for site: Site in _sites.values():
		site.root.queue_free()
	_sites.clear()
	refresh()


func _process(delta: float) -> void:
	if not Game.late_game.projects.is_empty():
		_refresh_left -= delta
		if _refresh_left <= 0.0:
			_refresh_left = 0.5
			refresh()
	if _ceremony == null and not _ceremonies.is_empty():
		_begin_ceremony(_ceremonies.pop_front())
	if _ceremony == null:
		return
	_remaining -= delta
	if _remaining <= 0.0:
		_end_ceremony()
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	_beam.visible = _ceremony.root.visible and WorldDetail.near_camera(camera, _ceremony.root.global_position, 210.0, 24.0)
	var elapsed: float = CEREMONY_SECONDS - _remaining
	if _beam.visible:
		var strength: float = 0.48 * smoothstep(0.0, 0.4, elapsed) * smoothstep(0.0, 1.45, _remaining)
		_beam_material.set_shader_parameter("strength", strength)
	if not Settings.reduce_motion:
		_set_cloth_length(_ceremony, lerpf(0.04, 1.0, smoothstep(0.18, 1.28, elapsed)))


func refresh() -> void:
	var active: Dictionary = {}
	for wonder: String in Game.late_game.built:
		var id: String = Game.late_game.built[wonder]
		var town: Town = Game.town(id)
		if town != null:
			_show_site(id, wonder, town.owner, WonderModels.Stage.COMPLETE, 1.0)
			active[id] = true
	for project: Dictionary in Game.late_game.projects:
		var id: String = project["town"]
		if active.has(id):
			continue
		var progress: float = LateGame.progress(project, Game.clock)
		_show_site(id, project["wonder"], project["owner"], WonderModels.stage_at(progress, false), progress)
		active[id] = true
	for id: String in _sites:
		_sites[id].root.visible = active.has(id)
	_update_processing()


func _show_site(id: String, wonder: String, owner: String, stage: WonderModels.Stage, progress: float) -> void:
	var site: Site = _sites.get(id)
	if site == null:
		site = _make_site(id)
		_sites[id] = site
	site.root.show()
	var new_model: bool = site.type != wonder or site.stage != stage
	if new_model:
		site.type = wonder
		site.stage = stage
		site.detail.mesh = WonderModels.mesh_for(wonder, stage, false)
		site.distant.mesh = WonderModels.mesh_for(wonder, stage, true)
		site.cloth.visible = stage == WonderModels.Stage.COMPLETE
		_set_cloth_length(site, 1.0)
	if site.owner != owner or new_model:
		site.owner = owner
		_tint_banner(site)
	var stage_progress: float = clampf(progress / WonderModels.SCAFFOLD_AT - float(stage), 0.0, 1.0)
	var growth: float = 1.0 if stage == WonderModels.Stage.COMPLETE else lerpf(0.86, 1.0, stage_progress)
	if not is_equal_approx(site.last_size, growth):
		site.detail.scale.y = growth
		site.distant.scale.y = growth
		site.last_size = growth


func _make_site(id: String) -> Site:
	var site := Site.new()
	site.root = SITE.instantiate()
	site.root.name = "Wonder_" + id
	var at: Vector3 = Game.roads.position_of(id)
	var outward: Vector3 = Vector3(at.x, 0, at.z).normalized() if at.length_squared() > 1.0 else Vector3.BACK
	# Put the footprint beside the fields, away from the town's incoming roads.
	var best_clearance: float = -INF
	var best: Vector3 = at + outward * OFFSET
	var river: Dictionary = Game.map_data.get("river", {})
	var banks: Array[Vector3] = MapScenery.river_points(river)
	for offset: float in [0.78, -0.78, 1.55, -1.55, 0.0, 2.33, -2.33, PI]:
		var candidate: Vector3 = at + outward.rotated(Vector3.UP, offset) * OFFSET
		var clearance: float = MapScenery.river_distance(banks, candidate) - float(river.get("width", 0.0)) * 0.5
		for edge: Array in Game.roads.edges:
			clearance = minf(clearance, MapScenery.segment_distance(candidate,
				Game.roads.position_of(edge[0]), Game.roads.position_of(edge[1])))
		for other: String in Game.town_order:
			if other != id:
				clearance = minf(clearance, candidate.distance_to(Game.roads.position_of(other)) - 30.0)
		for tile: Dictionary in Game.map_data.get("terrain_tiles", []):
			if tile.get("type") == "hill":
				var distance: float = candidate.distance_to(MapGen.point(tile["pos"]))
				clearance = minf(clearance, distance - float(tile.get("radius", 8.0)))
		if clearance > best_clearance:
			best_clearance = clearance
			best = candidate
		if clearance >= 13.0:
			break
	site.root.position = best
	var facing: Vector3 = (at - best).normalized()
	site.root.rotation.y = atan2(facing.x, facing.z)
	site.detail = site.root.get_node("Architecture")
	site.distant = site.root.get_node("Silhouette")
	site.banner = MeshKit.banner(site.root, Vector3(7.2, 0.3, 5.6), Color.WHITE, 5.8)
	site.banner.scale.x = 1.8
	site.cloth = MeshKit.box(site.root, Vector3(2.2, 3.1, 0.09), Vector3.ZERO, Color.WHITE)
	add_child(site.root)
	return site


func _refresh_banners() -> void:
	for site: Site in _sites.values():
		_tint_banner(site)


func _tint_banner(site: Site) -> void:
	var color: Color = MapOverlay.owner_color(site.owner)
	site.banner.material_override = MeshKit.material(color.lightened(0.12))
	site.cloth.material_override = MeshKit.material(color)


static func _set_cloth_length(site: Site, amount: float) -> void:
	site.cloth.scale.y = amount
	var anchor: Vector3 = BANNER_ANCHORS.get(site.type, Vector3(0, 5, 5))
	site.cloth.position = anchor - Vector3.UP * 1.55 * amount


func _on_event(event: Dictionary) -> void:
	if event.get("kind") != "wonder_built":
		return
	refresh()
	for wonder: String in Game.late_game.built:
		if _seen_built.has(wonder):
			continue
		var town: String = Game.late_game.built[wonder]
		_seen_built[wonder] = town
		var built_by: Dictionary = Game.late_game.built_by.get(wonder, {})
		_ceremonies.append({"town": town, "owner": built_by.get("owner", event.get("owner", ""))})
	_update_processing()


func _update_processing() -> void:
	set_process(_ceremony != null or not _ceremonies.is_empty() or not Game.late_game.projects.is_empty())


func _begin_ceremony(entry: Dictionary) -> void:
	_ceremony = _sites.get(String(entry["town"]))
	if _ceremony == null:
		_update_processing()
		return
	if _beam == null:
		_beam = MeshKit.cylinder(self, 3.7, 31.0, Vector3.ZERO, Color.WHITE, 9, 2.4)
		_beam.name = "CompletionLight"
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam_material = ShaderMaterial.new()
		_beam_material.shader = SHAFT
		_beam.material_override = _beam_material
	_beam.position = _ceremony.root.position + Vector3.UP * 15.5
	_beam.hide()
	_remaining = CEREMONY_SECONDS
	if not Settings.reduce_motion:
		_set_cloth_length(_ceremony, 0.04)
	var owner: String = entry["owner"]
	var at: Vector3 = _ceremony.root.global_position
	if owner == Game.PLAYER_TOWN or WorldDetail.near_camera(get_viewport().get_camera_3d(), at, 145.0, 18.0):
		Sfx.crowd(true)
	completed.emit(at, owner)


func _end_ceremony() -> void:
	if _ceremony != null:
		_set_cloth_length(_ceremony, 1.0)
	_ceremony = null
	if _beam != null:
		_beam.hide()
	_update_processing()


static func build_model(wonder: String, progress: float, done: bool, banner: Color) -> Node3D:
	var root := Node3D.new()
	WonderModels.populate(root, wonder, WonderModels.stage_at(progress, done))
	MeshKit.banner(root, Vector3(7.2, 0.3, 5.6), banner, 5.8)
	return root

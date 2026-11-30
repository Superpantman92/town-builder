extends Node3D
## Tiered walls, the Town Hall, and the plots visible from the map.
## Each site has its own visual so unrelated game events leave ongoing effects alone.

const BUILDING_SCENE: PackedScene = preload("res://scenes/art/building.tscn")
const FIELD_SCENE: PackedScene = preload("res://scenes/art/field_plot.tscn")
const HALL_POSITION := Vector3(0, 0, -1.5)
const WALL_RADIUS := 19.0
const BUILDING_RING := 13.5
const FIELD_RING := 30.0
const FIELD_IDS: Array[String] = ["woodcutter", "quarry", "iron_mine", "farm"]
const IDLE_SCAFFOLD_CAP := 4
const PAD_COLOR := Color(0.5, 0.42, 0.3)
const WALL_PANEL_SIZE := Vector3(5.0, 2.9, 1.2)
const WALL_TOWER_SIZE := Vector3(2.4, 4.7, 2.4)
const GATE_MODEL_HEIGHT := 2.8
const WALL_HEIGHTS: Array[float] = [1.8, 2.4, 3.4, 3.9]

@export var town_id: String = "player"

## Issue #209: the name label and the mood band it shows.
var _name_label: SiteLabel
var _mood_band: String = ""
var _content: Node3D
var _walls: Node3D
var _gatehouse: Node3D
var _hall: Node3D
var _construction: Node3D
var _pads: MultiMeshInstance3D
static var _pad_mesh: BoxMesh
var _life: TownLife
var _town: Town
var _accessible_palette: bool
var _wall_level: int
var _hall_level: int
var _plots: Dictionary[int, Node3D] = {}
var _shown_plots: Dictionary[int, Dictionary] = {}
var _burn_seen: Dictionary[int, int] = {}
var _scaffolds: Dictionary[String, ConstructionSite] = {}
var _idle_scaffolds: Array[ConstructionSite] = []
var _jobs: Dictionary[String, Dictionary] = {}
var _queued_count: int = 0


func _ready() -> void:
	Settings.changed.connect(_refresh_palette)
	Game.build_started.connect(_on_build_started)
	Game.build_finished.connect(_on_build_finished)
	Game.fields_changed.connect(_on_fields_changed)
	Game.walls_changed.connect(_on_walls_changed)
	Game.resources_changed.connect(_on_resources_changed)
	Game.site_captured.connect(func(id: String, _owner: String) -> void:
		if id == town_id:
			rebuild())
	rebuild()


func _refresh_palette() -> void:
	if _accessible_palette != Settings.accessible_palette:
		rebuild()
	elif _town != null and _owns_town():
		for index: int in _plots:
			_apply_plot_dressing(_plots[index], _shown_plots[index])


func _lord_color() -> Color:
	return Palette.lord(_town.owner, _town.color)


func rebuild() -> void:
	_accessible_palette = Settings.accessible_palette
	_retire(_content)
	_content = Node3D.new()
	_content.name = "Content"
	add_child(_content)
	_plots.clear()
	_shown_plots.clear()
	_scaffolds.clear()
	_idle_scaffolds.clear()
	_jobs.clear()
	_town = Game.town(town_id)
	set_process(false)
	if _town == null:
		return
	_walls = null
	_hall = null
	_build_walls(_town)
	MeshKit.cylinder(_content, WALL_RADIUS - 0.5, 0.06, Vector3(0, 0.03, 0), Color(0.6, 0.52, 0.38), 8)
	_build_hall()
	for i: int in _town.plots.size():
		_refresh_plot(i)
	_build_empty_pads()
	var capital: bool = town_id in ["player", "baron", "warlord", "merchant"]
	var priority: SiteLabel.Priority = SiteLabel.Priority.CAPITAL if capital else SiteLabel.Priority.TOWN
	var label := SiteLabel.new(_town.display_name, 44 if capital else 36, _lord_color().lightened(0.35), priority)
	label.position = Vector3(0, 14, 0)
	_content.add_child(label)
	_name_label = label
	_mood_band = ""
	_sync_mood_label()
	_life = TownLife.new()
	_life.name = "TownLife"
	_content.add_child(_life)
	_refresh_life()
	_construction = Node3D.new()
	_construction.name = "Construction"
	_content.add_child(_construction)
	_sync_construction()


func _on_build_started(id: String, _target: String) -> void:
	if id == town_id and _town != null:
		_sync_construction()


## Issue #209: the town name carries its mood band ("Oakford (content)").
func _sync_mood_label() -> void:
	if _name_label == null or _town == null or not is_instance_valid(_name_label):
		return
	var band: String = Game.town_life.band(_town.id) if not _town.is_fort else ""
	if band == _mood_band and _name_label.text != "":
		return
	_mood_band = band
	var suffix: String = {"content": " (content)", "uneasy": " (uneasy)", "strike": " (ON STRIKE)", "": ""}.get(band, "")
	_name_label.set_label_text(_town.display_name + suffix)


func _on_resources_changed(id: String) -> void:
	if id == town_id:
		_sync_mood_label()
	# Cancelling a job emits resources_changed without a build or plot signal.
	if id == town_id and _town != null and _town.queue.size() != _queued_count:
		_sync_construction()


func _on_build_finished(id: String, target: String, level: int) -> void:
	if id != town_id or _town == null:
		return
	var old_level: int = 0
	var visual: Node3D
	match target:
		"town_hall":
			old_level = _hall_level
			if _owns_town() and _town.level(target) > old_level:
				_build_hall()
				visual = _hall
		"wall":
			old_level = _wall_level
			if _town.level(target) > old_level:
				_build_walls(_town)
				visual = _gatehouse
		_:
			var index: int = Town.plot_index(target)
			if Town.is_plot_target(target) and _plots.has(index):
				old_level = int(_shown_plots[index]["level"])
				if _refresh_plot(index):
					visual = _plots[index]
					_update_empty_pads()
	_sync_construction()
	_refresh_life()
	if visual != null:
		var upgraded: bool = old_level > 0 and level > old_level
		ConstructionFinish.play(visual, _site_size(target), _lord_color(), upgraded)
		if _owns_town():
			Sfx.construction_finished(upgraded)


func _on_fields_changed(id: String) -> void:
	if id != town_id or _town == null:
		return
	var changed: bool = false
	for index: int in _town.plots.size():
		if _refresh_plot(index):
			changed = true
	if changed:
		_update_empty_pads()
		_refresh_life()


func _on_walls_changed(id: String) -> void:
	if id == town_id and _town != null:
		_build_walls(_town)
		_refresh_life()


func _owns_town() -> bool:
	return _town.owner == Game.PLAYER_TOWN


func _sync_construction() -> void:
	_queued_count = _town.queue.size()
	_jobs.clear()
	# Show one frame per plot. If multiple upgrades share a target, the first
	# job drives the frame until it completes or is cancelled.
	for entry: Dictionary in _town.queue:
		var target: String = entry["target"]
		var visible_target: bool = target == "wall" or (target == "town_hall" and _owns_town()) \
			or (Town.is_plot_target(target) and _plots.has(Town.plot_index(target)))
		if visible_target and not _jobs.has(target):
			_jobs[target] = entry
	for target: String in _scaffolds.keys():
		if not _jobs.has(target):
			_release_scaffold(_scaffolds[target])
			_scaffolds.erase(target)
	for target: String in _jobs:
		var needs_base: bool = _town.target_level(target) == 0 and target != "wall"
		var repair: bool = bool(_jobs[target].get("repair", false))
		var scaffold: ConstructionSite = _scaffolds.get(target)
		if scaffold != null and scaffold.foundation_needed == needs_base and scaffold.repair == repair:
			continue
		_release_scaffold(scaffold)
		_scaffolds[target] = _create_scaffold(target, needs_base, repair)
	set_process(not _jobs.is_empty())
	_update_construction_progress()


func _release_scaffold(scaffold: ConstructionSite) -> void:
	if scaffold == null:
		return
	if _idle_scaffolds.size() >= IDLE_SCAFFOLD_CAP:
		scaffold.free()
		return
	scaffold.set_active(false)
	scaffold.name = "IdleScaffold" + str(scaffold.get_instance_id())
	_idle_scaffolds.append(scaffold)


func _create_scaffold(target: String, needs_base: bool, repair: bool) -> ConstructionSite:
	var footprint: Vector2 = _site_size(target)
	var at: Vector3
	var angle: float = 0.0
	var height: float = 3.6
	match target:
		"town_hall":
			at = HALL_POSITION
			height = 7.8
		"wall":
			at = Vector3(0, 0, WALL_RADIUS)
			height = WALL_HEIGHTS[clampi(_wall_level + 1, 0, WALL_HEIGHTS.size() - 1)] + 1.7
		_:
			var index: int = Town.plot_index(target)
			at = _plots[index].position
			angle = _plots[index].rotation.y
			if _town.plots[index]["building"] == "watchtower":
				height = 7.0
	var scaffold: ConstructionSite
	for i: int in _idle_scaffolds.size():
		var idle: ConstructionSite = _idle_scaffolds[i]
		if idle.foundation_needed == needs_base and idle.footprint == footprint and idle.height == height:
			scaffold = idle
			_idle_scaffolds.remove_at(i)
			break
	if scaffold == null:
		scaffold = ConstructionSite.new()
		scaffold.footprint = footprint
		scaffold.height = height
		scaffold.foundation_needed = needs_base
	scaffold.name = target.replace(":", "_")
	scaffold.position = at
	scaffold.rotation.y = angle
	scaffold.repair = repair
	if scaffold.get_parent() == null:
		_construction.add_child(scaffold)
	scaffold.set_active(true)
	return scaffold


func _site_size(target: String) -> Vector2:
	match target:
		"town_hall":
			return Vector2(8.4, 6.4)
		"wall":
			return Vector2(7.6, 4.3)
		_:
			var index: int = Town.plot_index(target)
			return Vector2(5.4, 4.6) if bool(_town.plots[index]["inside"]) else Vector2(7.4, 7.4)


func _process(_delta: float) -> void:
	_update_construction_progress()


func _update_construction_progress() -> void:
	for target: String in _jobs:
		var job: Dictionary = _jobs[target]
		var fraction: float = 1.0 - float(job["time_left"]) / maxf(float(job["time_total"]), 0.001)
		_scaffolds[target].set_progress(clampf(fraction, 0.0, 1.0))


static func _retire(node: Node3D) -> void:
	if node != null:
		node.free()


## Angle around the ring, skipping a gap centred on the gate (+Z).
static func ring_angle(i: int, count: int, gap: float) -> float:
	var span: float = TAU - gap
	return gap / 2.0 + span * (i + 0.5) / count


static func ring_pos(angle: float, radius: float) -> Vector3:
	return Vector3(sin(angle) * radius, 0, cos(angle) * radius)


## Wall 0 and 1 share timber art. Defence tiers come from the actual Wall level.
static func wall_model_id(part: String, wall_level: int) -> String:
	return "wall_%s_t%d" % [part, clampi(wall_level, 1, 3)]


func _build_walls(town: Town) -> void:
	_retire(_walls)
	_walls = Node3D.new()
	_walls.name = "Walls"
	_content.add_child(_walls)
	_wall_level = town.level("wall")
	var wall_level: int = _wall_level
	var h: float = WALL_HEIGHTS[clampi(wall_level, 0, WALL_HEIGHTS.size() - 1)]
	var timber: bool = wall_level <= 1
	var sides: int = 8
	var side_len: float = 2.0 * WALL_RADIUS * tan(PI / sides)
	for i: int in sides:
		# Side i faces angle i * 45 deg; side 0 faces +Z (the gate).
		var a: float = TAU * i / sides
		var mid: Vector3 = ring_pos(a, WALL_RADIUS)
		var corner: Vector3 = ring_pos(a + PI / sides, WALL_RADIUS / cos(PI / sides))
		if i == 0:
			_build_gatehouse(mid, side_len, h, _lord_color(), wall_level, town.breach)
		else:
			add_wall_span(_walls, mid, a, Vector3(side_len, h, 1.2), 5 if wall_level >= 3 else 0,
				wall_model_id("segment", wall_level), timber)
		var tower_h: float = h + (0.85 if timber else 1.8)
		add_wall_tower(_walls, corner, a, Vector3(2.4, tower_h, 2.4), 0.5,
			wall_model_id("tower", wall_level), timber)
		if wall_level >= 3 and i % 2 == 1:
			MeshKit.banner(_walls, corner + Vector3(0, (tower_h + 0.5) * 1.11, 0), _lord_color(), 2.5)
	MeshKit.batch_wall_parts(_walls)


func _build_gatehouse(mid: Vector3, side_len: float, h: float, color: Color, wall_level: int, breach: String) -> void:
	_gatehouse = Node3D.new()
	_gatehouse.name = "Gatehouse"
	_gatehouse.position = mid
	_walls.add_child(_gatehouse)
	var timber: bool = wall_level <= 1
	var gh: float = h + (1.15 if timber else 2.0)
	var open_gate: bool = wall_level <= 0 and breach.is_empty()
	for s: int in [-1, 1]:
		var seg_len: float = side_len * 0.3
		var off := Vector3(s * (side_len / 2.0 - seg_len / 2.0), 0, 0)
		if breach == "wall" and s == -1:
			var gap: Node3D = ModelLibrary.instance("wall_breach", func() -> Node3D: return _breach_fallback(seg_len, h))
			gap.name = "WallBreach"
			gap.position = off
			if gap.has_meta("model_id"):
				gap.scale = Vector3(seg_len / WALL_PANEL_SIZE.x, h / WALL_PANEL_SIZE.y, 1.0)
			_gatehouse.add_child(gap)
			continue
		add_wall_span(_gatehouse, off, 0.0, Vector3(seg_len, h, 1.2), 2 if wall_level >= 3 else 0,
			wall_model_id("segment", wall_level), timber)
		var tower_base := Vector3(s * 2.4, 0, 0)
		add_wall_tower(_gatehouse, tower_base, 0.0, Vector3(2.2, gh, 2.6), 0.0,
			wall_model_id("tower", wall_level), timber)
		if wall_level >= 3:
			MeshKit.banner(_gatehouse, tower_base + Vector3(0, gh * 1.11, 0), color, 2.5)
	var lintel: float = 0.35 if timber else 1.4
	var door_h: float = gh - lintel
	MeshKit.box(_gatehouse, Vector3(2.8, lintel, 2.4), Vector3(0, gh - lintel / 2.0, 0),
		Palette.WOOD_DARK if timber else Palette.STONE_DARK)
	if open_gate:
		return
	var gate: Node3D = make_gate(not breach.is_empty(), door_h, wall_model_id("gate", wall_level))
	gate.position.z = -0.9
	_gatehouse.add_child(gate)


## Fit whole panels to a run so crenellations and masonry keep their proportions.
static func add_wall_span(parent: Node3D, mid: Vector3, angle: float, size: Vector3, fallback_merlons: int = 0,
		model_id: String = "wall_segment", timber: bool = false) -> void:
	if ModelLibrary.has_model(model_id):
		var count: int = maxi(1, roundi(size.x / WALL_PANEL_SIZE.x))
		var width: float = size.x / count
		for i: int in count:
			var panel: Node3D = ModelLibrary.instance(model_id)
			var offset := Vector3(width * (i + 0.5) - size.x / 2.0, 0, 0)
			panel.position = mid + offset.rotated(Vector3.UP, angle)
			panel.rotation.y = angle
			panel.scale = Vector3(width, size.y, size.z) / WALL_PANEL_SIZE
			parent.add_child(panel)
		return
	MeshKit.box(parent, size, mid + Vector3(0, size.y / 2.0, 0), Palette.TIMBER if timber else Palette.STONE, angle)
	for i: int in fallback_merlons:
		var offset := Vector3(size.x * ((i + 0.5) / fallback_merlons - 0.5), size.y + 0.3, 0)
		MeshKit.box(parent, Vector3(0.9, 0.6, 1.3), mid + offset.rotated(Vector3.UP, angle), Palette.STONE_DARK, angle)


static func add_wall_tower(parent: Node3D, base: Vector3, angle: float, size: Vector3, cap_height: float,
		model_id: String = "wall_tower", timber: bool = false) -> void:
	if ModelLibrary.has_model(model_id):
		var tower: Node3D = ModelLibrary.instance(model_id)
		tower.position = base
		tower.rotation.y = angle
		tower.scale = (size + Vector3(0, cap_height, 0)) / WALL_TOWER_SIZE
		parent.add_child(tower)
		return
	MeshKit.box(parent, size, base + Vector3(0, size.y / 2.0, 0), Palette.TIMBER if timber else Palette.STONE, angle)
	if cap_height > 0.0:
		var cap := Vector3(size.x + 0.4, cap_height, size.z + 0.4)
		MeshKit.box(parent, cap, base + Vector3(0, size.y + cap_height / 2.0, 0), Palette.STONE_DARK, angle)


static func make_gate(broken: bool, door_h: float, model_id: String = "wall_gate") -> Node3D:
	var gate: Node3D = ModelLibrary.instance("wall_gate_broken" if broken else model_id,
		func() -> Node3D: return _broken_gate_fallback(door_h) if broken else _gate_fallback(door_h))
	gate.name = "GateBroken" if broken else "Gate"
	if gate.has_meta("model_id"):
		gate.scale.y = door_h / GATE_MODEL_HEIGHT
	return gate


static func _gate_fallback(door_h: float) -> Node3D:
	var n := Node3D.new()
	MeshKit.box(n, Vector3(2.6, door_h, 0.3), Vector3(0, door_h / 2.0, 0), Palette.WOOD_DARK)
	return n


## Splintered planks hanging and lying in the gateway.
static func _broken_gate_fallback(door_h: float) -> Node3D:
	var n := Node3D.new()
	MeshKit.box(n, Vector3(0.7, door_h * 0.7, 0.25), Vector3(-1.0, door_h * 0.35, 0), Palette.WOOD_DARK, 0.15)
	MeshKit.box(n, Vector3(0.6, door_h * 0.45, 0.25), Vector3(1.05, door_h * 0.22, 0.1), Palette.WOOD_DARK, -0.25)
	for i: int in 4:
		MeshKit.box(n, Vector3(0.45, 0.12, 2.2), Vector3(-0.7 + i * 0.45, 0.08, 1.3 + (i % 2) * 0.4), Palette.WOOD_DARK, 0.4 * (i - 1.5))
	return n


## Rubble heap where a wall segment came down.
static func _breach_fallback(seg_len: float, h: float) -> Node3D:
	var n := Node3D.new()
	MeshKit.box(n, Vector3(seg_len, h * 0.25, 1.2), Vector3(0, h * 0.125, 0), Palette.STONE)
	for i: int in 6:
		var x: float = -seg_len * 0.4 + seg_len * 0.16 * i
		MeshKit.box(n, Vector3(0.9, 0.6, 0.9), Vector3(x, 0.3, 1.0 + (i % 3) * 0.5), Palette.STONE_DARK, 0.5 * i)
	return n


## Local position of plot `index` (inside plots on the building ring,
## outside plots on the field ring, matching Outskirts.field_position).
static func plot_pos(town: Town, index: int) -> Vector3:
	return ring_pos(plot_angle(town, index), BUILDING_RING if bool(town.plots[index]["inside"]) else FIELD_RING)


static func plot_angle(town: Town, index: int) -> float:
	var group: Array[int] = []
	var inside: bool = bool(town.plots[index]["inside"])
	for i: int in town.plots.size():
		if bool(town.plots[i]["inside"]) == inside:
			group.append(i)
	return ring_angle(group.find(index), group.size(), 1.0 if inside else 1.2)


## Build target under a point in the town's local space: "town_hall" for
## the centre, "plot:N" for a plot, "wall" near the wall, or "" for nothing.
static func target_at(town: Town, local: Vector3) -> String:
	var p := Vector2(local.x, local.z)
	if p.distance_to(Vector2(HALL_POSITION.x, HALL_POSITION.z)) < 3.2:
		return "town_hall"
	for i: int in town.plots.size():
		var c: Vector3 = plot_pos(town, i)
		var r: float = 3.4 if bool(town.plots[i]["inside"]) else 6.0
		if Vector2(c.x, c.z).distance_to(p) < r:
			return Town.plot_target(i)
	if p.length() < WALL_RADIUS + 1.5:
		return "town_hall" if p.length() < WALL_RADIUS - 2.0 else "wall"
	return ""


func _build_hall() -> void:
	_retire(_hall)
	_hall_level = _town.level("town_hall") if _owns_town() else 1
	_hall = BUILDING_SCENE.instantiate()
	_hall.name = "TownHall"
	_hall.set("building_id", "town_hall")
	_hall.set("level", _hall_level)
	_hall.set("banner_color", _lord_color())
	_hall.position = HALL_POSITION
	_content.add_child(_hall)


func _refresh_plot(index: int) -> bool:
	var plot: Dictionary = _town.plots[index]
	var inside: bool = bool(plot["inside"])
	if inside and not _owns_town():
		return false
	if _shown_plots.get(index, {}) == plot:
		return false
	_shown_plots[index] = plot.duplicate()
	_retire(_plots.get(index))
	var building: String = plot["building"]
	var level: int = int(plot["level"])
	var burned: bool = bool(plot["burned"])
	var use_building_scene: bool = level > 0 and not building.is_empty() and not FIELD_IDS.has(building)
	var root: Node3D = BUILDING_SCENE.instantiate() if use_building_scene else Node3D.new()
	if use_building_scene:
		root.set("building_id", building)
		root.set("level", level)
		root.set("banner_color", Color(0.2, 0.2, 0.2) if burned else _lord_color())
		root.set("producing", not Economy.plot_output(_town, index).is_empty())
	root.name = "Plot%d" % index
	root.position = plot_pos(_town, index)
	root.rotation.y = plot_angle(_town, index)
	_plots[index] = root
	_content.add_child(root)
	_build_plot(root, index, plot, inside)
	if _owns_town():
		_apply_plot_dressing(root, plot)
	return true


func _build_plot(root: Node3D, index: int, plot: Dictionary, inside: bool) -> void:
	var building: String = plot["building"]
	var level: int = int(plot["level"])
	var burned: bool = bool(plot["burned"])
	var age: float = 0.0
	if burned:
		if not _burn_seen.has(index):
			_burn_seen[index] = Time.get_ticks_msec()
		age = (Time.get_ticks_msec() - _burn_seen[index]) / 1000.0
		ConstructionSite.add_rubble(root, 4.0 if inside else 7.0)
	else:
		_burn_seen.erase(index)
	if building.is_empty() or level <= 0:
		return
	if FIELD_IDS.has(building):
		var field: Node3D = FIELD_SCENE.instantiate()
		field.set("field_type", building)
		field.set("level", level)
		field.set("burned", burned)
		field.set("producing", not Economy.plot_output(_town, index).is_empty())
		field.set("burn_age", age)
		root.add_child(field)
		return
	if not inside and not burned:
		MeshKit.box(root, Vector3(6.5, 0.1, 6.5), Vector3(0, 0.05, 0), Palette.SOIL)
	if burned:
		char_building(root)
		var fire := PlotFire.new()
		fire.name = "Fire"
		fire.size = 3.2 if inside else 6.5
		fire.age = age
		root.add_child(fire)


## Empty pads keep the same footprint and draw as one batch per town.
func _build_empty_pads() -> void:
	if _pad_mesh == null:
		_pad_mesh = BoxMesh.new()
		_pad_mesh.material = MeshKit.material(PAD_COLOR)
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = _pad_mesh
	instances.instance_count = _town.plots.size()
	_pads = MultiMeshInstance3D.new()
	_pads.name = "EmptyPlotPads"
	_pads.multimesh = instances
	_pads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content.add_child(_pads)
	_update_empty_pads()


func _update_empty_pads() -> void:
	var count: int = 0
	for index: int in _shown_plots:
		var plot: Dictionary = _shown_plots[index]
		if not String(plot["building"]).is_empty() and int(plot["level"]) > 0:
			continue
		var root: Node3D = _plots[index]
		var size: Vector3 = Vector3(2.8, 0.1, 2.4) if bool(plot["inside"]) else Vector3(6.5, 0.1, 6.5)
		var at: Vector3 = root.position + Vector3.UP * 0.08
		_pads.multimesh.set_instance_transform(count, Transform3D(root.basis.scaled_local(size), at))
		count += 1
	_pads.multimesh.visible_instance_count = count


func _apply_plot_dressing(root: Node3D, plot: Dictionary) -> void:
	var range_end: float = PlotDressing.RANGE[Settings.graphics_quality]
	var detail: MeshInstance3D = root.get_node_or_null("PlotDressing")
	if detail == null and range_end > 0.0 and not bool(plot["burned"]):
		detail = PlotDressing.add(root, String(plot["building"]), bool(plot["inside"]))
	if detail != null:
		detail.visible = range_end > 0.0
		detail.visibility_range_end = range_end


func _refresh_life() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var indoor := PackedFloat32Array()
	var field_angle: float = 0.88
	var has_field: bool = false
	# Prefer a productive destination. TownLife caps the pool independently of plot count.
	for i: int in _plots:
		var plot: Dictionary = _shown_plots[i]
		if int(plot["level"]) <= 0 or bool(plot["burned"]):
			continue
		if bool(plot["inside"]):
			indoor.append(atan2(_plots[i].position.x, _plots[i].position.z))
		elif not has_field:
			field_angle = atan2(_plots[i].position.x, _plots[i].position.z)
			has_field = true
	_life.configure(_lord_color(), indoor, field_angle, _wall_level == 0 and _town.breach.is_empty())


## Burnt look for a building: every mesh gets a soot-black, matte material.
static func char_building(node: Node) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.11, 0.09, 0.08)
	mat.roughness = 1.0
	for c: Node in node.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).material_override = mat

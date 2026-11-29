extends Node3D
## Town visuals: wall ring (palisade at Wall 0), gatehouse, Town Hall,
## the 6 inside plots and the 10 outside plots (docs/REDESIGN_ECONOMY_SLOTS.md).
## Empty plots show a bare pad; production buildings show their field.
## The gate faces local +Z. Rebuilds when one of its builds finishes, and
## when a siege breaks the gate (ModelLibrary `wall_gate_broken`) or the wall
## (`wall_breach` gap), each with a primitive fallback (docs 1.6, 2.7).

const HOUSE_SCENE: PackedScene = preload("res://scenes/art/house.tscn")
const BUILDING_SCENE: PackedScene = preload("res://scenes/art/building.tscn")
const FIELD_SCENE: PackedScene = preload("res://scenes/art/field_plot.tscn")
const WALL_RADIUS := 19.0
const BUILDING_RING := 13.5
const HOUSE_RING := 7.0
const FIELD_RING := 30.0
const FIELD_IDS: Array[String] = ["woodcutter", "quarry", "iron_mine", "farm"]
const PAD_COLOR := Color(0.5, 0.42, 0.3)
const WALL_PANEL_SIZE := Vector3(5.0, 2.9, 1.2)
const WALL_TOWER_SIZE := Vector3(2.4, 4.7, 2.4)
const GATE_MODEL_HEIGHT := 2.8

@export var town_id: String = "player"

## "town:plot" -> msec when the plot was first seen burned, so a rebuild (any
## build finishing) keeps a fire in its stage instead of re-igniting it.
static var burn_seen: Dictionary = {}

var _content: Node3D


func _ready() -> void:
	Game.build_finished.connect(_on_build_finished)
	Game.fields_changed.connect(func(id: String) -> void:
		if id == town_id:
			rebuild())
	Game.walls_changed.connect(func(id: String) -> void:
		if id == town_id:
			rebuild())
	Game.site_captured.connect(func(id: String, _owner: String) -> void:
		if id == town_id:
			rebuild())
	rebuild()


func _on_build_finished(id: String, _target: String, _level: int) -> void:
	if id == town_id:
		rebuild()


func rebuild() -> void:
	if _content != null:
		_content.hide()
		_content.queue_free()
	_content = Node3D.new()
	_content.name = "Content"
	add_child(_content)
	var town: Town = Game.town(town_id)
	if town == null:
		return
	_build_walls(town)
	_build_inner(town)
	_build_fields(town)
	var label := SiteLabel.new(town.display_name, 44, town.color.lightened(0.35))
	label.position = Vector3(0, 14, 0)
	_content.add_child(label)


## Angle around the ring, skipping a gap centred on the gate (+Z).
static func ring_angle(i: int, count: int, gap: float) -> float:
	var span: float = TAU - gap
	return gap / 2.0 + span * (i + 0.5) / count


static func ring_pos(angle: float, radius: float) -> Vector3:
	return Vector3(sin(angle) * radius, 0, cos(angle) * radius)


func _build_walls(town: Town) -> void:
	var wall_level: int = town.level("wall")
	var sides: int = 8
	var side_len: float = 2.0 * WALL_RADIUS * tan(PI / sides)
	for i: int in sides:
		# Side i faces angle i * 45 deg; side 0 faces +Z (the gate).
		var a: float = TAU * i / sides
		var mid: Vector3 = ring_pos(a, WALL_RADIUS)
		var corner: Vector3 = ring_pos(a + PI / sides, WALL_RADIUS / cos(PI / sides))
		if wall_level <= 0:
			if i == 0:
				for s: int in [-1, 1]:
					MeshKit.box(_content, Vector3(side_len * 0.35, 1.8, 0.4), mid + Vector3(s * side_len * 0.32, 0.9, 0).rotated(Vector3.UP, a), Palette.TIMBER, a)
			else:
				MeshKit.box(_content, Vector3(side_len, 1.8, 0.4), mid + Vector3(0, 0.9, 0), Palette.TIMBER, a)
			MeshKit.cylinder(_content, 0.35, 2.4, corner + Vector3(0, 1.2, 0), Palette.WOOD_DARK, 6)
			continue
		var h: float = 2.4 + 0.5 * wall_level
		var tower_h: float = h + 1.8
		if i == 0:
			_build_gatehouse(mid, a, side_len, h, town.color, town.breach)
		else:
			add_wall_span(_content, mid, a, Vector3(side_len, h, 1.2), 5)
		add_wall_tower(_content, corner, a, Vector3(2.4, tower_h, 2.4), 0.5)
		if i % 2 == 1:
			MeshKit.banner(_content, corner + Vector3(0, tower_h + 0.5, 0), town.color, 2.5)


func _build_gatehouse(mid: Vector3, a: float, side_len: float, h: float, color: Color, breach: String = "") -> void:
	var gh: float = h + 2.0
	for s: int in [-1, 1]:
		var seg_len: float = side_len * 0.3
		var off := Vector3(s * (side_len / 2.0 - seg_len / 2.0), 0, 0).rotated(Vector3.UP, a)
		if breach == "wall" and s == -1:
			# Breach: the segment beside the gate is a gap of rubble.
			var gap: Node3D = ModelLibrary.instance("wall_breach", func() -> Node3D: return _breach_fallback(seg_len, h))
			gap.name = "WallBreach"
			gap.position = mid + off
			gap.rotation.y = a
			if gap.has_meta("model_id"):
				gap.scale = Vector3(seg_len / WALL_PANEL_SIZE.x, h / WALL_PANEL_SIZE.y, 1.0)
			_content.add_child(gap)
			continue
		add_wall_span(_content, mid + off, a, Vector3(seg_len, h, 1.2))
		var t_off := Vector3(s * 2.4, 0, 0).rotated(Vector3.UP, a)
		add_wall_tower(_content, mid + t_off, a, Vector3(2.2, gh, 2.6), 0.0)
		MeshKit.banner(_content, mid + t_off + Vector3(0, gh, 0), color, 2.5)
	MeshKit.box(_content, Vector3(2.8, 1.4, 2.4), mid + Vector3(0, gh - 0.7, 0), Palette.STONE_DARK, a)
	var broken: bool = breach != ""
	var door_h: float = gh - 1.4
	var gate: Node3D = make_gate(broken, door_h)
	gate.position = mid - Vector3(sin(a), 0, cos(a)) * 0.9
	gate.rotation.y = a
	_content.add_child(gate)


## Fit whole panels to a run so crenellations and masonry keep their proportions.
static func add_wall_span(parent: Node3D, mid: Vector3, angle: float, size: Vector3, fallback_merlons: int = 0) -> void:
	if ModelLibrary.has_model("wall_segment"):
		var count: int = maxi(1, roundi(size.x / WALL_PANEL_SIZE.x))
		var width: float = size.x / count
		for i: int in count:
			var panel: Node3D = ModelLibrary.instance("wall_segment")
			var offset := Vector3(width * (i + 0.5) - size.x / 2.0, 0, 0)
			panel.position = mid + offset.rotated(Vector3.UP, angle)
			panel.rotation.y = angle
			panel.scale = Vector3(width, size.y, size.z) / WALL_PANEL_SIZE
			parent.add_child(panel)
		return
	MeshKit.box(parent, size, mid + Vector3(0, size.y / 2.0, 0), Palette.STONE, angle)
	for i: int in fallback_merlons:
		var offset := Vector3(size.x * ((i + 0.5) / fallback_merlons - 0.5), size.y + 0.3, 0)
		MeshKit.box(parent, Vector3(0.9, 0.6, 1.3), mid + offset.rotated(Vector3.UP, angle), Palette.STONE_DARK, angle)


static func add_wall_tower(parent: Node3D, base: Vector3, angle: float, size: Vector3, cap_height: float) -> void:
	if ModelLibrary.has_model("wall_tower"):
		var tower: Node3D = ModelLibrary.instance("wall_tower")
		tower.position = base
		tower.rotation.y = angle
		tower.scale = (size + Vector3(0, cap_height, 0)) / WALL_TOWER_SIZE
		parent.add_child(tower)
		return
	MeshKit.box(parent, size, base + Vector3(0, size.y / 2.0, 0), Palette.STONE, angle)
	if cap_height > 0.0:
		var cap := Vector3(size.x + 0.4, cap_height, size.z + 0.4)
		MeshKit.box(parent, cap, base + Vector3(0, size.y + cap_height / 2.0, 0), Palette.STONE_DARK, angle)


static func make_gate(broken: bool, door_h: float) -> Node3D:
	var gate: Node3D = ModelLibrary.instance("wall_gate_broken" if broken else "wall_gate",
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
	if p.distance_to(Vector2(0, -1.5)) < 3.2:
		return "town_hall"
	for i: int in town.plots.size():
		var c: Vector3 = plot_pos(town, i)
		var r: float = 3.4 if bool(town.plots[i]["inside"]) else 6.0
		if Vector2(c.x, c.z).distance_to(p) < r:
			return Town.plot_target(i)
	if p.length() < WALL_RADIUS + 1.5:
		return "town_hall" if p.length() < WALL_RADIUS - 2.0 else "wall"
	return ""


func _build_inner(town: Town) -> void:
	MeshKit.cylinder(_content, WALL_RADIUS - 0.5, 0.06, Vector3(0, 0.03, 0), Color(0.6, 0.52, 0.38), 8)
	var owned: bool = town.owner == Game.PLAYER_TOWN
	_place_building("town_hall", town.level("town_hall") if owned else 1, Vector3(0, 0, -1.5), 0.0, town.color)
	if not owned:
		return
	for i: int in town.plots.size():
		if bool(town.plots[i]["inside"]):
			_build_plot(town, i)


func _place_building(id: String, lv: int, pos: Vector3, rot: float, color: Color) -> Node3D:
	var b: Node3D = BUILDING_SCENE.instantiate()
	b.set("building_id", id)
	b.set("level", lv)
	b.set("banner_color", color)
	b.position = pos
	b.rotation.y = rot
	_content.add_child(b)
	return b


func _build_fields(town: Town) -> void:
	for i: int in town.plots.size():
		if not bool(town.plots[i]["inside"]):
			_build_plot(town, i)


## One plot: a pad when empty or under construction, a field for production
## buildings, else the building on a pad (burned: dark pad and fire).
func _build_plot(town: Town, i: int) -> void:
	var plot: Dictionary = town.plots[i]
	var a: float = plot_angle(town, i)
	var pos: Vector3 = plot_pos(town, i)
	var b: String = plot["building"]
	var lv: int = int(plot["level"])
	var key: String = "%s:%d" % [town_id, i]
	var age: float = 0.0
	if bool(plot["burned"]):
		if not burn_seen.has(key):
			burn_seen[key] = Time.get_ticks_msec()
		age = (Time.get_ticks_msec() - int(burn_seen[key])) / 1000.0
	else:
		burn_seen.erase(key)
	if b == "" or lv <= 0:
		MeshKit.box(_content, Vector3(2.8, 0.1, 2.4) if bool(plot["inside"]) else Vector3(6.5, 0.1, 6.5), pos + Vector3(0, 0.08, 0), PAD_COLOR if b == "" else Palette.TIMBER, a)
		return
	if FIELD_IDS.has(b):
		var f: Node3D = FIELD_SCENE.instantiate()
		f.set("field_type", b)
		f.set("level", lv)
		f.set("burned", bool(plot["burned"]))
		f.set("burn_age", age)
		f.position = pos
		f.rotation.y = a
		_content.add_child(f)
		return
	if not bool(plot["inside"]) and not bool(plot["burned"]):
		MeshKit.box(_content, Vector3(6.5, 0.1, 6.5), pos + Vector3(0, 0.05, 0), Palette.SOIL, a)
	var node: Node3D = _place_building(b, lv, pos, a, Color(0.2, 0.2, 0.2) if bool(plot["burned"]) else town.color)
	if bool(plot["burned"]):
		char_building(node)
		var fire := PlotFire.new()
		fire.name = "Fire"
		fire.size = 6.5 if not bool(plot["inside"]) else 3.2
		fire.age = age
		fire.position = pos
		fire.rotation.y = a
		_content.add_child(fire)


## Burnt look for a building: every mesh gets a soot-black, matte material.
static func char_building(node: Node) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.11, 0.09, 0.08)
	mat.roughness = 1.0
	for c: Node in node.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).material_override = mat

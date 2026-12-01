extends Node3D
## An army on the map (docs/REDESIGN_ARMIES_UI.md 1.3, 1.8). Close up: a
## column two abreast, 1.5 m apart, banner bearer leading, one figure per
## soldier (capped). Zoomed out (STRATEGIC): a banner token with the unit
## count, a strength bar and the order icon. Figures come from ModelLibrary
## ("unit_<type>"), with the primitive soldier as fallback.

## Most figures drawn per army; the token shows the real count.
const MAX_FIGURES := 24
## Siege figures drawn individually before the cap applies to the rest.
const MAX_SIEGE_FIGURES := 6
## Camera distance beyond which the army is drawn as a token.
const STRATEGIC_DISTANCE := 150.0
const BANNER_MODEL_HEIGHT := 3.2
## Strategic token size (issue #144: a big, readable, clickable banner).
const TOKEN_SCALE := 1.6
const MODEL_TURN := Basis(Vector3.UP, PI)
## Click radius (map units) around an army: close up / zoomed out.
const PICK_RADIUS := 7.0
const STRATEGIC_PICK_RADIUS := 16.0
const MODEL_PALETTE_PATH := "res://assets/models/lumbria_palette.tres"

static var _owner_materials: Dictionary[Color, StandardMaterial3D] = {}

var army_id: int = -1
var color: Color = Color.WHITE
var foreign_host: bool = false
var _label: Label3D
## Red marker under armies the player is warned about (phase 4).
var _alert: Node3D
var _column: Node3D
var _commander_marker: Node3D
var _token: Node3D
var _bar_fill: MeshInstance3D
var _chevrons: Array[MeshInstance3D] = []
var _selected_ring: MeshInstance3D
class ColumnBatch:
	var node: MultiMeshInstance3D
	var model_scale: Vector3
	var part_transform: Transform3D
	var slots: Array[int] = []


## Useful for checking that batching preserves the same rendered formation.
var batch_columns: bool = true
var _shown_units: Dictionary = {}
var _slots: Array[Vector2] = []
var _figures: Dictionary[int, Node3D] = {}
var _batches: Dictionary[String, ColumnBatch] = {}
var _last_world_position: Vector3
var _has_world_position: bool = false
var _animate: bool = DisplayServer.get_name() != "headless"
var selected: bool = false


func _ready() -> void:
	_column = Node3D.new()
	_column.name = "Column"
	_column.add_child(_make_banner(BANNER_MODEL_HEIGHT))
	add_child(_column)
	_token = Node3D.new()
	_token.name = "Token"
	add_child(_token)
	_token.add_child(_make_banner(7.0))
	var bar_back: MeshInstance3D = MeshKit.box(_token, Vector3(4.2, 0.5, 0.2), Vector3(0, 8.2, 0), Color(0.08, 0.08, 0.1))
	bar_back.layers = WorldDetail.HUD_LAYER
	_bar_fill = MeshKit.box(_token, Vector3(4.0, 0.4, 0.25), Vector3(0, 8.2, 0), Color(0.3, 0.85, 0.35))
	# Combat v3 (issue #161): veterancy chevrons under the banner bar.
	for i: int in 3:
		var chev: MeshInstance3D = MeshKit.box(_token, Vector3(1.6 - 0.3 * i, 0.22, 0.22), Vector3(0, 7.6 - 0.36 * i, 0), Color(0.89, 0.71, 0.29))
		chev.layers = WorldDetail.HUD_LAYER
		chev.visible = false
		_chevrons.append(chev)
	_label = Label3D.new()
	_label.layers = WorldDetail.HUD_LAYER
	_bar_fill.layers = WorldDetail.HUD_LAYER
	_label.font = UiTheme.font(false)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.pixel_size = SiteLabel.SCREEN_PIXEL
	_label.font_size = 32
	_label.outline_size = 7
	_label.no_depth_test = true
	_label.position = Vector3(0, 4.6, 0)
	add_child(_label)
	_alert = Node3D.new()
	add_child(_alert)
	var warning: MeshInstance3D = MeshKit.box(_alert, Vector3(5.0, 0.15, 5.0), Vector3(0, 0.08, 0), Color(0.9, 0.1, 0.1))
	warning.layers = WorldDetail.HUD_LAYER
	_alert.visible = false
	_token.scale = Vector3.ONE * TOKEN_SCALE
	# Selected: a wide gold plate that pulses (see sync), readable at any zoom.
	_selected_ring = MeshKit.box(self, Vector3(7.0, 0.12, 7.0), Vector3(0, 0.06, 0), Color(0.89, 0.71, 0.29))
	_selected_ring.layers = WorldDetail.HUD_LAYER
	_selected_ring.visible = false


## Slot offsets (x, z) of the column: banner at the head (z = 0), then pairs
## of soldiers 1.5 m apart behind it. The army faces +Z of its node.
static func column_slots(count: int) -> Array[Vector2]:
	var spacing: float = float(Defs.mil("column_spacing"))
	var width: int = int(Defs.mil("column_width"))
	var out: Array[Vector2] = []
	for i: int in count:
		var row: int = i / width
		var col: int = i % width
		var x: float = (float(col) - float(width - 1) / 2.0) * spacing
		out.append(Vector2(x, -float(row + 1) * spacing))
	return out


func _rebuild(a: Army) -> void:
	for slot: int in _figures:
		_figures[slot].free()
	for kind: String in _batches:
		_batches[kind].node.free()
	_figures.clear()
	_batches.clear()
	var kinds: Array[String] = figure_kinds(a.units)
	_slots = column_slots(kinds.size())
	for i: int in kinds.size():
		var kind: String = kinds[i]
		if _batches.has(kind):
			_batches[kind].slots.append(i)
			continue
		var figure: Node3D = ModelLibrary.instance("unit_" + kind, _primitive_soldier)
		_apply_owner_colour(figure)
		var part: MeshInstance3D = MeshKit.rigid_mesh(figure) if batch_columns else null
		if part == null:
			figure.position = Vector3(_slots[i].x, 0, _slots[i].y)
			figure.rotation.y = PI
			_column.add_child(figure)
			_figures[i] = figure
			continue
		_batches[kind] = _make_batch(figure, part)
		_batches[kind].slots.append(i)
		figure.free()
	for kind: String in _batches:
		var batch: ColumnBatch = _batches[kind]
		batch.node.multimesh.instance_count = batch.slots.size()
	_update_column(a, _animate and not Settings.reduce_motion)


func _make_batch(figure: Node3D, part: MeshInstance3D) -> ColumnBatch:
	var batch := ColumnBatch.new()
	batch.model_scale = figure.scale
	batch.part_transform = Transform3D.IDENTITY if figure == part else part.transform
	batch.node = MultiMeshInstance3D.new()
	batch.node.multimesh = MultiMesh.new()
	batch.node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.node.multimesh.mesh = part.mesh
	batch.node.material_override = part.material_override
	batch.node.cast_shadow = part.cast_shadow
	_column.add_child(batch.node)
	return batch


func _update_column(a: Army, animated: bool) -> void:
	var moving: bool = a.state == Army.State.MARCHING
	var phase: float = a.id * 0.39
	for kind: String in _batches:
		var batch: ColumnBatch = _batches[kind]
		var multi: MultiMesh = batch.node.multimesh
		for index: int in batch.slots.size():
			var i: int = batch.slots[index]
			var pose: Transform3D = UnitAnimator.gait(Game.clock, i * 0.67 + phase, moving) if animated \
				else Transform3D.IDENTITY
			var origin := Vector3(_slots[i].x, pose.origin.y, _slots[i].y)
			var basis: Basis = (pose.basis * MODEL_TURN).scaled_local(batch.model_scale)
			multi.set_instance_transform(index, Transform3D(basis, origin) * batch.part_transform)
	for i: int in _figures:
		var figure: Node3D = _figures[i]
		var pose: Transform3D = UnitAnimator.gait(Game.clock, i * 0.67 + phase, moving) if animated \
			else Transform3D.IDENTITY
		figure.position.y = pose.origin.y
		figure.quaternion = (pose.basis * MODEL_TURN).get_rotation_quaternion()


func _update_commander(a: Army, animated: bool) -> void:
	var ready: bool = a.commander != null and a.commander.is_ready()
	if _commander_marker == null and ready:
		_commander_marker = ModelLibrary.instance("unit_commander", _primitive_commander)
		_commander_marker.name = "Commander"
		_apply_owner_colour(_commander_marker)
		_column.add_child(_commander_marker)
	if _commander_marker == null:
		return
	_commander_marker.visible = ready
	if ready:
		var pose: Transform3D = UnitAnimator.gait(Game.clock, a.id * 0.39, a.state == Army.State.MARCHING) \
			if animated else Transform3D.IDENTITY
		_commander_marker.transform = Transform3D(pose.basis * MODEL_TURN,
			Vector3(-1.1, pose.origin.y * 0.7, 0.0))


func _primitive_commander() -> Node3D:
	var marker := Node3D.new()
	for x: float in [-0.23, 0.23]:
		for z: float in [-0.46, 0.49]:
			MeshKit.box(marker, Vector3(0.17, 0.74, 0.18), Vector3(x, 0.37, z), Palette.WOOD_DARK)
	MeshKit.box(marker, Vector3(0.66, 0.67, 1.40), Vector3(0, 0.91, 0), Palette.WOOD_DARK)
	MeshKit.box(marker, Vector3(0.39, 0.62, 0.40), Vector3(0, 1.27, -0.55), Palette.WOOD_DARK)
	MeshKit.box(marker, Vector3(0.36, 0.27, 0.51), Vector3(0, 1.57, -0.71), Palette.WOOD_DARK)
	MeshKit.box(marker, Vector3(0.52, 0.63, 0.31), Vector3(0, 1.58, 0.03), color)
	MeshKit.box(marker, Vector3(0.58, 0.75, 0.10), Vector3(0, 1.49, 0.24), color)
	MeshKit.sphere(marker, 0.18, Vector3(0, 2.04, 0.03), Palette.STONE)
	return marker


## Unit type per drawn figure (at most MAX_FIGURES). Issue #150: every type
## present gets at least one figure and siege engines are drawn one by one
## (up to MAX_SIEGE_FIGURES), so a 3rd catapult joining a 30-man army shows up
## instead of falling past the cap. Siege marches at the back of the column.
static func figure_kinds(units: Dictionary) -> Array[String]:
	var types: Array[String] = []
	var siege: Array[String] = []
	for u: String in units:
		var n: int = int(units[u])
		if n <= 0:
			continue
		if String(Defs.unit(u).get("class", "")) == "siege":
			siege.append(u)
		else:
			types.append(u)
	var counts: Dictionary = {}
	var used: int = 0
	for u: String in siege:
		counts[u] = mini(int(units[u]), MAX_SIEGE_FIGURES)
		used += int(counts[u])
	var room: int = maxi(MAX_FIGURES - used, types.size())
	var rest: int = 0
	for u: String in types:
		rest += int(units[u])
	for u: String in types:
		var share: int = int(units[u]) if rest <= room else maxi(1, int(floor(float(units[u]) * room / float(rest))))
		counts[u] = share
	var out: Array[String] = []
	for u: String in types + siege:
		for i: int in int(counts[u]):
			out.append(u)
	return out


func _make_banner(height: float) -> Node3D:
	if foreign_host:
		return CrisisLayer.foreign_banner(height)
	var banner: Node3D = ModelLibrary.instance("army_banner", func() -> Node3D:
		var fallback := Node3D.new()
		MeshKit.banner(fallback, Vector3.ZERO, color, height)
		return fallback)
	if banner.has_meta("model_id"):
		banner.scale.y = height / BANNER_MODEL_HEIGHT
		banner.rotation.y = PI
		_apply_owner_colour(banner)
	return banner


func _apply_owner_colour(model: Node3D) -> void:
	if not model.has_meta("model_id"):
		return
	var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.append(model)
	for child: Node in meshes:
		var instance: MeshInstance3D = child
		if instance.mesh == null or instance.mesh.get_surface_count() != 1:
			continue
		var source: Material = instance.mesh.surface_get_material(0)
		if source == null or source.resource_path != MODEL_PALETTE_PATH:
			continue
		if not _owner_materials.has(color):
			var material: StandardMaterial3D = source.duplicate()
			material.albedo_color = color
			_owner_materials[color] = material
		instance.material_override = _owner_materials[color]


func _primitive_soldier() -> Node3D:
	var fig := Node3D.new()
	MeshKit.box(fig, Vector3(0.6, 0.8, 0.4), Vector3(0, 0.65, 0), color)
	MeshKit.sphere(fig, 0.26, Vector3(0, 1.3, 0), Palette.PLASTER)
	MeshKit.box(fig, Vector3(0.22, 0.45, 0.22), Vector3(0, 0.22, 0), Palette.WOOD_DARK)
	return fig


## How far from the army a click still selects it.
func pick_radius() -> float:
	return STRATEGIC_PICK_RADIUS if is_strategic() else PICK_RADIUS


func is_strategic() -> bool:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return false
	return cam.global_position.distance_squared_to(global_position) > STRATEGIC_DISTANCE * STRATEGIC_DISTANCE


func sync(a: Army) -> void:
	position = a.position(Game.roads)
	var d: Vector3 = position - _last_world_position
	if _has_world_position and d.length_squared() > 0.000001:
		rotation.y = atan2(d.x, d.z)
	_last_world_position = position
	_has_world_position = true
	if a.engagement_id >= 0:
		return
	var strategic: bool = is_strategic()
	_column.visible = not strategic
	_token.visible = strategic
	if not strategic:
		if a.units != _shown_units:
			_shown_units = a.units.duplicate()
			_rebuild(a)
		elif _animate:
			_update_column(a, not Settings.reduce_motion)
		_update_commander(a, _animate and not Settings.reduce_motion)
	var s: float = a.strength()
	var own: bool = a.owner == Game.PLAYER_TOWN
	_bar_fill.visible = own
	_bar_fill.scale = Vector3(maxf(s, 0.02), 1, 1)
	_bar_fill.position.x = -2.0 * (1.0 - s)
	var rank: int = Commander.vet_rank(a.veterancy)
	for i: int in _chevrons.size():
		_chevrons[i].visible = i < rank
	_selected_ring.visible = selected
	if selected:
		var pulse: float = 1.0 if Settings.reduce_motion else 1.0 + 0.08 * sin(Time.get_ticks_msec() / 200.0)
		var grow: float = (TOKEN_SCALE if strategic else 1.0) * pulse
		_selected_ring.scale = Vector3(grow, 1.0, grow)
	var warned: bool = Game.warnings.has(a.id) and Game.watches(Game.PLAYER_TOWN, Game.warnings[a.id]["town"]) \
			and Game.intel_level(Game.PLAYER_TOWN) >= 1
	_alert.visible = warned
	if warned:
		var pulse: float = 1.0 if Settings.reduce_motion else 1.0 + 0.25 * sin(Time.get_ticks_msec() / 150.0)
		_alert.scale = Vector3(pulse, 1.0, pulse)
	_label.modulate = Color(1, 0.35, 0.3) if warned else (UiTheme.GOLD if selected else Color.WHITE)
	_label.position.y = 10.0 * TOKEN_SCALE if strategic else 4.6
	_label.font_size = 40 if own else 32
	_label.text = label_text(a, warned)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		var distance: float = camera.global_position.distance_to(_label.global_position)
		_label.pixel_size = label_pixels(distance, own) * Settings.text_scale / \
			(_label.font_size * maxf(SiteLabel.projection_scale(camera), 1.0))
		_label.modulate.a = label_alpha(distance)
		_label.outline_modulate.a = _label.modulate.a
		_label.visible = _label.modulate.a > 0.05 and not SiteLabel.hidden_by_ui


static func label_pixels(distance: float, own: bool) -> float:
	var normal: float = 17.0 if own else 15.0
	var close: float = smoothstep(30.0, 65.0, distance)
	var far: float = smoothstep(205.0, 310.0, distance)
	return lerpf(12.0, normal, close * (1.0 - far))


static func label_alpha(distance: float) -> float:
	return lerpf(0.65, 1.0, smoothstep(28.0, 65.0, distance)) * (1.0 - smoothstep(265.0, 365.0, distance))


## Captured gold in the army's loot, as "+12g" ("" when it carries none).
static func loot_suffix(a: Army) -> String:
	var carried: int = int(a.loot.get("gold", 0))
	return "+%s" % Currency.format(carried) if carried > 0 else ""


static func label_text(a: Army, warned: bool = false) -> String:
	var gold: String = loot_suffix(a)
	var tail: String = Game.format_clock(ceilf(Game.army_eta(a))) if a.state == Army.State.MARCHING else Army.STATE_NAMES[a.state]
	if gold != "":
		tail += " " + gold
	if a.owner != Game.PLAYER_TOWN:
		var who: String = a.name if a.name != "" and Game.is_npc_faction(a.owner) else "%s army" % Game.owner_name(a.owner)
		return "%s%s · %s" % ["! " if warned else "", who, tail]
	var who: String = a.name if a.name != "" else Game.owner_name(a.owner)
	var chev: String = Commander.chevrons(a.veterancy)
	if chev != "":
		who += " " + chev
	var icon: String = a.order_icon()
	return "%s%s%s · %d · %s" % ["! " if warned else "", (icon + " ") if icon != "" else "", who, a.size(), tail]

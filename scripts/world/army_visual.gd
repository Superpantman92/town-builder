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
var _label: Label3D
## Red marker under armies the player is warned about (phase 4).
var _alert: Node3D
var _column: Node3D
var _token: Node3D
var _bar_fill: MeshInstance3D
var _selected_ring: MeshInstance3D
var _units_key: String = ""
var _figures: Array[Node3D] = []
var _last_world_position: Vector3
var _has_world_position: bool = false
var _animate: bool = DisplayServer.get_name() != "headless"
var selected: bool = false


func _ready() -> void:
	_column = Node3D.new()
	_column.name = "Column"
	add_child(_column)
	_token = Node3D.new()
	_token.name = "Token"
	add_child(_token)
	_token.add_child(_make_banner(7.0))
	MeshKit.box(_token, Vector3(4.2, 0.5, 0.2), Vector3(0, 8.2, 0), Color(0.08, 0.08, 0.1))
	_bar_fill = MeshKit.box(_token, Vector3(4.0, 0.4, 0.25), Vector3(0, 8.2, 0), Color(0.3, 0.85, 0.35))
	_label = Label3D.new()
	_label.font = UiTheme.font(false)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.06
	_label.font_size = 32
	_label.outline_size = 7
	_label.no_depth_test = true
	_label.position = Vector3(0, 4.6, 0)
	add_child(_label)
	_alert = Node3D.new()
	add_child(_alert)
	MeshKit.box(_alert, Vector3(5.0, 0.15, 5.0), Vector3(0, 0.08, 0), Color(0.9, 0.1, 0.1))
	_alert.visible = false
	_token.scale = Vector3.ONE * TOKEN_SCALE
	# Selected: a wide gold plate that pulses (see sync), readable at any zoom.
	_selected_ring = MeshKit.box(self, Vector3(7.0, 0.12, 7.0), Vector3(0, 0.06, 0), Color(0.89, 0.71, 0.29))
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
	for c: Node in _column.get_children():
		_column.remove_child(c)
		c.queue_free()
	_figures.clear()
	var kinds: Array[String] = figure_kinds(a.units)
	var slots: Array[Vector2] = column_slots(kinds.size())
	_column.add_child(_make_banner(BANNER_MODEL_HEIGHT))
	for i: int in kinds.size():
		var u: String = kinds[i]
		var fig: Node3D = ModelLibrary.instance("unit_" + u, _primitive_soldier)
		fig.position = Vector3(slots[i].x, 0, slots[i].y)
		# Models face -Z by convention; the column marches towards +Z.
		fig.rotation.y = PI
		_apply_owner_colour(fig)
		_column.add_child(fig)
		_figures.append(fig)


func _animate_column(a: Army) -> void:
	var moving: bool = a.state == Army.State.MARCHING
	for i: int in _figures.size():
		var figure: Node3D = _figures[i]
		var pose: Transform3D = UnitAnimator.gait(Game.clock, i * 0.67 + a.id * 0.39, moving)
		figure.position.y = pose.origin.y
		figure.quaternion = (pose.basis * MODEL_TURN).get_rotation_quaternion()


## Unit type per drawn figure (at most MAX_FIGURES). Issue #150: every type
## present gets at least one figure and siege engines are drawn one by one
## (up to MAX_SIEGE_FIGURES), so a 3rd catapult joining a 30-man army shows up
## instead of falling past the cap. Siege marches at the back of the column.
static func figure_kinds(units: Dictionary) -> Array[String]:
	var types: Array[String] = []
	var siege: Array[String] = []
	var total: int = 0
	for u: String in units:
		var n: int = int(units[u])
		if n <= 0:
			continue
		total += n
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
	for child: Node in model.find_children("*", "MeshInstance3D", true, false):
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
	return cam.global_position.distance_to(global_position) > STRATEGIC_DISTANCE


func sync(a: Army) -> void:
	var key: String = str(a.units)
	if key != _units_key:
		_units_key = key
		_rebuild(a)
	position = a.position(Game.roads)
	var d: Vector3 = position - _last_world_position
	if _has_world_position and d.length_squared() > 0.000001:
		rotation.y = atan2(d.x, d.z)
	_last_world_position = position
	_has_world_position = true
	var strategic: bool = is_strategic()
	_column.visible = not strategic
	_token.visible = strategic
	if _animate and not strategic and a.engagement_id < 0:
		_animate_column(a)
	var s: float = a.strength()
	var own: bool = a.owner == Game.PLAYER_TOWN
	_bar_fill.visible = own
	_bar_fill.scale = Vector3(maxf(s, 0.02), 1, 1)
	_bar_fill.position.x = -2.0 * (1.0 - s)
	_selected_ring.visible = selected
	if selected:
		var grow: float = (TOKEN_SCALE if strategic else 1.0) * (1.0 + 0.08 * sin(Time.get_ticks_msec() / 200.0))
		_selected_ring.scale = Vector3(grow, 1.0, grow)
	var warned: bool = Game.warnings.has(a.id) and Game.watches(Game.PLAYER_TOWN, Game.warnings[a.id]["town"]) \
			and Game.intel_level(Game.PLAYER_TOWN) >= 1
	_alert.visible = warned
	if warned:
		var pulse: float = 1.0 + 0.25 * sin(Time.get_ticks_msec() / 150.0)
		_alert.scale = Vector3(pulse, 1.0, pulse)
	_label.modulate = Color(1, 0.35, 0.3) if warned else (UiTheme.GOLD if selected else Color.WHITE)
	_label.position.y = 10.0 * TOKEN_SCALE if strategic else 4.6
	_label.font_size = 40 if own else 32
	_label.text = label_text(a, warned)


## Captured gold in the army's loot, as "+12g" ("" when it carries none).
static func loot_suffix(a: Army) -> String:
	var carried: int = int(a.loot.get("gold", 0))
	return "+%s" % Currency.format(carried) if carried > 0 else ""


static func label_text(a: Army, warned: bool = false) -> String:
	var gold: String = loot_suffix(a)
	var tail: String = Game.format_clock(ceilf(a.eta())) if a.state == Army.State.MARCHING else Army.STATE_NAMES[a.state]
	if gold != "":
		tail += " " + gold
	if a.owner != Game.PLAYER_TOWN:
		return "%s%s army · %s" % ["! " if warned else "", Game.owner_name(a.owner), tail]
	var who: String = a.name if a.name != "" else Game.owner_name(a.owner)
	var icon: String = a.order_icon()
	return "%s%s%s · %d · %s" % ["! " if warned else "", (icon + " ") if icon != "" else "", who, a.size(), tail]

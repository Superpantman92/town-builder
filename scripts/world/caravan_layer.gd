class_name CaravanLayer
extends Node3D
## Issue #202: caravans on the 3D map. One small owner-tinted cart per caravan
## the player can see (cargo box in the resource colour, escort riders beside
## it), an optional trade-routes overlay (each visible caravan's path drawn
## in its owner's colour, toggled from the minimap) and a hover tooltip with
## goods, destination, ETA and escort.

const SYNC_S := 0.1
const HOVER_PX := 22.0
const RES_COLORS: Dictionary = {
	"wood": Color(0.55, 0.36, 0.18), "stone": Color(0.62, 0.62, 0.6),
	"iron": Color(0.36, 0.4, 0.48), "grain": Color(0.9, 0.76, 0.3),
}

## Trade-routes overlay on (shared with the minimap).
static var show_routes: bool = false

var _carts: Dictionary = {}
var _timer: float = 0.0
var _routes: MeshInstance3D
var _routes_mesh := ImmediateMesh.new()
var _tip_layer: CanvasLayer
var _tip: PanelContainer
var _tip_label: Label
var _hover_id: int = -1


func _ready() -> void:
	name = "CaravanLayer"
	_routes = MeshInstance3D.new()
	_routes.layers = WorldDetail.HUD_LAYER
	_routes.name = "TradeRoutes"
	_routes.mesh = _routes_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_routes.material_override = mat
	_routes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_routes)
	_tip_layer = CanvasLayer.new()
	_tip_layer.layer = 20
	add_child(_tip_layer)
	_tip = PanelContainer.new()
	_tip.name = "CaravanTooltip"
	_tip.theme = UiTheme.get_theme()
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.hide()
	_tip_label = Label.new()
	_tip_label.add_theme_font_size_override("font_size", 12)
	_tip.add_child(_tip_label)
	_tip_layer.add_child(_tip)
	Game.caravan_arrived.connect(func(c: Dictionary) -> void: _drop(int(c["id"])))
	Game.caravan_ambushed.connect(func(c: Dictionary, _by: String, _p: String, taken: bool) -> void:
		if taken:
			_drop(int(c["id"])))
	Game.match_started.connect(clear)


func clear() -> void:
	for id: int in _carts.keys():
		_drop(id)


func _drop(id: int) -> void:
	if _carts.has(id):
		(_carts[id] as Node3D).queue_free()
		_carts.erase(id)


func cart_count() -> int:
	return _carts.size()


func _process(delta: float) -> void:
	_timer += delta
	if _timer < SYNC_S:
		return
	_timer = 0.0
	sync()


## Matches the carts to the caravans the player can see.
func sync() -> void:
	if Game.roads == null:
		return
	var seen: Dictionary = {}
	var visible_list: Array[Dictionary] = Game.visible_caravans(Game.PLAYER_TOWN)
	for c: Dictionary in visible_list:
		var id: int = int(c["id"])
		seen[id] = true
		var cart: Node3D = _carts.get(id)
		if cart == null:
			cart = _make_cart(c)
			_carts[id] = cart
			add_child(cart)
		var pos: Vector3 = Game.trade_roads.position(c)
		var path: Array = c["path"]
		var i: int = mini(int(c["edge"]) + 1, path.size() - 1)
		var ahead: Vector3 = Game.roads.position_of(String(path[i]))
		cart.position = pos + Vector3(0, 0.35, 0)
		if ahead.distance_to(pos) > 0.05:
			cart.look_at(Vector3(ahead.x, cart.position.y, ahead.z), Vector3.UP)
		(cart.get_node("Escort") as Node3D).visible = not (c.get("escort", {}) as Dictionary).is_empty()
	for id: int in _carts.keys():
		if not seen.has(id):
			_drop(id)
	_draw_routes(visible_list)


func _make_cart(c: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Caravan_%d" % int(c["id"])
	var tint: Color = MapOverlay.owner_color(String(c["owner"]))
	root.add_child(_box(Vector3(1.0, 0.45, 1.6), Vector3.ZERO, tint))
	root.add_child(_box(Vector3(0.8, 0.45, 1.1), Vector3(0, 0.42, 0), RES_COLORS.get(String(c["resource"]), Color.WHITE)))
	for x: float in [-0.55, 0.55]:
		for z: float in [-0.5, 0.5]:
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.22
			cyl.bottom_radius = 0.22
			cyl.height = 0.1
			wheel.mesh = cyl
			wheel.rotation_degrees = Vector3(0, 0, 90)
			wheel.position = Vector3(x, -0.15, z)
			wheel.material_override = _mat(Color(0.25, 0.18, 0.1))
			root.add_child(wheel)
	var escort := Node3D.new()
	escort.name = "Escort"
	for x: float in [-1.0, 1.0]:
		var rider := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.16
		cap.height = 0.7
		rider.mesh = cap
		rider.position = Vector3(x, 0.1, 0.3)
		rider.material_override = _mat(tint.darkened(0.3))
		escort.add_child(rider)
	root.add_child(escort)
	root.set_meta("caravan_id", int(c["id"]))
	return root


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m


static func _box(size: Vector3, at: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = at
	mi.material_override = _mat(c)
	return mi


func _draw_routes(list: Array[Dictionary]) -> void:
	_routes_mesh.clear_surfaces()
	if not show_routes or list.is_empty():
		return
	_routes_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for c: Dictionary in list:
		var col: Color = MapOverlay.owner_color(String(c["owner"]))
		col.a = 0.85
		var path: Array = c["path"]
		var lift: float = 0.6 + 0.08 * float(int(c["id"]) % 4)
		var from: Vector3 = Game.trade_roads.position(c)
		for k: int in range(int(c["edge"]) + 1, path.size()):
			var to: Vector3 = Game.roads.position_of(String(path[k]))
			_routes_mesh.surface_set_color(col)
			_routes_mesh.surface_add_vertex(from + Vector3(0, lift, 0))
			_routes_mesh.surface_set_color(col)
			_routes_mesh.surface_add_vertex(to + Vector3(0, lift, 0))
			from = to
	_routes_mesh.surface_end()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover((event as InputEventMouseMotion).position)


## The caravan id under screen point `at`, or -1.
func caravan_at(at: Vector2) -> int:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return -1
	var best: float = HOVER_PX
	var out: int = -1
	for id: int in _carts:
		var cart: Node3D = _carts[id]
		if cam.is_position_behind(cart.global_position):
			continue
		var d: float = cam.unproject_position(cart.global_position).distance_to(at)
		if d < best:
			best = d
			out = id
	return out


func _hover(at: Vector2) -> void:
	var id: int = caravan_at(at)
	_hover_id = id
	if id < 0:
		_tip.hide()
		return
	var c: Dictionary = Game.trade_roads.caravan(id)
	if c.is_empty():
		_tip.hide()
		return
	_tip_label.text = Game.caravan_text(c)
	_tip.position = at + Vector2(16, 12)
	_tip.reset_size()
	_tip.show()

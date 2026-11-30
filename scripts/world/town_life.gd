class_name TownLife
extends Node3D
## A fixed pool of townsfolk. Routes use the open yard and the verge inside
## the field ring. Each walker shuttles along the same path without respawning.

const MAX_ACTORS := 3
const WALK_SPEED := 1.65
const CART_SPEED := 1.3
const INNER_LANE := 9.3
const OUTER_LANE := 25.5

var ambient_enabled: bool = DisplayServer.get_name() != "headless"
var _actors: Array[TownWorker] = []
var _routes: Array[Curve3D] = []
var _clock: float = 0.0
var _interval: float = 0.0
var _update_interval: float = WorldDetail.AMBIENT_INTERVAL
var _color: Color
var _cap: int = 0
var _indoor_angles: PackedFloat32Array
var _field_angle: float
var _gate_open: bool


func _ready() -> void:
	set_process(false)


func configure(color: Color, indoor_angles: PackedFloat32Array, field_angle: float, gate_open: bool) -> void:
	if not ambient_enabled:
		return
	if not _routes.is_empty() and _indoor_angles == indoor_angles and _field_angle == field_angle and _gate_open == gate_open:
		return
	_color = color
	_routes = _make_routes(indoor_angles, field_angle, gate_open)
	_indoor_angles = indoor_angles
	_field_angle = field_angle
	_gate_open = gate_open
	if not Settings.changed.is_connected(_apply_quality):
		Settings.changed.connect(_apply_quality)
	_apply_quality()
	_update_detail(0.0)
	set_process(true)


func _apply_quality() -> void:
	var next_cap: int = mini(Settings.ambient_actor_cap(), MAX_ACTORS)
	if _cap == next_cap:
		return
	_cap = next_cap
	for i: int in range(_actors.size(), _cap):
		var actor := TownWorker.new()
		actor.name = "CartDriver" if i == 2 else "Villager%d" % (i + 1)
		add_child(actor)
		actor.build(_color.lerp(Palette.TIMBER, 0.48 + 0.16 * i), false, i == 2)
		_actors.append(actor)
	for i: int in _actors.size():
		_actors[i].visible = i < _cap
	_interval = WorldDetail.AMBIENT_INTERVAL


func _update_detail(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var near: bool = camera == null or camera.global_position.distance_squared_to(global_position) \
		<= WorldDetail.AMBIENT_NEAR_DISTANCE * WorldDetail.AMBIENT_NEAR_DISTANCE
	_update_interval = WorldDetail.AMBIENT_INTERVAL if near else WorldDetail.DISTANT_AMBIENT_INTERVAL
	var detail: bool = WorldDetail.near_camera(camera, global_position, WorldDetail.AMBIENT_DISTANCE, OUTER_LANE + 3.0)
	var was_visible: bool = visible
	visible = detail
	if detail:
		_move_actors(delta if was_visible else 0.0)


static func _make_routes(indoor_angles: PackedFloat32Array, field_angle: float, gate_open: bool) -> Array[Curve3D]:
	var routes: Array[Curve3D] = []
	for i: int in 2:
		var side: float = 1.0 if i == 0 else -1.0
		var target: float = indoor_angles[i] if i < indoor_angles.size() else side * 2.2
		var start: float = side * 0.44
		var yard := Curve3D.new()
		if indoor_angles.size() >= 2:
			start = indoor_angles[(i + 1) % indoor_angles.size()]
			yard.add_point(_ring(start, 10.6))
		else:
			yard.add_point(Vector3(side * 3.0, 0.08, 3.8))
		yard.add_point(_ring(start, INNER_LANE))
		_add_arc(yard, start, target, INNER_LANE)
		yard.add_point(_ring(target, 10.6))
		routes.append(yard)
	var cart := Curve3D.new()
	cart.add_point(Vector3(0.58, 0.08, 10.5 if gate_open else 21.4))
	cart.add_point(_ring(0.0, OUTER_LANE))
	_add_arc(cart, 0.0, field_angle, OUTER_LANE)
	cart.add_point(_ring(field_angle, 26.2))
	routes.append(cart)
	return routes


static func _add_arc(curve: Curve3D, from: float, to: float, radius: float) -> void:
	var turn: float = angle_difference(from, to)
	var steps: int = maxi(1, ceili(absf(turn) / 0.28))
	for i: int in range(1, steps + 1):
		curve.add_point(_ring(from + turn * float(i) / steps, radius))


static func _ring(angle: float, radius: float) -> Vector3:
	return Vector3(sin(angle) * radius, 0.08, cos(angle) * radius)


func _process(delta: float) -> void:
	if not Game.paused and not Game.match_over:
		_clock += delta
	_interval += delta
	if _interval >= _update_interval:
		var elapsed: float = _interval
		_interval = 0.0
		_update_detail(elapsed)


func _move_actors(delta: float) -> void:
	for i: int in _cap:
		var route: Curve3D = _routes[i]
		var length: float = route.get_baked_length()
		var speed: float = CART_SPEED if i == 2 else WALK_SPEED
		var travelled: float = i * 6.0 + 1.0 + speed * _clock
		var distance: float = fposmod(travelled, length * 2.0)
		var offset: float = length - absf(length - distance)
		var actor: TownWorker = _actors[i]
		actor.position = route.sample_baked(offset)
		var forward: Vector3 = route.sample_baked(minf(offset + 0.35, length)) - route.sample_baked(maxf(offset - 0.35, 0.0))
		var heading: float = atan2(forward.x, forward.z) + (PI if distance > length else 0.0)
		actor.rotation.y = lerp_angle(actor.rotation.y, heading, minf(1.0, delta * 8.0)) if delta > 0.0 else heading
		actor.walk(travelled)

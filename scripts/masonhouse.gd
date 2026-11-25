class_name Masonhouse
extends StaticBody3D
## The stonemasons' yard (#49): a compact castle-like gatehouse with a raw
## stone input pile, a cutting bench, and a slab output rack beside it.
##
## Raw stone from the player and masons goes on the input pile. A mason
## assigned with the `CutterLever` cuts it into slabs at the bench; slabs stack
## on the `SlabRack`. The `SpawnMasonButton` on the gatehouse hires stonemasons
## for planks; they appear on the pad in front of the arch.

const STONES_PER_ROW: int = 5
const PILE_ROWS: int = 6
const PILE_SLOTS: int = STONES_PER_ROW * PILE_ROWS
const STONE_COLOR: Color = Color(0.5, 0.52, 0.54)
const WALL_COLOR: Color = Color(0.6, 0.6, 0.57)
const TRIM_COLOR: Color = Color(0.47, 0.47, 0.45)
const OPENING_COLOR: Color = Color(0.12, 0.1, 0.09)
const ROOF_COLOR: Color = Color(0.55, 0.2, 0.15)
const DOOR_COLOR: Color = Color(0.36, 0.22, 0.12)

## Raw stone the input pile holds before masons stop starting new rocks.
@export_range(1, 100, 1, "or_greater") var capacity: int = HubEconomy.DEFAULT_MASON_CAPACITY
## Slabs the output rack holds before the bench stops.
@export_range(1, 100, 1, "or_greater") var output_capacity: int = HubEconomy.DEFAULT_MASON_CAPACITY
@export_range(1, 10, 1, "or_greater") var stone_per_batch: int = HubEconomy.DEFAULT_STONE_PER_BATCH
@export_range(1, 10, 1, "or_greater") var slabs_per_batch: int = HubEconomy.DEFAULT_SLABS_PER_BATCH
## Seconds the cutter takes to cut one batch.
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var cut_seconds: float = HubEconomy.DEFAULT_CUT_SECONDS
@export var reach: float = 0.3

@onready var stack: Node3D = $InputPile/Stack
@onready var full_sign: Label3D = $InputPile/Full
@onready var slab_rack: SlabRack = $SlabRack
@onready var cutter_lever: SawyerLever = $CutterLever
@onready var spawn_button: SpawnWorkerButton = $SpawnMasonButton
@onready var _full_plaque: MeshInstance3D = $InputPile/FullPlaque
@onready var _delivery_point: Marker3D = $DeliveryPoint
@onready var _station_point: Marker3D = $CuttingBench/StationPoint
@onready var _mason_pad: Marker3D = $MasonPad
@onready var _cut_sound: AudioStreamPlayer3D = $CuttingBench/CutSound
@onready var _footprint_shape: CollisionShape3D = $Footprint
@onready var _gatehouse: Node3D = $Gatehouse

var _economy: HubEconomy
var _footprint: WorkerFootprint
var _last_output: int = 0
var _stone_mesh: BoxMesh
var _stone_material: StandardMaterial3D


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	_footprint = WorkerFootprint.new(self, _footprint_shape)
	_stone_mesh = BoxMesh.new()
	_stone_mesh.size = Vector3(0.2, 0.16, 0.22)
	_stone_material = _material(STONE_COLOR)
	_build_gatehouse()


## Binds the stocks and controls. `spawn_mason` is Town's hire callback.
func bind(economy: HubEconomy, spawn_mason: Callable = Callable()) -> void:
	if _economy != null:
		_economy.board_changed.disconnect(_show_stock)
		_economy.mason_output_changed.disconnect(_on_output_changed)
	_economy = economy
	var station: ProcessingStation = economy.masonhouse
	station.input_capacity = capacity
	station.output_capacity = output_capacity
	station.inputs_per_batch = stone_per_batch
	station.outputs_per_batch = slabs_per_batch
	station.batch_seconds = cut_seconds
	economy.mason_input_position = delivery_position()
	economy.mason_cut_position = station_position()
	economy.mason_output_position = slab_rack.pickup_position()
	economy.mason_reach = maxf(reach, WorkerAgent.WAYPOINT_REACH)
	economy.has_masonhouse = true
	economy.board_changed.connect(_show_stock)
	economy.mason_output_changed.connect(_on_output_changed)
	slab_rack.bind(economy)
	cutter_lever.bind(economy)
	if spawn_mason.is_valid():
		spawn_button.bind(spawn_mason,
			"[Click / E] Spawn mason (%d planks)" % economy.spawn_mason_plank_cost)
	_last_output = economy.mason_output
	_show_stock(economy.board_snapshot())


## Where newly hired masons appear: the pad in front of the gate arch.
func spawn_position() -> Vector3:
	return _mason_pad.global_position


## Where the assigned cutter stands to work.
func station_position() -> Vector3:
	return _station_point.global_position


## Where raw stone is dropped on the input pile.
func delivery_position() -> Vector3:
	return _delivery_point.global_position


func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _footprint.around(from, to)


## Only a carried stone chunk is accepted here.
func can_interact(actor: Node) -> bool:
	return _economy != null and actor is Player and (actor as Player).carried_stone > 0


func prompt_text(_actor: Node) -> String:
	if _economy != null and _economy.mason_input_full:
		return "Masonhouse stone pile full"
	return "[Click / E] Deliver stone"


func interact(actor: Node) -> void:
	if not can_interact(actor) or _economy.mason_input_full:
		return
	_economy.add_mason_input((actor as Player).drop_stone())


func interact_position() -> Vector3:
	return delivery_position()


func _on_output_changed(total: int) -> void:
	# A finished slab: a short knock from the bench.
	if total > _last_output and _economy.cutter != null and is_inside_tree():
		_cut_sound.play()
	_last_output = total


func _show_stock(snapshot: HubStockSnapshot) -> void:
	var per_slot: int = maxi(1, ceili(float(snapshot.mason_input_capacity) / PILE_SLOTS))
	var visible_stones: int = ceili(float(snapshot.mason_input) / per_slot)
	full_sign.visible = snapshot.mason_input_full
	_full_plaque.visible = snapshot.mason_input_full
	while stack.get_child_count() > visible_stones:
		stack.get_child(-1).free()
	for index: int in range(stack.get_child_count(), visible_stones):
		var stone: MeshInstance3D = MeshInstance3D.new()
		stone.mesh = _stone_mesh
		stone.material_override = _stone_material
		var row: int = floori(float(index) / STONES_PER_ROW)
		var column: int = index % STONES_PER_ROW
		# Each row is a little narrower so the pile rises into a heap.
		var spread: float = 0.22 - row * 0.015
		stone.position = Vector3((column - 2) * spread, 0.36 + row * 0.15, (row % 2) * 0.12 - 0.06)
		stone.rotation.y = (index * 0.7) - floorf(index * 0.7)
		stack.add_child(stone)


## Placeholder low-poly gatehouse: two heavy piers round an arched opening,
## crenellated parapet, and a short round tower with a pointed roof.
func _build_gatehouse() -> void:
	var wall: StandardMaterial3D = _material(WALL_COLOR)
	var trim: StandardMaterial3D = _material(TRIM_COLOR)
	var opening: StandardMaterial3D = _material(OPENING_COLOR)
	var roof: StandardMaterial3D = _material(ROOF_COLOR)
	var door: StandardMaterial3D = _material(DOOR_COLOR)
	_box("PierLeft", Vector3(-0.85, 1.3, 0.0), Vector3(0.7, 2.6, 1.9), wall)
	_box("PierRight", Vector3(0.85, 1.3, 0.0), Vector3(0.7, 2.6, 1.9), wall)
	_box("Lintel", Vector3(0.0, 2.25, 0.0), Vector3(1.0, 0.7, 1.9), wall)
	_box("Opening", Vector3(0.0, 0.85, 0.0), Vector3(1.0, 1.7, 1.94), opening)
	var arch: MeshInstance3D = _cylinder("Arch", Vector3(0.0, 1.7, 0.0), 0.5, 0.5, 1.96, opening)
	arch.rotation.x = PI * 0.5
	_box("Portcullis", Vector3(0.0, 1.45, 0.9), Vector3(0.9, 0.12, 0.08), door)
	_box("Plinth", Vector3(0.0, 0.1, 0.0), Vector3(2.5, 0.2, 2.05), trim)
	_box("Parapet", Vector3(0.0, 2.66, 0.0), Vector3(2.5, 0.14, 2.05), trim)
	for index: int in 4:
		var x: float = -1.05 + index * 0.7
		_box("MerlonFront%d" % index, Vector3(x, 2.9, 0.85), Vector3(0.36, 0.36, 0.3), wall)
		_box("MerlonBack%d" % index, Vector3(x, 2.9, -0.85), Vector3(0.36, 0.36, 0.3), wall)
	_cylinder("Tower", Vector3(-1.05, 1.9, -0.75), 0.55, 0.6, 3.8, wall)
	_cylinder("TowerRing", Vector3(-1.05, 3.85, -0.75), 0.66, 0.66, 0.18, trim)
	_cylinder("TowerRoof", Vector3(-1.05, 4.4, -0.75), 0.0, 0.72, 0.95, roof)
	_box("Window", Vector3(-1.05, 2.8, -0.17), Vector3(0.14, 0.36, 0.06), opening)


func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	return material


func _box(part: String, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return _add_part(part, at, mesh, material)


func _cylinder(
	part: String, at: Vector3, top: float, bottom: float, height: float, material: Material
) -> MeshInstance3D:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 8
	return _add_part(part, at, mesh, material)


func _add_part(part: String, at: Vector3, mesh: Mesh, material: Material) -> MeshInstance3D:
	var view: MeshInstance3D = MeshInstance3D.new()
	view.name = part
	view.mesh = mesh
	view.material_override = material
	view.position = at
	_gatehouse.add_child(view)
	return view

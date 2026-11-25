class_name SlabRack
extends StaticBody3D
## The masonhouse's output rack (#49). Cut slabs stack here and are not
## spendable until carried to the hall chute (by the player, or by autopilot
## masons). Mirrors the lumber yard's `PlankRack`.

const SLABS_PER_ROW: int = 2
const RACK_ROWS: int = 15
const RACK_SLOTS: int = SLABS_PER_ROW * RACK_ROWS
const SLAB_SIZE: Vector3 = Vector3(0.42, 0.07, 0.8)
const SLAB_COLOR: Color = Color(0.7, 0.71, 0.7)

@onready var stack: Node3D = $Stack
@onready var full_sign: Label3D = $Full
@onready var _full_plaque: MeshInstance3D = $FullPlaque
@onready var _pickup_point: Marker3D = $PickupPoint

var _economy: HubEconomy
var _slab_mesh: BoxMesh
var _slab_material: StandardMaterial3D


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	_slab_mesh = BoxMesh.new()
	_slab_mesh.size = SLAB_SIZE
	_slab_material = StandardMaterial3D.new()
	_slab_material.albedo_color = SLAB_COLOR


## Solid and interactive only once the finished masonhouse is bound.
func bind(economy: HubEconomy) -> void:
	if _economy != null:
		_economy.board_changed.disconnect(_show_stock)
	_economy = economy
	collision_layer = CarryItem.WORLD_LAYER
	_economy.board_changed.connect(_show_stock)
	_show_stock(_economy.board_snapshot())


func pickup_position() -> Vector3:
	return _pickup_point.global_position


func can_interact(actor: Node) -> bool:
	if _economy == null or not actor is Player:
		return false
	var player: Player = actor as Player
	if player.is_carrying():
		return player.carried_slabs > 0
	return _economy.mason_output > 0 and player.can_carry_more()


func prompt_text(actor: Node) -> String:
	if actor is Player and (actor as Player).is_carrying():
		if _economy != null and _economy.mason_output >= _economy.masonhouse.output_capacity:
			return "Slab rack full"
		return "[Click / E] Put slab back"
	return "[Click / E] Take slab"


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	var player: Player = actor as Player
	if player.is_carrying():
		if _economy.mason_output < _economy.masonhouse.output_capacity:
			_economy.add_mason_output(player.drop_slab())
	elif _economy.try_take_mason_output(1) > 0:
		player.pick_up_slab()


func interact_position() -> Vector3:
	return pickup_position()


func _show_stock(snapshot: HubStockSnapshot) -> void:
	var per_slot: int = maxi(1, ceili(float(snapshot.mason_output_capacity) / RACK_SLOTS))
	var visible_slabs: int = ceili(float(snapshot.mason_output) / per_slot)
	full_sign.visible = snapshot.mason_output_full
	_full_plaque.visible = snapshot.mason_output_full
	while stack.get_child_count() > visible_slabs:
		stack.get_child(-1).free()
	for index: int in range(stack.get_child_count(), visible_slabs):
		var slab: MeshInstance3D = MeshInstance3D.new()
		slab.mesh = _slab_mesh
		slab.material_override = _slab_material
		var row: int = floori(float(index) / SLABS_PER_ROW)
		var column: int = index % SLABS_PER_ROW
		slab.position = Vector3((column - 0.5) * 0.45, 0.2 + row * 0.075, 0.015 if row % 2 == 0 else -0.015)
		stack.add_child(slab)

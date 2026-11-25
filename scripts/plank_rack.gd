class_name PlankRack
extends StaticBody3D
## The lumber yard's output rack. Sawn planks stack here and are not spendable
## until carried to the hall chute (by the player, or by autopilot carriers).

const PLANKS_PER_ROW: int = 4
const RACK_ROWS: int = 10
const RACK_SLOTS: int = PLANKS_PER_ROW * RACK_ROWS
const PLANK_SIZE: Vector3 = Vector3(0.2, 0.055, 0.86)
const PLANK_COLOR: Color = Color(0.86, 0.66, 0.4)

@onready var stack: Node3D = $Stack
@onready var full_sign: Label3D = $Full
@onready var _full_plaque: MeshInstance3D = $FullPlaque
@onready var _pickup_point: Marker3D = $PickupPoint

var _economy: HubEconomy
var _plank_mesh: BoxMesh
var _plank_material: StandardMaterial3D


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	_plank_mesh = BoxMesh.new()
	_plank_mesh.size = PLANK_SIZE
	_plank_material = StandardMaterial3D.new()
	_plank_material.albedo_color = PLANK_COLOR


## Solid and interactive only once the finished yard is bound.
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
		return player.carried_planks > 0 or player.carried == Player.Carried.WEAPON
	return _economy.yard_planks > 0 and player.can_carry_more()


func prompt_text(actor: Node) -> String:
	if actor is Player and (actor as Player).is_carrying():
		if (actor as Player).carried == Player.Carried.WEAPON:
			return "Plank rack takes planks"
		if _economy != null and _economy.yard_planks >= _economy.yard_output_capacity:
			return "Plank rack full"
		return "[Click / E] Put plank back"
	return "[Click / E] Take plank"


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	var player: Player = actor as Player
	if player.is_carrying():
		if player.carried_planks > 0 and _economy.yard_planks < _economy.yard_output_capacity:
			_economy.add_yard_planks(player.drop_plank())
	elif _economy.try_take_yard_planks(1) > 0:
		player.pick_up_plank()


func interact_position() -> Vector3:
	return pickup_position()


func _show_stock(snapshot: HubStockSnapshot) -> void:
	var per_slot: int = maxi(1, ceili(float(snapshot.yard_output_capacity) / RACK_SLOTS))
	var visible_planks: int = ceili(float(snapshot.yard_planks) / per_slot)
	full_sign.visible = snapshot.output_full
	_full_plaque.visible = snapshot.output_full
	while stack.get_child_count() > visible_planks:
		stack.get_child(-1).free()
	for index: int in range(stack.get_child_count(), visible_planks):
		var plank: MeshInstance3D = MeshInstance3D.new()
		plank.mesh = _plank_mesh
		plank.material_override = _plank_material
		var row: int = floori(float(index) / PLANKS_PER_ROW)
		var column: int = index % PLANKS_PER_ROW
		# Alternate rows lean slightly so the stack reads as boards, not a block.
		plank.position = Vector3((column - (PLANKS_PER_ROW - 1) * 0.5) * 0.215,
			0.19 + row * 0.06, 0.02 if row % 2 == 0 else -0.02)
		stack.add_child(plank)

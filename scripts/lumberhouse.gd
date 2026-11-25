class_name Lumberhouse
extends StaticBody3D
## The worker drop-off and the leader's take/put interaction for staged wood.

const CUT_LOG: PackedScene = preload("res://scenes/props/cut_log.tscn")
const LOGS_PER_ROW: int = 10
const RACK_ROWS: int = 4
const RACK_SLOTS: int = LOGS_PER_ROW * RACK_ROWS

@export_range(1, 100, 1, "or_greater") var capacity: int = HubEconomy.DEFAULT_PILE_CAPACITY
@export_range(1, 10, 1, "or_greater") var logs_per_model: int = 1
@export var reach: float = 0.3

@onready var stack: Node3D = $Stack
@onready var full_sign: Label3D = $Full
@onready var _full_plaque: MeshInstance3D = $FullPlaque
@onready var _delivery_point: Marker3D = $DeliveryPoint
@onready var _collision: CollisionShape3D = $Collision

var _economy: HubEconomy
var _footprint: WorkerFootprint


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	_footprint = WorkerFootprint.new(self, _collision)


func bind(economy: HubEconomy) -> void:
	if _economy != null:
		_economy.board_changed.disconnect(_show_stock)
	_economy = economy
	_economy.pile_capacity = capacity
	_economy.board_changed.connect(_show_stock)
	_show_stock(_economy.board_snapshot())


func delivery_position() -> Vector3:
	return _delivery_point.global_position


func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _footprint.around(from, to)


func can_interact(actor: Node) -> bool:
	if _economy == null or not actor is Player:
		return false
	var player: Player = actor as Player
	if player.is_carrying():
		# Keep the rack targeted at capacity so E doesn't drop the log at the player's feet.
		return player.carried_wood > 0
	return _economy.pile_wood > 0 and player.can_carry_more()


func prompt_text(actor: Node) -> String:
	if actor is Player and (actor as Player).is_carrying():
		return "Lumberhouse full" if _economy != null and _economy.pile_full else "[Click / E] Deliver log"
	return "[Click / E] Take log"


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	var player: Player = actor as Player
	if player.is_carrying():
		if not _economy.pile_full:
			_economy.add_pile_wood(player.drop_log())
	elif _economy.try_take_pile_wood(1) > 0:
		player.pick_up_log()


func interact_position() -> Vector3:
	return delivery_position()


func _show_stock(snapshot: HubStockSnapshot) -> void:
	# Group more logs per model when the configured capacity exceeds the rack.
	var logs_per_slot: int = maxi(logs_per_model, ceili(float(snapshot.pile_capacity) / RACK_SLOTS))
	var visible_logs: int = ceili(float(snapshot.pile_wood) / logs_per_slot)
	full_sign.visible = snapshot.pile_full
	_full_plaque.visible = snapshot.pile_full
	while stack.get_child_count() > visible_logs:
		stack.get_child(-1).free()
	for index: int in range(stack.get_child_count(), visible_logs):
		var log_view: Node3D = CUT_LOG.instantiate() as Node3D
		var row: int = floori(float(index) / LOGS_PER_ROW)
		var column: int = index % LOGS_PER_ROW
		var rack_gap: float = -0.115 if column < LOGS_PER_ROW * 0.5 else 0.115
		var x: float = (column - (LOGS_PER_ROW - 1) * 0.5) * 0.24 + rack_gap
		log_view.position = Vector3(x, 0.32 + row * 0.227, 0.0)
		log_view.rotation.y = PI * 0.5
		stack.add_child(log_view)

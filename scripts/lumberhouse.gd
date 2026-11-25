class_name Lumberhouse
extends StaticBody3D
## The lumber yard. Raw logs from the player and workers go on the input rack
## (`pile_wood`). An assigned sawyer (see `SawyerLever`) saws them into planks
## at the saw station; planks stack on the output `PlankRack`.

const CUT_LOG: PackedScene = preload("res://scenes/props/cut_log.tscn")
const LOGS_PER_ROW: int = 10
const RACK_ROWS: int = 4
const RACK_SLOTS: int = LOGS_PER_ROW * RACK_ROWS

@export_range(1, 100, 1, "or_greater") var capacity: int = HubEconomy.DEFAULT_PILE_CAPACITY
@export_range(1, 10, 1, "or_greater") var logs_per_model: int = 1
@export var reach: float = 0.3
## Planks the output rack holds before the saw stops.
@export_range(1, 100, 1, "or_greater") var output_capacity: int = HubEconomy.DEFAULT_OUTPUT_CAPACITY
## Logs one saw batch uses, and the planks it makes.
@export_range(1, 10, 1, "or_greater") var logs_per_batch: int = HubEconomy.DEFAULT_LOGS_PER_BATCH
@export_range(1, 20, 1, "or_greater") var planks_per_batch: int = HubEconomy.DEFAULT_PLANKS_PER_BATCH
## Seconds the sawyer takes to saw one batch.
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var saw_seconds: float = HubEconomy.DEFAULT_SAW_SECONDS

@onready var stack: Node3D = $InputRack/Stack
@onready var full_sign: Label3D = $InputRack/Full
@onready var plank_rack: PlankRack = $PlankRack
@onready var sawyer_lever: SawyerLever = $SawyerLever
@onready var _full_plaque: MeshInstance3D = $InputRack/FullPlaque
@onready var _delivery_point: Marker3D = $DeliveryPoint
@onready var _station_point: Marker3D = $SawStation/StationPoint
@onready var _saw_sound: AudioStreamPlayer3D = $SawStation/SawSound
@onready var _footprint_shape: CollisionShape3D = $Footprint

var _economy: HubEconomy
var _footprint: WorkerFootprint
var _last_yard_planks: int = 0


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	# Workers walk round the whole yard: log rack, saw station, and plank rack.
	_footprint = WorkerFootprint.new(self, _footprint_shape)


func bind(economy: HubEconomy) -> void:
	if _economy != null:
		_economy.board_changed.disconnect(_show_stock)
	if _economy != null and _economy.yard_planks_changed.is_connected(_on_yard_planks_changed):
		_economy.yard_planks_changed.disconnect(_on_yard_planks_changed)
	_economy = economy
	_economy.pile_capacity = capacity
	_economy.yard_output_capacity = output_capacity
	_economy.logs_per_batch = logs_per_batch
	_economy.planks_per_batch = planks_per_batch
	_economy.saw_seconds = saw_seconds
	_economy.saw_position = station_position()
	_economy.output_position = plank_rack.pickup_position()
	_economy.board_changed.connect(_show_stock)
	_economy.yard_planks_changed.connect(_on_yard_planks_changed)
	plank_rack.bind(economy)
	sawyer_lever.bind(economy)
	_show_stock(_economy.board_snapshot())


## Where the assigned sawyer stands to work.
func station_position() -> Vector3:
	return _station_point.global_position


func delivery_position() -> Vector3:
	return _delivery_point.global_position


func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _footprint.around(from, to)


func can_interact(actor: Node) -> bool:
	if _economy == null or not actor is Player:
		return false
	var player: Player = actor as Player
	if player.is_carrying():
		# Keep the rack targeted so the player can see why delivery was refused.
		return player.carried_wood > 0 or player.carried == Player.Carried.WEAPON
	return _economy.pile_wood > 0 and player.can_carry_more()


func _on_yard_planks_changed(total: int) -> void:
	# A finished batch: a short rasp from the saw.
	if total > _last_yard_planks and _economy.sawyer != null and is_inside_tree():
		_saw_sound.play()
	_last_yard_planks = total


func prompt_text(actor: Node) -> String:
	if actor is Player and (actor as Player).is_carrying():
		if (actor as Player).carried == Player.Carried.WEAPON:
			return "Lumberhouse takes logs"
		return "Lumberhouse full" if _economy != null and _economy.pile_full else "[Click / E] Deliver log"
	return "[Click / E] Take log"


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	var player: Player = actor as Player
	if player.is_carrying():
		if player.carried_wood > 0 and not _economy.pile_full:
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

class_name TownHall
extends Node3D
## Connects the console to the economy and supplies waypoints around its footprint.

@onready var worker_spawn: Marker3D = $WorkerSpawn
@onready var _console_shape: CollisionShape3D = $Console/Collision
@onready var _delivery_point: Marker3D = $DeliveryPoint
@onready var _chute: DepositChute = $Console/Chute
@onready var _button: SpawnWorkerButton = $Console/SpawnButton
@onready var _lever: AutopilotLever = $Console/AutopilotLever
@onready var _board: StockBoard = $Console/StockBoard
@onready var _tax_pot: TaxPot = $Console/TaxPot

var _footprint: WorkerFootprint


func _ready() -> void:
	_footprint = WorkerFootprint.new(self, _console_shape)


func bind(economy: HubEconomy, spawn_worker: Callable) -> void:
	_chute.bind(economy)
	_button.bind(spawn_worker)
	_lever.bind(economy)
	_board.bind(economy)
	_tax_pot.bind(economy)


func delivery_position() -> Vector3:
	return _delivery_point.global_position


func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _footprint.around(from, to)

class_name TownHall
extends Node3D
## Connects the console to the economy and supplies waypoints around its footprint.

@onready var worker_spawn: Marker3D = $WorkerSpawn
@onready var leader_respawn: Marker3D = $LeaderRespawn
@onready var _console_shape: CollisionShape3D = $Console/Collision
@onready var _delivery_point: Marker3D = $DeliveryPoint
@onready var _chute: DepositChute = $Console/Chute
@onready var _button: SpawnWorkerButton = $Console/SpawnButton
@onready var _lever: AutopilotLever = $Console/AutopilotLever
@onready var _board: StockBoard = $Console/StockBoard
@onready var _day_label: Label3D = $Console/DayPlaque/Label
@onready var _raid_label: Label3D = $Console/DayPlaque/RaidStatus
@onready var _tax_pot: TaxPot = $Console/TaxPot
@onready var _tools_button: ToolsIssueButton = $Console/ToolsIssueButton
@onready var _withdraw_plank: HubWithdrawButton = $Console/WithdrawPlank
@onready var _withdraw_ingot: HubWithdrawButton = $Console/WithdrawIngot

var _footprint: WorkerFootprint


func _ready() -> void:
	_footprint = WorkerFootprint.new(self, _console_shape)


func bind(economy: HubEconomy, spawn_worker: Callable) -> void:
	_chute.bind(economy)
	_button.bind(spawn_worker)
	_lever.bind(economy)
	_board.bind(economy)
	_tax_pot.bind(economy)
	_tools_button.bind(economy)
	_withdraw_plank.bind(economy)
	_withdraw_ingot.bind(economy)


func show_day(day: int) -> void:
	_day_label.text = "Day %d" % day


func show_raid_status(warning: bool, repelled: bool, remaining: int) -> void:
	if warning:
		_raid_label.text = "Raid incoming!"
	elif remaining > 0:
		_raid_label.text = "Raid underway · Bandits left %d" % remaining
	elif repelled:
		_raid_label.text = "Raid repelled"
	else:
		_raid_label.text = ""
	_day_label.position.x = 0.0 if _raid_label.text.is_empty() else -1.25


func delivery_position() -> Vector3:
	return _delivery_point.global_position


## World XZ area kept free of buildings: console, posts, spawn pad, delivery
## point, the build board, and the training dummy beside the hall.
func keep_out_rect() -> Rect2:
	var origin: Vector2 = Vector2(global_position.x, global_position.z)
	return Rect2(origin + Vector2(-6.0, -1.8), Vector2(12.4, 6.0))


func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _footprint.around(from, to)

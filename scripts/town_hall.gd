class_name TownHall
extends Node3D
## Connects the console to the economy and supplies waypoints around its footprint.
##
## The console stands out front on its own. The hall building sits behind it
## across a small forecourt, where the army forms up when defending the centre.

@onready var worker_spawn: Marker3D = $WorkerSpawn
@onready var leader_respawn: Marker3D = $LeaderRespawn
@onready var _console_shape: CollisionShape3D = $Console/Collision
@onready var _building_shape: CollisionShape3D = $BuildingFootprint
@onready var building: StaticBody3D = $Building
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

## Half extents (x, z) of `building_rect()`: plinth, front step and the props.
const BUILDING_HALF_SIZE: Vector2 = Vector2(4.5, 3.1)

var _footprint: WorkerFootprint
var _building_footprint: WorkerFootprint


func _ready() -> void:
	_footprint = WorkerFootprint.new(self, _console_shape)
	_building_footprint = WorkerFootprint.new(self, _building_shape)


func bind(town: Town, spawn_worker: Callable) -> void:
	var economy: HubEconomy = town.sim
	_chute.bind(economy)
	_button.bind(spawn_worker)
	_lever.bind(economy)
	_board.bind(economy)
	town.building_finished.connect(_board.on_building_finished)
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


## World XZ area kept free of buildings: the forecourt, console, spawn pad,
## delivery point, the build board, and the training dummy beside the console.
## The hall building itself is `building_rect()`.
func keep_out_rect() -> Rect2:
	var origin: Vector2 = Vector2(global_position.x, global_position.z)
	return Rect2(origin + Vector2(-6.0, -2.6), Vector2(12.4, 6.8))


## World XZ area of the hall building with its step, firewood and barrels.
func building_rect() -> Rect2:
	var centre: Vector3 = building.global_position
	return Rect2(centre.x - BUILDING_HALF_SIZE.x, centre.z - BUILDING_HALF_SIZE.y, BUILDING_HALF_SIZE.x * 2.0, BUILDING_HALF_SIZE.y * 2.0)


## Routes around the console first, then takes each leg around the building.
## The forecourt between them stays walkable.
func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	var stops: Array[Vector3] = [from]
	stops.append_array(_footprint.around(from, to))
	stops.append(to)
	var route: Array[Vector3] = []
	for index: int in stops.size() - 1:
		if index > 0:
			route.append(stops[index])
		route.append_array(_building_footprint.around(stops[index], stops[index + 1]))
	return route

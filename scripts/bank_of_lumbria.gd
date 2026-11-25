class_name BankOfLumbria
extends Node3D
## Neutral landmark at Main/BankPlaza. Its road and placement belong to the map.

const MAP_CENTRE: Vector3 = Vector3(0.0, 2.2, 60.0)
const OPENING_DAY: int = 2

@onready var counter: BankControl = $Counter
@onready var price_board_label: Label3D = $PriceBoard/Prices

@onready var _status: Label3D = $StatusSign/Label
@onready var _shutter: Node3D = $TellerShutter
@onready var _door: Node3D = $Door
@onready var _door_blocker: CollisionShape3D = $Door/Collision
@onready var _door_control: BankControl = $DoorControl

var _open: bool = false


func is_open() -> bool:
	return _open


func show_day(day: int) -> void:
	var opens: bool = day >= OPENING_DAY
	if opens == _open:
		return
	_open = opens
	_shutter.visible = not _open
	_door.visible = not _open
	_door_blocker.set_deferred("disabled", _open)
	_door_control.set_deferred("collision_layer", 0 if _open else CarryItem.LAYER)
	_status.text = "OPEN" if _open else "CLOSED · OPENS DAY %d" % OPENING_DAY
	_status.modulate = Color(0.66, 1.0, 0.76) if _open else Color(1.0, 0.76, 0.5)
	price_board_label.text = "Planks   —\nSlabs     —" if _open else "Opens on day %d" % OPENING_DAY

class_name DropOff
extends StaticBody3D
## A log pad whose stack follows the town's wood stock.

const CUT_LOG: PackedScene = preload("res://scenes/props/cut_log.tscn")
## The pad shows four layers of three logs. Stock and the HUD can grow past this cap.
const LOGS_PER_LAYER: int = 3
const MAX_VISIBLE_LOGS: int = 12

## How close a worker must stand to deposit.
@export var reach: float = 0.9

@onready var stack: Node3D = $Stack

var _stock: TownStock


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(stock: TownStock) -> void:
	if _stock != null:
		_stock.wood_changed.disconnect(_show_stock)
	_stock = stock
	_stock.wood_changed.connect(_show_stock)
	_show_stock(_stock.wood)


## A carrying actor always delivers here; an empty-handed one takes a log
## when the pile has stock. Stock is the single source of truth both the
## player and the lumberjack's deposits go through.
func can_interact(actor: Node) -> bool:
	if _is_carrying(actor):
		return true
	return _stock != null and _stock.wood > 0 and _actor_can_carry(actor)


func prompt_text(actor: Node) -> String:
	return "[E] Deliver log" if _is_carrying(actor) else "[E] Take log"


func interact(actor: Node) -> void:
	if _is_carrying(actor):
		if actor.has_method("drop_log"):
			var amount: int = int(actor.call("drop_log"))
			if amount > 0 and _stock != null:
				_stock.add_wood(amount)
		return
	if _stock == null or not actor.has_method("pick_up_log"):
		return
	if _stock.try_take_wood(1) > 0:
		actor.call("pick_up_log")


func interact_position() -> Vector3:
	return global_position


static func _is_carrying(actor: Node) -> bool:
	return actor.has_method("is_carrying") and bool(actor.call("is_carrying"))


static func _actor_can_carry(actor: Node) -> bool:
	return not actor.has_method("can_carry_more") or bool(actor.call("can_carry_more"))


func _show_stock(total: int) -> void:
	var visible_logs: int = clampi(total, 0, MAX_VISIBLE_LOGS)
	while stack.get_child_count() > visible_logs:
		var log_view: Node = stack.get_child(-1)
		stack.remove_child(log_view)
		log_view.queue_free()
	for index: int in range(stack.get_child_count(), visible_logs):
		var log_view: Node3D = CUT_LOG.instantiate() as Node3D
		var layer: int = floori(float(index) / LOGS_PER_LAYER)
		var column: int = index % LOGS_PER_LAYER
		var offset: float = (column - 1) * 0.25
		var height: float = 0.235 + layer * 0.22
		if layer % 2 == 0:
			log_view.position = Vector3(0.0, height, offset)
		else:
			log_view.position = Vector3(offset, height, 0.0)
			log_view.rotation.y = PI * 0.5
		stack.add_child(log_view)

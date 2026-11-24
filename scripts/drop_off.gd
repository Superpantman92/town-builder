class_name DropOff
extends StaticBody3D
## A staging pad whose stack follows the economy's pile wood.

const CUT_LOG: PackedScene = preload("res://scenes/props/cut_log.tscn")
## The pad shows four layers of three logs. Pile wood can grow past this cap.
const LOGS_PER_LAYER: int = 3
const MAX_VISIBLE_LOGS: int = 12

## How close a worker must stand to deposit.
@export var reach: float = 0.9

@onready var stack: Node3D = $Stack

var _economy: HubEconomy


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(economy: HubEconomy) -> void:
	if _economy != null:
		_economy.pile_wood_changed.disconnect(_show_stock)
	_economy = economy
	_economy.pile_wood_changed.connect(_show_stock)
	_show_stock(_economy.pile_wood)


func can_interact(actor: Node) -> bool:
	if _economy == null:
		return false
	if _is_carrying(actor):
		return actor.has_method("drop_log")
	return _economy.pile_wood > 0 and actor.has_method("pick_up_log") and _actor_can_carry(actor)


func prompt_text(actor: Node) -> String:
	return "[E] Deliver log" if _is_carrying(actor) else "[E] Take log"


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	if _is_carrying(actor):
		_economy.add_pile_wood(int(actor.call("drop_log")))
	elif _economy.try_take_pile_wood(1) > 0:
		actor.call("pick_up_log")


func interact_position() -> Vector3:
	return global_position


## Wood only: a stone chunk in hand must not be mistaken for a log delivery.
static func _is_carrying(actor: Node) -> bool:
	return "carried_wood" in actor and int(actor.get("carried_wood")) > 0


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

class_name CaravanControl
extends StaticBody3D

enum Role { LOAD, CLEAR, SEND }

@export var role: Role
@export var good: StringName

@onready var _board: CaravanBoard = get_parent() as CaravanBoard


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func can_interact(actor: Node) -> bool:
	return actor is Player and _board.is_available()


func prompt_text(actor: Node) -> String:
	if not can_interact(actor):
		return ""
	match role:
		Role.LOAD:
			var problem: String = _board.run.stage_problem(good)
			return "[Click / E] Add 1 %s" % BankOfLumbria.GOOD_NAMES[good] if problem.is_empty() else problem
		Role.CLEAR:
			return "[Click / E] Clear load" if _board.run.pending_units > 0 else "The cart load is empty"
		Role.SEND:
			var problem: String = _board.dispatch_problem()
			return "[Click / E] Send caravan" if problem.is_empty() else problem
	return ""


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	match role:
		Role.LOAD:
			_board.stage(good)
		Role.CLEAR:
			_board.clear_load()
		Role.SEND:
			_board.dispatch()

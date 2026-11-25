class_name BlacksmithControl
extends StaticBody3D
## One of the three camera-ray targets on the blacksmith.

enum Action { CRADLE, BELLOWS, ANVIL }

@export var action: Action = Action.CRADLE

var _blacksmith: Blacksmith


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func open(blacksmith: Blacksmith) -> void:
	_blacksmith = blacksmith
	collision_layer = CarryItem.LAYER


func can_interact(actor: Node) -> bool:
	return _blacksmith != null and actor is Player


func prompt_text(actor: Node) -> String:
	if not can_interact(actor):
		return ""
	var player: Player = actor as Player
	if action == Action.CRADLE:
		return _blacksmith.load_prompt(player)
	if player.is_carrying():
		return "Free your hands to work the forge"
	return _blacksmith.bellows_prompt() if action == Action.BELLOWS else _blacksmith.anvil_prompt()


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	var player: Player = actor as Player
	if action == Action.CRADLE:
		_blacksmith.load_material(player)
	elif not player.is_carrying():
		if action == Action.BELLOWS:
			_blacksmith.pump_bellows()
		elif _blacksmith.hammer():
			player.play_mining_strike()

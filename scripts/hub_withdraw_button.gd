class_name HubWithdrawButton
extends StaticBody3D
## Returns one hub item to an empty-handed leader for a physical recipe.

enum Kind { PLANK, INGOT }

@export var kind: Kind = Kind.PLANK

var _economy: HubEconomy


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(economy: HubEconomy) -> void:
	_economy = economy


func can_interact(actor: Node) -> bool:
	# Other targets stay available while carrying, especially the chute.
	return is_visible_in_tree() and _economy != null and actor is Player and CarryItem.can_pick_up(actor)


func prompt_text(_actor: Node) -> String:
	var item: String = "plank" if kind == Kind.PLANK else "ingot"
	var stock: int = _economy.hub_planks if kind == Kind.PLANK else _economy.hub_iron
	return "[Click / E] Withdraw %s" % item if stock > 0 else "Withdraw %s (none stored)" % item


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	var player: Player = actor as Player
	if kind == Kind.PLANK:
		if _economy.try_withdraw_plank():
			player.pick_up_plank()
	elif _economy.try_withdraw_ingot():
		player.pick_up_ingot()

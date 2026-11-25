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
	return _economy != null and actor is Player and CarryItem.can_pick_up(actor)


func prompt_text(_actor: Node) -> String:
	if kind == Kind.PLANK:
		return "[Click / E] Withdraw plank" if _economy.hub_planks > 0 else "No spendable planks"
	return "[Click / E] Withdraw ingot" if _economy.hub_iron > 0 else "No spendable iron ingots"


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	var player: Player = actor as Player
	if kind == Kind.PLANK:
		if _economy.try_withdraw_plank():
			player.pick_up_plank()
	elif _economy.try_withdraw_ingot():
		player.pick_up_ingot()

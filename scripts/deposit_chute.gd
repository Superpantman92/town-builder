class_name DepositChute
extends StaticBody3D
## The hall's deposit chute. Only processed goods become spendable here: sawn
## planks and cut slabs. Raw logs must go to the lumber yard and raw stone to
## the masonhouse (#49).

const PLANK_PROMPT: String = "[Click / E] Deposit plank"
const SLAB_PROMPT: String = "[Click / E] Deposit slab"
const LOG_PROMPT: String = "Logs must be sawn into planks at the lumber yard"
const STONE_PROMPT: String = "Raw stone must be cut into slabs at the masonhouse"

@onready var _thunk: AudioStreamPlayer3D = $Thunk
@onready var _dust: CPUParticles3D = $DepositDust

var _economy: HubEconomy


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(economy: HubEconomy) -> void:
	_economy = economy


## Stays targeted with any load so a click explains a refusal instead of
## dropping the log or stone at the player's feet.
func can_interact(actor: Node) -> bool:
	return _economy != null and actor is Player and (actor as Player).is_carrying()


func accepts(actor: Node) -> bool:
	return actor is Player and ((actor as Player).carried_planks > 0 or (actor as Player).carried_slabs > 0)


func prompt_text(actor: Node) -> String:
	if accepts(actor):
		return SLAB_PROMPT if (actor as Player).carried_slabs > 0 else PLANK_PROMPT
	if actor is Player and (actor as Player).carried_stone > 0:
		return STONE_PROMPT
	return LOG_PROMPT


func interact(actor: Node) -> void:
	if not can_interact(actor) or not accepts(actor):
		return
	var player: Player = actor as Player
	var delivered: int = 0
	if player.carried_slabs > 0:
		delivered = _economy.deposit_slabs_at_hub(player.drop_slab())
	else:
		delivered = _economy.deposit_planks_at_hub(player.drop_plank())
	if delivered > 0:
		_thunk.play()
		_dust.restart()
		_dust.emitting = true

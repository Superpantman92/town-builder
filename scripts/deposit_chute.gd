class_name DepositChute
extends StaticBody3D
## The hall's deposit chute. Only sawn planks become spendable here: raw logs
## must be processed at the lumber yard, and raw stone is not accepted.

const PLANK_PROMPT: String = "[Click / E] Deposit plank"
const LOG_PROMPT: String = "Logs must be sawn into planks at the lumber yard"
const STONE_PROMPT: String = "The chute takes planks only, not raw stone"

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
	return actor is Player and (actor as Player).carried_planks > 0


func prompt_text(actor: Node) -> String:
	if accepts(actor):
		return PLANK_PROMPT
	if actor is Player and (actor as Player).carried_stone > 0:
		return STONE_PROMPT
	return LOG_PROMPT


func interact(actor: Node) -> void:
	if not can_interact(actor) or not accepts(actor):
		return
	var player: Player = actor as Player
	if _economy.deposit_planks_at_hub(player.drop_plank()) > 0:
		_thunk.play()
		_dust.restart()
		_dust.emitting = true

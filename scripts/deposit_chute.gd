class_name DepositChute
extends StaticBody3D
## The hall's deposit chute accepts processed goods and gold pouches.

const LOG_PROMPT: String = "Logs must be sawn into planks at the lumber yard"
const STONE_PROMPT: String = "Raw stone must be cut into slabs at the masonhouse"
const ORE_PROMPT: String = "Iron ore must be smelted at the refinery"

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
	return actor is Player and (actor as Player).carried in [
		Player.Carried.PLANK, Player.Carried.SLAB, Player.Carried.INGOT,
		Player.Carried.TOOL, Player.Carried.WEAPON, Player.Carried.GOLD_POUCH,
	]


func prompt_text(actor: Node) -> String:
	if actor is Player:
		match (actor as Player).carried:
			Player.Carried.PLANK:
				return "[Click / E] Deposit plank"
			Player.Carried.SLAB:
				return "[Click / E] Deposit slab"
			Player.Carried.INGOT:
				return "[Click / E] Deposit ingot"
			Player.Carried.TOOL:
				return "[Click / E] Deposit tool"
			Player.Carried.WEAPON:
				return "[Click / E] Deposit %s crate" % WeaponType.label((actor as Player).weapon_kind)
			Player.Carried.GOLD_POUCH:
				return "[Click / E] Deposit gold pouch"
			Player.Carried.STONE:
				return STONE_PROMPT
			Player.Carried.IRON_ORE:
				return ORE_PROMPT
	return LOG_PROMPT


func interact(actor: Node) -> void:
	if not can_interact(actor) or not accepts(actor):
		return
	var player: Player = actor as Player
	var delivered: int = 0
	match player.carried:
		Player.Carried.PLANK:
			delivered = _economy.deposit_planks_at_hub(player.drop_plank())
		Player.Carried.SLAB:
			delivered = _economy.deposit_slabs_at_hub(player.drop_slab())
		Player.Carried.INGOT:
			delivered = _economy.deposit_iron_at_hub(player.drop_ingot())
		Player.Carried.TOOL:
			delivered = _economy.deposit_tools_at_hub(player.drop_tool())
		Player.Carried.WEAPON:
			delivered = _economy.deposit_weapons_at_hub(player.drop_weapon())
		Player.Carried.GOLD_POUCH:
			delivered = player.drop_gold_pouch() * GoldPouch.GOLD_VALUE
			_economy.add_gold(delivered)
	if delivered > 0:
		_thunk.play()
		_dust.restart()
		_dust.emitting = true

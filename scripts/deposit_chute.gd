class_name DepositChute
extends StaticBody3D

@onready var _thunk: AudioStreamPlayer3D = $Thunk
@onready var _dust: CPUParticles3D = $DepositDust

var _economy: HubEconomy


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(economy: HubEconomy) -> void:
	_economy = economy


func can_interact(actor: Node) -> bool:
	return _economy != null and actor is Player and (actor as Player).is_carrying()


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Deposit logs"


func interact(actor: Node) -> void:
	if can_interact(actor):
		var player: Player = actor as Player
		if _economy.deposit_at_hub(player.drop_log()) > 0:
			_thunk.play()
			_dust.restart()
			_dust.emitting = true

class_name OreHopper
extends StaticBody3D
## Accepts the leader's ore when the furnace is idle.

@onready var _load: Node3D = $Load
@onready var _readout: Label3D = $Readout
@onready var _reject: AudioStreamPlayer3D = $RejectSound

var _smelter: RefinerySmelter


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(smelter: RefinerySmelter) -> void:
	_smelter = smelter
	collision_layer = CarryItem.WORLD_LAYER
	_smelter.changed.connect(_refresh)
	_refresh()


func can_interact(actor: Node) -> bool:
	return _smelter != null and actor is Player and (actor as Player).is_carrying()


func prompt_text(actor: Node) -> String:
	if _smelter == null:
		return ""
	if not actor is Player or (actor as Player).carried != Player.Carried.IRON_ORE:
		return "Hopper takes iron ore"
	if _smelter.is_smelting():
		return "Hopper closed while smelting"
	return "[Click / E] Load iron ore"


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	var player: Player = actor as Player
	if player.carried != Player.Carried.IRON_ORE or _smelter.is_smelting():
		_reject.play()
	elif player.drop_iron_ore() == 1:
		_smelter.stage_ore()


func interact_position() -> Vector3:
	return _readout.global_position


func _refresh() -> void:
	_load.visible = _smelter.ore > 0
	_readout.text = "Ore %d" % _smelter.ore

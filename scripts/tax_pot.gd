class_name TaxPot
extends StaticBody3D

const EMPTY_LEVEL: float = 0.075
const FULL_LEVEL: float = 0.425

@onready var _mouth: Marker3D = $Mouth
@onready var _pile: Node3D = $CoinPile
@onready var _coin_bed: MeshInstance3D = $CoinPile/Bed
@onready var _coins: Array[Node] = $CoinPile/Coins.get_children()
@onready var _count: Label3D = $Count
@onready var _jingle: AudioStreamPlayer3D = $CoinJingle
@onready var _pop: CPUParticles3D = $CoinPop

var _economy: HubEconomy


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(economy: HubEconomy) -> void:
	_economy = economy
	economy.board_changed.connect(_show_snapshot)
	_show_snapshot(economy.board_snapshot())


func can_interact(_actor: Node) -> bool:
	return is_visible_in_tree() and _economy != null


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Collect taxes" if _economy != null and _economy.tax_pot > 0 else "Tax pot is empty"


func interact(actor: Node) -> void:
	if can_interact(actor) and _economy.collect_taxes() > 0:
		_jingle.play()
		_pop.restart()
		_pop.emitting = true


func interact_position() -> Vector3:
	return _mouth.global_position


func _show_snapshot(snapshot: HubStockSnapshot) -> void:
	var fill: float = clampf(float(snapshot.tax_pot) / maxi(_economy.tax_pot_cap, 1), 0.0, 1.0)
	_count.text = "Taxes %d" % snapshot.tax_pot
	_pile.visible = snapshot.tax_pot > 0
	_pile.position.y = lerpf(EMPTY_LEVEL, FULL_LEVEL, fill)
	var shown: int = ceili(fill * _coins.size())
	_coin_bed.visible = shown > 2
	for index: int in _coins.size():
		(_coins[index] as MeshInstance3D).visible = index < shown

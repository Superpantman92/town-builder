class_name StockBoard
extends StaticBody3D
## E highlights the physical readout. The display stays current through the sim signal.

const READOUT_COLOR: Color = Color(1.0, 0.9, 0.65)
const LOCKED_COLOR: Color = Color(0.68, 0.71, 0.69)
const GOLD_COLOR: Color = Color(1.0, 0.77, 0.32)

@onready var _totals: Label3D = $Totals
@onready var _iron: Label3D = $Iron
@onready var _gold: Label3D = $Gold
@onready var _food: Label3D = $Food
@onready var _autopilot: Label3D = $Autopilot
@onready var _needle: Node3D = $Dial/Needle

var _economy: HubEconomy
var _highlight: Tween


func _ready() -> void:
	add_to_group(Interactable.GROUP)


func bind(economy: HubEconomy) -> void:
	_economy = economy
	economy.board_changed.connect(_show_snapshot)
	_show_snapshot(economy.board_snapshot())


func can_interact(_actor: Node) -> bool:
	return _economy != null


func prompt_text(_actor: Node) -> String:
	return "[Click / E] Read stock board"


func interact(_actor: Node) -> void:
	if _highlight != null:
		_highlight.kill()
	_totals.modulate = Color.WHITE
	_highlight = create_tween()
	_highlight.tween_property(_totals, "modulate", READOUT_COLOR, 0.7)


func _show_snapshot(snapshot: HubStockSnapshot) -> void:
	_totals.text = "Wood %d    Workers %s\nLumberhouse: %d/%d" % [
		snapshot.wood, snapshot.worker_display, snapshot.pile_wood, snapshot.pile_capacity,
	]
	_iron.text = "Iron %d" % snapshot.iron.value
	_gold.text = "Gold %d" % snapshot.gold.value
	_gold.modulate = GOLD_COLOR if snapshot.gold.unlocked else LOCKED_COLOR
	_food.text = "Food %d" % snapshot.food.value
	_autopilot.text = "Autopilot %s" % ("ON" if snapshot.autopilot else "OFF")
	_needle.rotation_degrees.z = -48.0 if snapshot.autopilot else 48.0

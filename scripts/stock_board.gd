class_name StockBoard
extends StaticBody3D
## E highlights the physical readout. The display stays current through the sim signal.

const READOUT_COLOR: Color = Color(1.0, 0.9, 0.65)
const LOCKED_COLOR: Color = Color(0.68, 0.71, 0.69)
const GOLD_COLOR: Color = Color(1.0, 0.77, 0.32)
const IRON_COLOR: Color = Color(0.66, 0.87, 1.0)

@onready var _totals: Label3D = $Totals
@onready var _planks: Label3D = $Planks
@onready var _tools: Label3D = $Tools
@onready var _weapons: Label3D = $Weapons
@onready var _masonry: Label3D = $Masonry
@onready var _iron: Label3D = $Iron
@onready var _gold: Label3D = $Gold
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


## Worker roster, then the lumber yard's input and output racks.
static func totals_text(snapshot: HubStockSnapshot) -> String:
	return "Workers %s\nYard logs %d/%d    Plank rack %d/%d" % [
		snapshot.worker_display, snapshot.pile_wood, snapshot.pile_capacity,
		snapshot.yard_planks, snapshot.yard_output_capacity,
	]


## #49: spendable slabs, stonemasons (own cap), and the masonhouse's racks.
static func masonry_text(snapshot: HubStockSnapshot) -> String:
	return "Slabs %d    Masons %s    Mason stone %d/%d    Slab rack %d/%d" % [
		snapshot.slabs.value, snapshot.mason_display, snapshot.mason_input,
		snapshot.mason_input_capacity, snapshot.mason_output, snapshot.mason_output_capacity,
	]


func _show_snapshot(snapshot: HubStockSnapshot) -> void:
	_totals.text = StockBoard.totals_text(snapshot)
	_planks.text = "Planks %d" % snapshot.planks.value
	_planks.modulate = READOUT_COLOR if snapshot.planks.unlocked else LOCKED_COLOR
	_tools.text = "Tools %d" % snapshot.tools.value
	_tools.modulate = READOUT_COLOR if snapshot.tools.unlocked else LOCKED_COLOR
	_weapons.text = "Weapons %d   Swords %d   Bows %d" % [
		snapshot.weapons.value, snapshot.weapons.swords, snapshot.weapons.bows,
	]
	_weapons.modulate = READOUT_COLOR if snapshot.weapons.unlocked else LOCKED_COLOR
	_masonry.text = StockBoard.masonry_text(snapshot)
	_masonry.modulate = READOUT_COLOR if snapshot.slabs.unlocked else LOCKED_COLOR
	_iron.text = "Iron %d" % snapshot.iron.value
	_iron.modulate = IRON_COLOR if snapshot.iron.unlocked else LOCKED_COLOR
	_gold.text = "Gold %d" % snapshot.gold.value
	_gold.modulate = GOLD_COLOR if snapshot.gold.unlocked else LOCKED_COLOR
	_autopilot.text = "Autopilot %s" % ("ON" if snapshot.autopilot else "OFF")
	_needle.rotation_degrees.z = -48.0 if snapshot.autopilot else 48.0

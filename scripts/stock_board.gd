class_name StockBoard
extends StaticBody3D
## E highlights the physical readout. The display stays current through the sim signal.

const READOUT_COLOR: Color = Color(1.0, 0.9, 0.65)

@onready var _totals: Label3D = $Totals
@onready var _locked: Label3D = $Locked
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
	return "[E] Read stock board"


func interact(_actor: Node) -> void:
	if _highlight != null:
		_highlight.kill()
	_totals.modulate = Color.WHITE
	_highlight = create_tween()
	_highlight.tween_property(_totals, "modulate", READOUT_COLOR, 0.7)


func _show_snapshot(snapshot: HubStockSnapshot) -> void:
	_totals.text = "Wood %d    Workers %s" % [snapshot.wood, snapshot.worker_display]
	_locked.text = "Iron %d   Gold %d   Food %d  ·  Locked" % [
		snapshot.iron.value, snapshot.gold.value, snapshot.food.value,
	]
	_autopilot.text = "Autopilot %s" % ("ON" if snapshot.autopilot else "OFF")
	_needle.rotation_degrees.z = -48.0 if snapshot.autopilot else 48.0

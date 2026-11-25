class_name Blacksmith
extends StaticBody3D
## Works one batch at a time. The cradle only consumes carried items. A late
## tap rearms the rhythm, and a cold or early tap leaves the work in place.

const WEAPON_CRATE: PackedScene = preload("res://scenes/props/weapon_crate.tscn")
const BOW_PLANKS: int = 2
const METER_LEFT: float = 0.03
const METER_WIDTH: float = 0.95

enum Beat { COLD, EARLY, OPEN, MISSED }

@export_range(0.1, 1.0, 0.01) var heat_per_pump: float = 0.68
@export_range(0.01, 0.2, 0.005) var heat_loss_per_second: float = 0.035
@export_range(0.1, 0.9, 0.01) var working_heat: float = 0.42
@export_range(1, 8, 1) var strikes_per_weapon: int = 3
@export_range(0.1, 0.8, 0.01, "suffix:s") var beat_open_seconds: float = 0.34
@export_range(0.9, 4.0, 0.05, "suffix:s") var beat_close_seconds: float = 1.65

@onready var cradle: BlacksmithControl = $Cradle
@onready var bellows: BlacksmithControl = $Bellows
@onready var anvil: BlacksmithControl = $Anvil
@onready var output: Marker3D = $Output
@onready var blacksmith_worker_slot: Marker3D = $BlacksmithWorkerSlot
@onready var _bellows_bag: Node3D = $Bellows/Bag
@onready var _hammer: Node3D = $Anvil/Hammer
@onready var _embers: Node3D = $Forge/Embers
@onready var _ingot: Node3D = $Cradle/Ingot
@onready var _plank: Node3D = $Cradle/Plank
@onready var _second_plank: Node3D = $Cradle/SecondPlank
@onready var _work_readout: Label3D = $Readout/Work
@onready var _heat_readout: Label3D = $Readout/Heat
@onready var _beat_readout: Label3D = $Readout/Beat
@onready var _heat_meter: MeshInstance3D = $Readout/HeatFill
@onready var _beat_meter: MeshInstance3D = $Readout/BeatFill
@onready var _pump_sound: AudioStreamPlayer3D = $Bellows/Whoosh

var _footprint: WorkerFootprint
var _opened: bool = false
var _recipe: WeaponType.Kind = WeaponType.Kind.NONE
var _planks: int = 0
var _heat: float = 0.0
var _strikes: int = 0
## Negative until a strike opens a timed beat, or after a missed beat is reset.
var _since_strike: float = -1.0
var _finished_crate: WeaponCrate
var _pump: Tween
var _swing: Tween


func _ready() -> void:
	_footprint = WorkerFootprint.new(self, $Footprint)
	set_process(false)
	_refresh()


func open() -> void:
	_opened = true
	cradle.open(self)
	bellows.open(self)
	anvil.open(self)


func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _footprint.around(from, to)


func load_prompt(player: Player) -> String:
	if _finished_crate != null:
		return "Pick up the %s crate from the rack" % WeaponType.label(_finished_crate.kind)
	if _ready_to_work():
		return "Forge busy shaping a %s" % WeaponType.label(_recipe)
	if player.carried == Player.Carried.PLANK:
		return "[Click / E] Load plank (%d/%d)" % [_planks, BOW_PLANKS]
	if _recipe == WeaponType.Kind.BOW:
		return "Bow needs %d more plank" % (BOW_PLANKS - _planks)
	if player.carried == Player.Carried.INGOT:
		return "[Click / E] Load iron ingot for sword"
	return "Forge needs 1 iron ingot for a sword or 2 planks for a bow"


func load_material(player: Player) -> bool:
	if not _opened or _finished_crate != null or _ready_to_work():
		return false
	if player.drop_plank() == 1:
		_recipe = WeaponType.Kind.BOW
		_planks += 1
	elif _recipe == WeaponType.Kind.NONE and player.drop_ingot() == 1:
		_recipe = WeaponType.Kind.SWORD
	else:
		return false
	set_process(_ready_to_work())
	_refresh()
	return true


func bellows_prompt() -> String:
	return "[Click / E] Pump bellows" if _ready_to_work() else _waiting_prompt()


func anvil_prompt() -> String:
	if not _ready_to_work():
		return _waiting_prompt()
	var progress: String = "%d/%d" % [_strikes, strikes_per_weapon]
	match _beat():
		Beat.COLD:
			return "Pump the bellows (%s strikes)" % progress
		Beat.EARLY:
			return "Wait for the beat (%s strikes)" % progress
		Beat.MISSED:
			return "[Click / E] Reset missed beat (%s strikes)" % progress
	return "[Click / E] Hammer now (%s strikes)" % progress


func pump_bellows() -> bool:
	if not _opened or not _ready_to_work():
		return false
	_heat = minf(_heat + heat_per_pump, 1.0)
	if _pump != null:
		_pump.kill()
	_pump = create_tween()
	_pump.tween_property(_bellows_bag, "scale:y", 0.46, 0.10)
	_pump.tween_property(_bellows_bag, "scale:y", 1.0, 0.22)
	_pump_sound.play()
	_refresh()
	return true


func hammer() -> bool:
	if not _opened or not _ready_to_work():
		return false
	var beat: Beat = _beat()
	if beat == Beat.MISSED:
		_since_strike = -1.0
		_refresh()
	if beat != Beat.OPEN:
		return false
	_since_strike = 0.0
	_strikes += 1
	if _swing != null:
		_swing.kill()
	_swing = create_tween()
	_swing.tween_property(_hammer, "rotation:z", 1.70, 0.08)
	_swing.tween_property(_hammer, "rotation:z", 0.0, 0.18)
	if _strikes == strikes_per_weapon:
		_finish_weapon()
	_refresh()
	return true


func _process(delta: float) -> void:
	advance(delta)


## Kept as an explicit clock so rhythm and cooling can be driven in tests.
func advance(delta: float) -> void:
	if not _ready_to_work() or delta <= 0.0:
		return
	_heat = maxf(_heat - heat_loss_per_second * delta, 0.0)
	if _since_strike >= 0.0:
		_since_strike += delta
	_refresh()


func _ready_to_work() -> bool:
	return _recipe == WeaponType.Kind.SWORD or _planks == BOW_PLANKS


func _beat() -> Beat:
	if _heat < working_heat:
		return Beat.COLD
	if _since_strike < 0.0:
		return Beat.OPEN
	if _since_strike < beat_open_seconds:
		return Beat.EARLY
	if _since_strike > beat_close_seconds:
		return Beat.MISSED
	return Beat.OPEN


func _waiting_prompt() -> String:
	if _finished_crate != null:
		return "Pick up the weapon crate from the rack"
	if _recipe == WeaponType.Kind.BOW:
		return "Bow needs 1 more plank"
	return "Load the forge cradle first"


func _finish_weapon() -> void:
	set_process(false)
	_finished_crate = WEAPON_CRATE.instantiate() as WeaponCrate
	_finished_crate.kind = _recipe
	_finished_crate.picked_up.connect(_on_crate_picked_up)
	output.add_child(_finished_crate)
	var model: Node3D = _finished_crate.get_node("Model") as Node3D
	model.position.y = 0.22
	var landing: Tween = _finished_crate.create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	landing.tween_property(model, "position:y", 0.0, 0.27)
	_recipe = WeaponType.Kind.NONE
	_planks = 0
	_heat = 0.0
	_strikes = 0
	_since_strike = -1.0


func _on_crate_picked_up() -> void:
	_finished_crate = null
	_refresh()


func _refresh() -> void:
	_ingot.visible = _recipe == WeaponType.Kind.SWORD
	_plank.visible = _planks > 0
	_second_plank.visible = _planks == BOW_PLANKS
	_embers.scale = Vector3.ONE * lerpf(0.24, 1.0, _heat)
	_heat_readout.text = "Heat %d%%" % roundi(_heat * 100.0)
	_set_meter(_heat_meter, _heat)
	var beat_fill: float = 0.0
	_beat_readout.text = ""
	if _ready_to_work():
		_work_readout.text = "%s  %d/%d" % [
			WeaponType.label(_recipe).capitalize(), _strikes, strikes_per_weapon,
		]
		match _beat():
			Beat.COLD:
				_beat_readout.text = "Too cold"
			Beat.EARLY:
				_beat_readout.text = "Wait"
			Beat.OPEN:
				_beat_readout.text = "Hammer now"
				beat_fill = clampf((beat_close_seconds - _since_strike) / (beat_close_seconds - beat_open_seconds), 0.0, 1.0)
			Beat.MISSED:
				_beat_readout.text = "Beat missed"
	elif _finished_crate != null:
		_work_readout.text = "%s crate ready" % WeaponType.label(_finished_crate.kind).capitalize()
	elif _planks > 0:
		_work_readout.text = "Bow  %d/%d planks" % [_planks, BOW_PLANKS]
	else:
		_work_readout.text = "1 ingot or 2 planks"
	_set_meter(_beat_meter, beat_fill)


func _set_meter(bar: MeshInstance3D, fraction: float) -> void:
	bar.visible = fraction > 0.0
	bar.scale.x = maxf(fraction * METER_WIDTH, 0.001)
	bar.position.x = METER_LEFT + bar.scale.x * 0.5

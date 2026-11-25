class_name ArtisanBench
extends StaticBody3D
## Stage one physical item at a time. Work each batch by hand, then clear the
## output tray before loading another. The lumber yard supplies all planks.

const TOOL_SCENE: PackedScene = preload("res://scenes/props/tool_pickup.tscn")
const PLANK_PREVIEW_LIMIT: int = 5

@export_range(1, 12, 1, "or_greater") var planks_per_tool: int = 2
@export_range(1, 8, 1, "or_greater") var ingots_per_tool: int = 1
@export_range(1, 8, 1, "or_greater") var strokes_per_tool: int = 3

@onready var output: Marker3D = $Output
@onready var _plank_stack: Node3D = $Planks
@onready var _ingot: Node3D = $Ingot
@onready var _saw: Node3D = $Saw
@onready var _readout: Label3D = $Readout
@onready var _stroke_sound: AudioStreamPlayer3D = $Stroke

var _planks: int = 0
var _ingots: int = 0
var _strokes: int = 0
var _finished_tool: ToolPickup
var _press: Tween


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	_refresh()


func open() -> void:
	collision_layer = CarryItem.LAYER


func can_interact(actor: Node) -> bool:
	return collision_layer != 0 and actor is Player


func prompt_text(actor: Node) -> String:
	var player: Player = actor as Player
	if is_instance_valid(_finished_tool) and not _finished_tool.is_queued_for_deletion():
		return "Pick up the tool from the tray"
	match player.carried:
		Player.Carried.PLANK:
			return "[Click / E] Place plank" if _planks < planks_per_tool else "Planks already loaded"
		Player.Carried.INGOT:
			return "[Click / E] Place ingot" if _ingots < ingots_per_tool else "Ingots already loaded"
		Player.Carried.NONE:
			if _inputs_ready():
				return "[Click / E] Work the saw (%d/%d)" % [_strokes, strokes_per_tool]
	return "Tool bench needs planks and iron ingots (%d/%d planks, %d/%d ingots)" % [
		_planks, planks_per_tool, _ingots, ingots_per_tool,
	]


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	if is_instance_valid(_finished_tool) and not _finished_tool.is_queued_for_deletion():
		return
	var player: Player = actor as Player
	match player.carried:
		Player.Carried.PLANK:
			if _planks < planks_per_tool:
				_planks += player.drop_plank()
		Player.Carried.INGOT:
			if _ingots < ingots_per_tool:
				_ingots += player.drop_ingot()
		Player.Carried.NONE:
			if _inputs_ready():
				_work_stroke()
	_refresh()


func _inputs_ready() -> bool:
	return _planks == planks_per_tool and _ingots == ingots_per_tool


func _work_stroke() -> void:
	_strokes += 1
	if _press != null:
		_press.kill()
	_saw.position.x = 0.0
	_press = create_tween()
	_press.tween_property(_saw, "position:x", 0.36, 0.09)
	_press.tween_property(_saw, "position:x", 0.0, 0.16)
	_stroke_sound.pitch_scale = 0.87 + float(_strokes) * 0.08
	_stroke_sound.play()
	if _strokes < strokes_per_tool:
		return
	_planks = 0
	_ingots = 0
	_strokes = 0
	_finished_tool = TOOL_SCENE.instantiate() as ToolPickup
	output.add_child(_finished_tool)
	var model: Node3D = _finished_tool.get_node("Model") as Node3D
	model.position.y = 0.25
	var landing: Tween = _finished_tool.create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	landing.tween_property(model, "position:y", 0.0, 0.3)
	_finished_tool.picked_up.connect(_refresh)


func _refresh() -> void:
	var visible_planks: int = mini(_planks, PLANK_PREVIEW_LIMIT)
	while _plank_stack.get_child_count() > visible_planks:
		_plank_stack.get_child(-1).free()
	for index: int in range(_plank_stack.get_child_count(), visible_planks):
		BuildPalette.block(_plank_stack, Vector3(0.0, index * 0.06, 0.0),
			Vector3(0.58, 0.055, 0.21), BuildPalette.FRESH_WOOD)
	_ingot.visible = _ingots > 0
	_readout.text = "%d/%d planks    %d/%d ingots" % [_planks, planks_per_tool, _ingots, ingots_per_tool]
	if _inputs_ready():
		_readout.text = "Strokes %d/%d" % [_strokes, strokes_per_tool]
	elif is_instance_valid(_finished_tool) and not _finished_tool.is_queued_for_deletion():
		_readout.text = "Tool ready"

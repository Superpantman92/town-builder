extends Node3D
## Neutral fort: a small square walled keep at a crossroads. The gate faces
## local +Z and swaps to ModelLibrary `wall_gate_broken` when a siege breaks
## it (Town.breach != ""), like a town's gatehouse.

const TownVisual := preload("res://scripts/world/town_visual.gd")
const HALF_WIDTH := 7.0
const WALL_HEIGHT := 3.2
const DOOR_HEIGHT := 2.8
const DOOR_WIDTH := 2.6

@export var display_name: String = "Fort"
## Fort site id (Game.forts key); set by MapBuilder.
@export var fort_id: String = ""

var label: SiteLabel
var _gate: Node3D
var _flag: MeshInstance3D


func _ready() -> void:
	for i: int in 4:
		var a: float = TAU * i / 4.0
		var n := Vector3(sin(a), 0, cos(a))
		if i == 0:
			_build_entrance()
		else:
			TownVisual.add_wall_span(self, n * HALF_WIDTH, a, Vector3(HALF_WIDTH * 2.0, WALL_HEIGHT, 1.0))
		var c: Vector3 = Vector3(sin(a + PI / 4.0), 0, cos(a + PI / 4.0)) * HALF_WIDTH * sqrt(2.0)
		TownVisual.add_wall_tower(self, c, a, Vector3(2.2, WALL_HEIGHT + 1.6, 2.2), 0.4)
	MeshKit.batch_wall_parts(self)
	MeshKit.box(self, Vector3(4.5, 6.0, 4.5), Vector3(0, 3.0, 0), Palette.STONE_DARK)
	MeshKit.box(self, Vector3(5.0, 0.6, 5.0), Vector3(0, 6.3, 0), Palette.STONE)
	_flag = MeshKit.banner(self, Vector3(0, 6.6, 0), Palette.NEUTRAL, 3.0)
	label = SiteLabel.new(display_name, 34, Color.WHITE, SiteLabel.Priority.FORT)
	label.position = Vector3(0, 11, 0)
	add_child(label)
	Game.walls_changed.connect(_on_walls_changed)
	Game.site_captured.connect(_on_site_captured)
	Settings.changed.connect(_refresh_palette)
	_refresh_palette()
	rebuild_gate()


func _on_site_captured(id: String, _owner: String) -> void:
	if id == fort_id:
		_refresh_palette()


func _refresh_palette() -> void:
	var site: Town = Game.site(fort_id)
	if site != null:
		_flag.material_override = MeshKit.material(Palette.lord(site.owner, site.color))


func _build_entrance() -> void:
	var span: float = HALF_WIDTH - DOOR_WIDTH / 2.0
	for side: int in [-1, 1]:
		var mid := Vector3(side * (HALF_WIDTH - span / 2.0), 0, HALF_WIDTH)
		TownVisual.add_wall_span(self, mid, 0, Vector3(span, WALL_HEIGHT, 1.0))
	var lintel: float = WALL_HEIGHT - DOOR_HEIGHT
	MeshKit.box(self, Vector3(DOOR_WIDTH, lintel, 1.0),
		Vector3(0, DOOR_HEIGHT + lintel / 2.0, HALF_WIDTH), Palette.STONE_DARK)


func _on_walls_changed(id: String) -> void:
	if id == fort_id:
		rebuild_gate()


func is_gate_broken() -> bool:
	var f: Town = Game.site(fort_id)
	return f != null and f.breach != ""


## Intact or broken gate in the +Z wall (ModelLibrary id with a primitive fallback).
func rebuild_gate() -> void:
	if _gate != null:
		remove_child(_gate)
		_gate.queue_free()
	_gate = TownVisual.make_gate(is_gate_broken(), DOOR_HEIGHT)
	_gate.position = Vector3(0, 0, HALF_WIDTH + 0.5)
	add_child(_gate)

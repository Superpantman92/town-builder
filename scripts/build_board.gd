class_name BuildBoard
extends Node3D
## The physical blueprint rack at the hall: one plaque per catalog recipe plus
## a Cancel plaque. Rebuilds itself when the catalog changes, so later
## buildings only need `town.catalog.register(recipe)`.

const ROW_STEP: float = 0.5
const COLUMN_STEP: float = 1.0

@onready var _controls: Node3D = $Controls

var _town: Town


func bind(town: Town) -> void:
	_town = town
	town.catalog.changed.connect(_rebuild)
	town.sim.materials_changed.connect(refresh)
	town.placer.placement_changed.connect(func(_active: bool) -> void: refresh())
	_rebuild()


func controls() -> Array[BuildBoardControl]:
	var result: Array[BuildBoardControl] = []
	for child: Node in _controls.get_children():
		if child is BuildBoardControl and not child.is_queued_for_deletion():
			result.append(child as BuildBoardControl)
	return result


func control_for(recipe_id: StringName) -> BuildBoardControl:
	for control: BuildBoardControl in controls():
		if control.recipe != null and control.recipe.id == recipe_id:
			return control
	return null


func cancel_control() -> BuildBoardControl:
	for control: BuildBoardControl in controls():
		if control.recipe == null:
			return control
	return null


func refresh() -> void:
	for control: BuildBoardControl in controls():
		control.refresh()


func _rebuild() -> void:
	for child: Node in _controls.get_children():
		child.free()
	var entries: Array[BuildingRecipe] = _town.catalog.recipes.duplicate()
	entries.append(null)
	for index: int in entries.size():
		var control: BuildBoardControl = BuildBoardControl.new(_town, entries[index])
		control.name = "Cancel" if entries[index] == null else String(entries[index].id).to_pascal_case()
		var column: int = index % 2
		control.position = Vector3((column - 0.5) * COLUMN_STEP, -floori(index / 2.0) * ROW_STEP, 0.0)
		_controls.add_child(control)

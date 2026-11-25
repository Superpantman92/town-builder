class_name BuildBoard
extends Node3D
## The physical blueprint rack at the hall: one plaque per catalog recipe plus
## a Cancel plaque. Rebuilds itself when the catalog changes, so later
## buildings only need `town.catalog.register(recipe)`.

const ROW_STEP: float = 0.72
const COLUMN_STEP: float = 1.82
const BOTTOM_RECIPE_ROW: float = 0.81
const CANCEL_HEIGHT: float = 0.24
const REACH_HEIGHT: float = 2.25

@onready var _controls: Node3D = $Controls

var _town: Town


func bind(town: Town) -> void:
	_town = town
	town.catalog.changed.connect(_rebuild)
	town.sim.materials_changed.connect(refresh)
	town.progress.stage_changed.connect(_apply_progress_locks.unbind(1))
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


func _apply_progress_locks() -> void:
	for control: BuildBoardControl in controls():
		if control.recipe != null:
			control.set_locked(_town.progress.recipe_lock_reason(control.recipe.id))


func _rebuild() -> void:
	var entries: Array[BuildingRecipe] = _town.catalog.recipes.duplicate()
	entries.append(null)
	var existing: Dictionary[StringName, BuildBoardControl] = {}
	var cancel: BuildBoardControl
	for control: BuildBoardControl in controls():
		if control.recipe == null:
			cancel = control
		else:
			existing[control.recipe.id] = control
	var row_count: int = maxi(1, ceili(_town.catalog.recipes.size() / 2.0))
	var top_row: float = BOTTOM_RECIPE_ROW + (row_count - 1) * ROW_STEP
	var board_top: float = top_row + 0.42
	var backboard: MeshInstance3D = $Backboard
	backboard.scale.y = board_top - 0.08
	backboard.position.y = (board_top + 0.08) * 0.5
	for post: MeshInstance3D in [$LeftPost, $RightPost]:
		post.scale.y = board_top + 0.1
		post.position.y = post.scale.y * 0.5
	$TitlePlank.position.y = board_top + 0.23
	$Title.position.y = $TitlePlank.position.y
	_controls.position.y = top_row
	for index: int in entries.size():
		var recipe: BuildingRecipe = entries[index]
		var id: StringName = recipe.id if recipe != null else &""
		var control: BuildBoardControl = existing.get(id) if recipe != null else cancel
		if control == null:
			control = BuildBoardControl.new(_town, recipe)
			control.name = String(id).to_pascal_case() if recipe != null else "Cancel"
			_controls.add_child(control, true)
			if recipe != null:
				control.set_locked(_town.progress.recipe_lock_reason(recipe.id))
		else:
			control.recipe = recipe
			control.refresh()
		_controls.move_child(control, index)
		if recipe == null:
			control.position = Vector3(0.0, CANCEL_HEIGHT - top_row, 0.0)
		else:
			var x: float = (index % 2 - 0.5) * COLUMN_STEP
			control.position = Vector3(x, -floori(index / 2.0) * ROW_STEP, 0.0)
		control.reach_offset = minf(0.0, REACH_HEIGHT - top_row - control.position.y)

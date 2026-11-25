class_name BuildBoardControl
extends StaticBody3D
## One chunky plaque on the build board: plan a recipe, or cancel placement.
## Clicking a board control always reaches it, even while a ghost is out.

const CONTROL_SIZE: Vector3 = Vector3(0.9, 0.42, 0.1)

## Null for the Cancel control.
var recipe: BuildingRecipe
var _town: Town
var _plate: MeshInstance3D
var _label: Label3D
var _press: Tween


func _init(town: Town, building_recipe: BuildingRecipe) -> void:
	_town = town
	recipe = building_recipe
	collision_layer = CarryItem.LAYER
	collision_mask = 0


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = CONTROL_SIZE
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)
	var color: Color = BuildPalette.CANCEL if recipe == null else BuildPalette.BLUEPRINT
	_plate = BuildPalette.block(self, Vector3.ZERO, CONTROL_SIZE, color)
	_label = BuildPalette.label(self, "", Vector3(0.0, 0.0, CONTROL_SIZE.z * 0.5 + 0.01), 30)
	refresh()


func is_build_control() -> bool:
	return true


func refresh() -> void:
	if _label == null:
		return
	if recipe == null:
		_label.text = "CANCEL"
		return
	var status: Town.BuildStatus = _town.build_status(recipe)
	var line: String = recipe.cost_text() if status == Town.BuildStatus.AVAILABLE \
		else Town.build_status_text(status)
	_label.text = "%s\n%s" % [recipe.display_name.to_upper(), line]
	_label.modulate = Color(1.0, 0.95, 0.8) if status == Town.BuildStatus.AVAILABLE else Color(0.7, 0.7, 0.7)


func can_interact(_actor: Node) -> bool:
	if recipe == null:
		return _town.placer.is_active()
	return true


func prompt_text(_actor: Node) -> String:
	if recipe == null:
		return "[Click / E] Cancel placement"
	var status: Town.BuildStatus = _town.build_status(recipe)
	if status != Town.BuildStatus.AVAILABLE:
		return "%s: %s" % [recipe.display_name, Town.build_status_text(status)]
	return "[Click / E] Plan %s (%s)" % [recipe.display_name, recipe.cost_text()]


func interact(_actor: Node) -> void:
	if recipe == null:
		_town.cancel_placement()
	else:
		_town.begin_placement(recipe)
	_wiggle()


func _wiggle() -> void:
	if not is_inside_tree():
		return
	if _press != null:
		_press.kill()
	_plate.position.z = 0.0
	_press = create_tween()
	_press.tween_property(_plate, "position:z", -0.05, 0.06)
	_press.tween_property(_plate, "position:z", 0.0, 0.15)

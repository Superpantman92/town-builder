class_name BuildBoardControl
extends StaticBody3D
## One plaque on the build board. Build controls stay targetable while a ghost is out.

const CONTROL_SIZE: Vector3 = Vector3(1.64, 0.65, 0.10)
const CANCEL_SIZE: Vector3 = Vector3(1.64, 0.38, 0.10)
const TEXT_WIDTH: float = CONTROL_SIZE.x - 0.12
const COST_GAP: float = 0.09
const COST_PIXEL_SIZE: float = 0.0041
const PLATE_COLOR: Color = Color(0.10, 0.23, 0.28)
const MET_COLOR: Color = Color(0.70, 1.0, 0.72)
const SHORT_COLOR: Color = Color(1.0, 0.72, 0.43)
const INACTIVE_COLOR: Color = Color(0.76, 0.80, 0.82)
const PLACING_COLOR: Color = Color(0.59, 0.89, 1.0)
const LOCKED_COLOR: Color = Color(0.91, 0.77, 1.0)

## Null for the Cancel control.
var recipe: BuildingRecipe
## Reach up from the board below plaques added above the first three rows.
var reach_offset: float = 0.0
var _town: Town
var _plate: MeshInstance3D
var _title: Label3D
var _costs: Array[Label3D] = []
var _badge: Label3D
var _press: Tween
var _locked_reason: String = ""


func _init(town: Town, building_recipe: BuildingRecipe) -> void:
	_town = town
	recipe = building_recipe
	collision_layer = CarryItem.LAYER
	collision_mask = 0


func _ready() -> void:
	add_to_group(Interactable.GROUP)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = CANCEL_SIZE if recipe == null else CONTROL_SIZE
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	add_child(collision)
	var color: Color = BuildPalette.CANCEL if recipe == null else PLATE_COLOR
	_plate = BuildPalette.block(self, Vector3.ZERO, shape.size, color)
	_title = _make_label("Title", 0.0 if recipe == null else 0.184, 37)
	if recipe != null:
		_costs = [_make_label("Cost", -0.039, 29), _make_label("SecondCost", -0.039, 29)]
		_badge = _make_label("Status", -0.224, 28)
	refresh()


func _make_label(label_name: String, y: float, size: int) -> Label3D:
	var label: Label3D = BuildPalette.label(self, "", Vector3(0.0, y, CONTROL_SIZE.z * 0.5 + 0.01), size)
	label.name = label_name
	label.font = ThemeDB.fallback_font
	label.outline_size = 2
	return label


func is_build_control() -> bool:
	return true


## An empty reason clears the lock. Locked plaques can be read, but cannot start a ghost.
func set_locked(reason: String) -> void:
	_locked_reason = reason.strip_edges()
	if recipe != null and not _locked_reason.is_empty() and _is_placing():
		_town.cancel_placement()
	refresh()


func refresh() -> void:
	if _title == null:
		return
	if recipe == null:
		_set_label(_title, "CANCEL", 0.0046)
		return
	_set_label(_title, recipe.display_name, 0.0046)
	if not _locked_reason.is_empty():
		for cost: Label3D in _costs:
			cost.hide()
		_show_badge("Locked · %s" % _locked_reason, LOCKED_COLOR)
		return
	if recipe.pays_with_logs():
		var delivered: int = _site_logs()
		_show_costs("Logs %d/%d at site" % [delivered, recipe.log_cost], _cost_color(delivered, recipe.log_cost))
	elif recipe.plank_cost > 0 and recipe.slab_cost > 0:
		_show_costs(
			"Planks %d/%d" % [_town.sim.hub_planks, recipe.plank_cost],
			_cost_color(_town.sim.hub_planks, recipe.plank_cost),
			"Slabs %d/%d" % [_town.sim.hub_slabs, recipe.slab_cost],
			_cost_color(_town.sim.hub_slabs, recipe.slab_cost),
		)
	elif recipe.plank_cost > 0:
		_show_costs("Planks %d/%d" % [_town.sim.hub_planks, recipe.plank_cost],
			_cost_color(_town.sim.hub_planks, recipe.plank_cost))
	elif recipe.slab_cost > 0:
		_show_costs("Slabs %d/%d" % [_town.sim.hub_slabs, recipe.slab_cost],
			_cost_color(_town.sim.hub_slabs, recipe.slab_cost))
	else:
		_show_costs("Free", MET_COLOR)
	_refresh_badge()


func _site_logs() -> int:
	for site: ConstructionSite in _town.sites:
		if site.record.recipe.id == recipe.id:
			return site.record.logs_delivered
	return recipe.log_cost if _town.built_count(recipe.id) >= recipe.max_count else 0


func _refresh_badge() -> void:
	if _is_placing():
		_show_badge("Placing…", PLACING_COLOR)
	else:
		match _town.build_status(recipe):
			Town.BuildStatus.AVAILABLE:
				_show_badge("Ready", MET_COLOR)
			Town.BuildStatus.CANNOT_AFFORD:
				_show_badge("Need materials", SHORT_COLOR)
			Town.BuildStatus.NOT_AVAILABLE:
				_show_badge("Not available", INACTIVE_COLOR)
			Town.BuildStatus.ALREADY_BUILT:
				var built: bool = _town.built_count(recipe.id) >= recipe.max_count
				_show_badge("Already built" if built else "Site underway", INACTIVE_COLOR)
			Town.BuildStatus.SITE_IN_PROGRESS:
				_show_badge("Finish current site", INACTIVE_COLOR)


func _show_badge(text: String, color: Color) -> void:
	_set_label(_badge, text, 0.0041)
	_badge.modulate = color


func _show_costs(first: String, first_color: Color, second: String = "", second_color: Color = Color.WHITE) -> void:
	var left: Label3D = _costs[0]
	var right: Label3D = _costs[1]
	left.show()
	_set_label(left, first, COST_PIXEL_SIZE)
	left.modulate = first_color
	right.visible = not second.is_empty()
	right.text = second
	left.position.x = 0.0
	if not right.visible:
		return
	right.modulate = second_color
	var left_width: float = _text_width(left)
	var right_width: float = _text_width(right)
	var pixel_size: float = minf(COST_PIXEL_SIZE, (TEXT_WIDTH - COST_GAP) / (left_width + right_width))
	left.pixel_size = pixel_size
	right.pixel_size = pixel_size
	left.position.x = -(right_width * pixel_size + COST_GAP) * 0.5
	right.position.x = (left_width * pixel_size + COST_GAP) * 0.5


func _set_label(label: Label3D, text: String, max_pixel_size: float) -> void:
	label.text = " ".join(text.split("\n", false))
	label.pixel_size = minf(max_pixel_size, TEXT_WIDTH / _text_width(label))


func _text_width(label: Label3D) -> float:
	return label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x \
		+ 2.0 * label.outline_size


func _cost_color(have: int, need: int) -> Color:
	return MET_COLOR if have >= need else SHORT_COLOR


func _is_placing() -> bool:
	return _town.placer.recipe != null and _town.placer.recipe.id == recipe.id


func can_interact(_actor: Node) -> bool:
	return recipe != null or _town.placer.is_active()


func interact_position() -> Vector3:
	return to_global(Vector3(0.0, reach_offset, 0.0))


func prompt_text(_actor: Node) -> String:
	if recipe == null:
		return "[Click / E] Cancel placement"
	if not _locked_reason.is_empty():
		return "%s: locked (%s)" % [recipe.display_name, _locked_reason]
	var status: Town.BuildStatus = _town.build_status(recipe)
	if status == Town.BuildStatus.CANNOT_AFFORD:
		var missing: PackedStringArray = []
		var planks: int = recipe.plank_cost - _town.sim.hub_planks
		var slabs: int = recipe.slab_cost - _town.sim.hub_slabs
		if planks > 0:
			missing.append("%d more %s" % [planks, "plank" if planks == 1 else "planks"])
		if slabs > 0:
			missing.append("%d more %s" % [slabs, "slab" if slabs == 1 else "slabs"])
		return "%s: need %s" % [recipe.display_name, " and ".join(missing)]
	if status != Town.BuildStatus.AVAILABLE:
		return "%s: %s" % [recipe.display_name, Town.build_status_text(status)]
	if _is_placing():
		return "%s: placing…" % recipe.display_name
	return "[Click / E] Plan %s (%s)" % [recipe.display_name, recipe.cost_text()]


func interact(_actor: Node) -> void:
	if recipe == null:
		_town.cancel_placement()
	elif _locked_reason.is_empty() and not _is_placing():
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

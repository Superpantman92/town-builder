class_name BuildPlacer
extends Node3D
## Placement mode: a translucent ghost of the chosen footprint that follows
## the leader's view. Click / E confirms (through `Player`), the board's Cancel
## control or the `cancel_build` input (right-click / Q) leaves without spending.

signal placement_changed(active: bool)

## How far ahead of the leader the ghost sits, beyond half the footprint depth.
@export var lead_distance: float = 2.2
@export var grid_step: float = 0.5

var recipe: BuildingRecipe
var ghost_position: Vector3
var ghost_yaw: float = 0.0
## Why the current pose is invalid, or "".
var problem: String = ""

var _town: Town
var _actor: Node3D
var _ghost: Node3D
var _slab: MeshInstance3D
var _label: Label3D
var _flash: float = 0.0


func bind(town: Town, actor: Node3D) -> void:
	_town = town
	_actor = actor


func is_active() -> bool:
	return recipe != null


func begin(building_recipe: BuildingRecipe) -> void:
	cancel_ghost()
	recipe = building_recipe
	_ghost = _build_ghost(recipe.footprint)
	add_child(_ghost)
	follow_actor()
	placement_changed.emit(true)


func cancel() -> void:
	if not is_active():
		return
	cancel_ghost()
	placement_changed.emit(false)


func cancel_ghost() -> void:
	recipe = null
	problem = ""
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null


func _physics_process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	if is_active():
		follow_actor()


## Puts the ghost ahead of the leader along the camera's view, front facing them.
func follow_actor() -> void:
	if _actor == null or not is_active():
		return
	var forward: Vector3 = -_actor.global_basis.z
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		forward = -camera.global_basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var yaw: float = snappedf(atan2(-forward.x, -forward.z), PI * 0.5)
	var depth: float = Town.footprint_rect(recipe, Vector3.ZERO, yaw).size.length() * 0.5
	var spot: Vector3 = _actor.global_position + forward * (depth + lead_distance)
	spot = Vector3(snappedf(spot.x, grid_step), _ground_height(), snappedf(spot.z, grid_step))
	set_pose(spot, yaw)


## Moves the ghost to an explicit pose and re-validates it.
func set_pose(centre: Vector3, yaw: float) -> void:
	ghost_position = centre
	ghost_yaw = snappedf(yaw, PI * 0.5)
	problem = _town.placement_problem(recipe, ghost_position, ghost_yaw) if _town != null else ""
	if _ghost != null:
		_ghost.global_position = ghost_position
		_ghost.rotation = Vector3(0.0, ghost_yaw, 0.0)
		var bad: bool = problem != "" or _flash > 0.0
		_slab.material_override = BuildPalette.material(BuildPalette.GHOST_BAD if bad else BuildPalette.GHOST_OK)
		_label.text = "%s\n%s" % [recipe.display_name, problem if problem != "" else "Click / E to place"]
		_label.modulate = Color(1.0, 0.55, 0.45) if bad else Color(0.8, 1.0, 0.8)


func is_valid() -> bool:
	return is_active() and problem == ""


## Tries to open a site at the ghost. Stays in placement mode on rejection.
func confirm(_actor_node: Node = null) -> Town.PlaceStatus:
	if not is_active() or _town == null:
		return Town.PlaceStatus.NOT_ALLOWED
	var status: Town.PlaceStatus = _town.try_place_building(recipe, ghost_position, ghost_yaw)
	if status == Town.PlaceStatus.PLACED:
		cancel_ghost()
		placement_changed.emit(false)
	else:
		_flash = 0.4
		set_pose(ghost_position, ghost_yaw)
	return status


func prompt_text() -> String:
	if not is_active():
		return ""
	if problem != "":
		return "Can't place: %s   [RMB / Q] Cancel" % problem
	return "[Click / E] Place %s   [RMB / Q] Cancel" % recipe.display_name


func _ground_height() -> float:
	if _town != null and _town.perimeter != null:
		return _town.perimeter.global_position.y
	return _actor.global_position.y


func _build_ghost(size: Vector2) -> Node3D:
	var ghost: Node3D = Node3D.new()
	ghost.name = "Ghost"
	_slab = BuildPalette.block(ghost, Vector3(0.0, 0.08, 0.0), Vector3(size.x, 0.12, size.y), BuildPalette.GHOST_OK)
	_slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var half: Vector2 = size * 0.5
	for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y),
			Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
		var pole: MeshInstance3D = BuildPalette.block(ghost, Vector3(corner.x, 0.8, corner.y),
			Vector3(0.1, 1.6, 0.1), BuildPalette.BLUEPRINT)
		pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# An arrow on the front (door / delivery) side.
	var arrow: MeshInstance3D = BuildPalette.block(ghost, Vector3(0.0, 0.2, half.y + 0.35),
		Vector3(0.5, 0.06, 0.5), BuildPalette.BLUEPRINT)
	arrow.rotation.y = PI * 0.25
	_label = BuildPalette.label(ghost, "", Vector3(0.0, 2.3, 0.0), 56)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	return ghost

class_name Town
extends Node3D
## Owns the hub economy and binds the town's trees, buildings, hall, and workers to it.
##
## Only the town centre exists at the start. Other buildings are planned on the
## hall's `BuildBoard`, placed with the `BuildPlacer` ghost, and raised at a
## `ConstructionSite`. A lumberhouse may be a child from the start (legacy
## scenes) or appear later in the session; until then workers have no drop-off.

## Spendable planks at the hub changed.
signal planks_changed(total: int)
## Fired when a finished building has been adopted and bound.
signal building_finished(building: Node3D)
signal construction_started(site: ConstructionSite)

const WORKER_SCENE: PackedScene = preload("res://scenes/peasant_worker.tscn")
const SITE_SCENE: PackedScene = preload("res://scenes/props/construction_site.tscn")
const BANDIT_SCENE: PackedScene = preload("res://scenes/bandit.tscn")

enum BuildStatus { AVAILABLE, NOT_AVAILABLE, ALREADY_BUILT, SITE_IN_PROGRESS, CANNOT_AFFORD, LOCKED }
enum PlaceStatus { PLACED, BLOCKED, NOT_ALLOWED }

## Clear space kept around a footprint so workers can walk all the way round.
const PATH_CLEARANCE: float = 1.0
## Half-width of the lane kept free between the hall and the gate.
const GATE_LANE_HALF_WIDTH: float = 2.6
const TREE_CLEARANCE: float = 1.4
const ROCK_CLEARANCE: float = 1.5
const RALLY_HALF_SIZE: Vector2 = Vector2(1.85, 1.55)

## Optional. When set, workers route through its gate instead of through the wall.
@export var perimeter: PerimeterWalls
## Optional. Workers pass through the town leader instead of getting stuck on them.
@export var leader: PhysicsBody3D
@export var hall: TownHall
@export var rally_point: Marker3D
@export var attack_flag: Marker3D
## How far inside the yard workers line up before walking out of the gate.
@export var gate_inside_depth: float = 1.0
## How far outside the gate workers walk before turning toward a tree.
@export var gate_outside_depth: float = 1.5
## Coins generated per worker per second.
@export_range(0.0, 1.0, 0.005, "or_greater") var tax_rate: float = HubEconomy.DEFAULT_TAX_RATE
@export_range(1, 100, 1, "or_greater") var tax_pot_cap: int = HubEconomy.DEFAULT_TAX_POT_CAP
## Raw logs the first lumber yard needs delivered to its site.
@export_range(1, 100, 1, "or_greater") var lumber_yard_log_cost: int = 10
## Spendable hub planks paid when a masonhouse site is placed (#49). No slabs.
@export_range(0, 100, 1, "or_greater") var masonhouse_plank_cost: int = BuildingRecipe.MASONHOUSE_PLANKS
## Spendable hub planks paid per stonemason hired at the masonhouse.
@export_range(0, 100, 1, "or_greater") var mason_plank_cost: int = HubEconomy.DEFAULT_SPAWN_MASON_PLANK_COST
@export_range(0, 100, 1, "or_greater") var refinery_plank_cost: int = BuildingRecipe.REFINERY_PLANKS
@export_range(0, 100, 1, "or_greater") var refinery_slab_cost: int = BuildingRecipe.REFINERY_SLABS
@export_range(0, 100, 1, "or_greater") var artisan_plank_cost: int = BuildingRecipe.ARTISAN_PLANKS
@export_range(0, 100, 1, "or_greater") var artisan_slab_cost: int = BuildingRecipe.ARTISAN_SLABS
@export_range(0, 100, 1, "or_greater") var blacksmith_plank_cost: int = BuildingRecipe.BLACKSMITH_PLANKS
@export_range(0, 100, 1, "or_greater") var blacksmith_slab_cost: int = BuildingRecipe.BLACKSMITH_SLABS
@export_range(0, 100, 1, "or_greater") var barracks_plank_cost: int = BuildingRecipe.BARRACKS_PLANKS
@export_range(0, 100, 1, "or_greater") var barracks_slab_cost: int = BuildingRecipe.BARRACKS_SLABS

var sim: HubEconomy = HubEconomy.new()
var progress: TownProgress = TownProgress.new()
var combat: CombatSim = CombatSim.new()
var army_routes: ArmyYardRoutes
var barracks: Barracks
var catalog: BuildingCatalog = BuildingCatalog.new()
var placer: BuildPlacer
var sites: Array[ConstructionSite] = []
var buildings: Array[Node3D] = []
var _worker_views: Array[PeasantWorker] = []
var _lumberhouse: Lumberhouse
var _masonhouse: Masonhouse
var _built: Dictionary[StringName, int] = {}
var _building_recipes: Dictionary[Node3D, BuildingRecipe] = {}
var _board: BuildBoard
var _strike_exclusions: Array[RID] = []
var _progress_clock: DayClock


func _ready() -> void:
	sim.tax_rate = tax_rate
	sim.tax_pot_cap = tax_pot_cap
	_update_tax_availability()
	progress.stage_changed.connect(_update_tax_availability.unbind(1))
	sim.hub_slabs_changed.connect(_update_progress.unbind(1))
	sim.hub_iron_changed.connect(_update_progress.unbind(1))
	sim.has_drop_off = false
	sim.spawn_mason_plank_cost = mason_plank_cost
	catalog.register(BuildingRecipe.lumber_yard(lumber_yard_log_cost))
	catalog.register(BuildingRecipe.masonhouse(
		load(BuildingRecipe.MASONHOUSE_SCENE_PATH) as PackedScene, masonhouse_plank_cost
	))
	catalog.register(BuildingRecipe.refinery(
		load(BuildingRecipe.REFINERY_SCENE_PATH) as PackedScene, refinery_plank_cost, refinery_slab_cost
	))
	catalog.register(BuildingRecipe.artisan(
		load(BuildingRecipe.ARTISAN_SCENE_PATH) as PackedScene, artisan_plank_cost, artisan_slab_cost
	))
	catalog.register(BuildingRecipe.blacksmith(
		load(BuildingRecipe.BLACKSMITH_SCENE_PATH) as PackedScene, blacksmith_plank_cost, blacksmith_slab_cost
	))
	catalog.register(BuildingRecipe.barracks(
		load(BuildingRecipe.BARRACKS_SCENE_PATH) as PackedScene, barracks_plank_cost, barracks_slab_cost
	))
	var gate_plane: Plane
	if perimeter != null:
		sim.set_yard(
			perimeter.is_inside_perimeter,
			perimeter.gate_point(-gate_inside_depth),
			perimeter.gate_point(gate_outside_depth)
		)
		gate_plane = Plane(perimeter.global_basis * perimeter.gate_outward, perimeter.gate_point(0.0))
	army_routes = ArmyYardRoutes.new(sim, gate_plane)
	combat.plan_route = army_routes.plan
	combat.can_strike = _has_strike_path
	if leader != null:
		_strike_exclusions.append(leader.get_rid())
	for child: Node in get_children():
		if child is HarvestableTree:
			var tree_view: HarvestableTree = child as HarvestableTree
			tree_view.bind(sim.add_tree(
				tree_view.global_position, tree_view.wood_yield, tree_view.regrow_seconds
			))
		elif child is Lumberhouse:
			_adopt_building(child as Node3D, BuildingRecipe.LUMBER_YARD)
		elif child is Masonhouse:
			_adopt_building(child as Node3D, BuildingRecipe.MASONHOUSE)
		elif child is MineableRock:
			bind_rock(child as MineableRock)
		elif child is BuildBoard:
			_board = child as BuildBoard
		elif child is Bandit:
			(child as Bandit).bind(combat)
		elif child is PeasantWorker:
			var worker_view: PeasantWorker = child as PeasantWorker
			var agent: WorkerAgent = WorkerAgent.new(0, worker_view.global_position)
			if sim.register_starting_worker(agent):
				_bind_worker(worker_view, agent)
	if hall != null:
		sim.hub_position = hall.delivery_position()
		hall.bind(self, _try_spawn_worker)
	sim.yard_detour = _worker_detour
	sim.hub_planks_changed.connect(planks_changed.emit)
	placer = BuildPlacer.new()
	placer.name = "BuildPlacer"
	add_child(placer)
	placer.bind(self, leader as Node3D)
	if leader is Player:
		var player: Player = leader as Player
		player.placement = placer
		if hall != null:
			player.respawn_position = hall.leader_respawn.global_position
		combat.add_combatant(player.combatant)
	if _board != null:
		_board.bind(self)
	refresh_army_routes()


func bind_progress_clock(clock: DayClock) -> void:
	_progress_clock = clock
	clock.time_changed.connect(_on_progress_clock_changed)
	_update_progress()


func _on_progress_clock_changed() -> void:
	if progress.stage == TownProgress.Stage.TRADE:
		_update_progress()


func _update_progress() -> void:
	if progress.has_reached(TownProgress.Stage.DEFENCE):
		return
	var facts: TownProgress.Snapshot = TownProgress.Snapshot.new()
	facts.finished = _built
	facts.slabs_delivered = sim.slabs_delivered
	facts.ingots_delivered = sim.ingots_delivered
	if _progress_clock != null:
		facts.clock_day = _progress_clock.current_day + _progress_clock.day_time
	progress.update(facts)


func _update_tax_availability() -> void:
	sim.taxes_enabled = progress.has_reached(TownProgress.Stage.TRADE)


## The lumberhouse, or null before the first lumber yard is finished.
func lumberhouse() -> Lumberhouse:
	return _lumberhouse


## The masonhouse, or null before one is finished.
func masonhouse() -> Masonhouse:
	return _masonhouse


## Hands a mineable rock's record to the sim so stonemasons can mine it.
## `Main` calls this for the rocks it spawns; rock children of Town bind themselves.
func bind_rock(rock: MineableRock) -> void:
	if rock == null or rock.record == null or not rock.yields_stone():
		return
	sim.add_rock_record(rock.record)
	rock.sim_driven = true


func built_count(recipe_id: StringName) -> int:
	return _built.get(recipe_id, 0)


func build_status(recipe: BuildingRecipe) -> BuildStatus:
	if recipe == null:
		return BuildStatus.NOT_AVAILABLE
	if not progress.recipe_lock_reason(recipe.id).is_empty():
		return BuildStatus.LOCKED
	if not recipe.is_available():
		return BuildStatus.NOT_AVAILABLE
	var planned: int = built_count(recipe.id)
	for site: ConstructionSite in sites:
		if site.record.recipe.id == recipe.id:
			planned += 1
	if planned >= recipe.max_count:
		return BuildStatus.ALREADY_BUILT
	if not sites.is_empty():
		return BuildStatus.SITE_IN_PROGRESS
	if not sim.can_afford_building(recipe):
		return BuildStatus.CANNOT_AFFORD
	return BuildStatus.AVAILABLE


static func build_status_text(status: BuildStatus) -> String:
	match status:
		BuildStatus.NOT_AVAILABLE:
			return "not available"
		BuildStatus.ALREADY_BUILT:
			return "already built"
		BuildStatus.SITE_IN_PROGRESS:
			return "finish the current site first"
		BuildStatus.CANNOT_AFFORD:
			return "not enough materials"
		BuildStatus.LOCKED:
			return "locked"
	return ""


## Enters placement mode for `recipe`. Spends nothing.
func begin_placement(recipe: BuildingRecipe) -> BuildStatus:
	var status: BuildStatus = build_status(recipe)
	if status == BuildStatus.AVAILABLE:
		placer.begin(recipe)
	return status


func cancel_placement() -> void:
	placer.cancel()


## World-space XZ rectangle of a footprint. Rotations snap to quarter turns.
static func footprint_rect(recipe: BuildingRecipe, centre: Vector3, yaw: float) -> Rect2:
	var size: Vector2 = recipe.footprint
	if absi(roundi(yaw / (PI * 0.5))) % 2 == 1:
		size = Vector2(size.y, size.x)
	return Rect2(Vector2(centre.x, centre.z) - size * 0.5, size)


## Why the footprint cannot go here, or "" when the spot is valid.
func placement_problem(recipe: BuildingRecipe, centre: Vector3, yaw: float) -> String:
	var lock_reason: String = progress.recipe_lock_reason(recipe.id)
	if not lock_reason.is_empty():
		return lock_reason
	var rect: Rect2 = footprint_rect(recipe, centre, yaw)
	var clear: Rect2 = rect.grow(PATH_CLEARANCE)
	for corner: Vector2 in [clear.position, Vector2(clear.end.x, clear.position.y),
			clear.end, Vector2(clear.position.x, clear.end.y)]:
		if not sim.is_inside_yard(Vector3(corner.x, centre.y, corner.y)):
			return "Must be inside the walls"
	if perimeter != null and clear.intersects(_gate_lane_rect()):
		return "Keep the gate lane clear"
	if hall != null and (clear.intersects(hall.keep_out_rect()) or clear.intersects(hall.building_rect())):
		return "Too close to the town hall"
	if rally_point != null:
		var rally: Vector2 = Vector2(rally_point.global_position.x, rally_point.global_position.z)
		if clear.intersects(Rect2(rally - RALLY_HALF_SIZE, RALLY_HALF_SIZE * 2.0)):
			return "Keep the army rally point clear"
	for tree: TreeRecord in sim.trees:
		if _distance_to_rect(rect, tree.position) < TREE_CLEARANCE + PATH_CLEARANCE:
			return "A tree is in the way"
	for node: Node in get_tree().get_nodes_in_group(Interactable.GROUP):
		if node is MineableRock and _distance_to_rect(rect, (node as Node3D).global_position) < ROCK_CLEARANCE + PATH_CLEARANCE:
			return "A rock is in the way"
	for building: Node3D in buildings:
		if clear.intersects(building_rect(building)):
			return "Overlaps a building"
	for site: ConstructionSite in sites:
		if clear.intersects(footprint_rect(site.record.recipe, site.global_position, site.rotation.y)):
			return "Overlaps a building site"
	if leader != null and rect.grow(0.4).has_point(Vector2(leader.global_position.x, leader.global_position.z)):
		return "Step off the plot"
	return ""


## Validates, pays (planks / slabs for material recipes), and opens a site.
## Spends nothing and places nothing unless it returns PLACED.
func try_place_building(recipe: BuildingRecipe, centre: Vector3, yaw: float) -> PlaceStatus:
	if build_status(recipe) != BuildStatus.AVAILABLE:
		return PlaceStatus.NOT_ALLOWED
	yaw = snappedf(yaw, PI * 0.5)
	if placement_problem(recipe, centre, yaw) != "":
		return PlaceStatus.BLOCKED
	if not sim.try_pay_for_building(recipe):
		return PlaceStatus.NOT_ALLOWED
	var front: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, recipe.footprint.y * 0.5 + 0.75)
	var record: ConstructionSiteRecord = ConstructionSiteRecord.new(recipe, centre, centre + front)
	var site: ConstructionSite = SITE_SCENE.instantiate() as ConstructionSite
	site.setup(record)
	site.name = "%sSite" % recipe.node_name
	site.position = to_local(centre)
	site.rotation.y = yaw
	add_child(site)
	sites.append(site)
	site.finished.connect(_on_site_finished)
	if recipe.pays_with_logs():
		record.logs_changed.connect(_refresh_board.unbind(2))
	sim.add_construction_site(record)
	refresh_army_routes()
	construction_started.emit(site)
	_refresh_board()
	return PlaceStatus.PLACED


## Instantly adds a finished building (no site). For tests and save loading.
func spawn_finished_building(recipe_id: StringName, centre: Vector3, yaw: float = 0.0) -> Node3D:
	var recipe: BuildingRecipe = catalog.find(recipe_id)
	if recipe == null or recipe.scene == null:
		return null
	var building: Node3D = recipe.scene.instantiate() as Node3D
	building.name = recipe.node_name
	building.position = to_local(centre)
	building.rotation.y = yaw
	add_child(building)
	_adopt_building(building, recipe_id)
	return building


## Places a test hostile at a deliberate world position.
func spawn_test_bandit(point: Vector3) -> Bandit:
	return spawn_bandit(point)


func spawn_bandit(point: Vector3) -> Bandit:
	var bandit: Bandit = BANDIT_SCENE.instantiate() as Bandit
	bandit.name = "Bandit"
	bandit.position = to_local(point)
	add_child(bandit, true)
	bandit.bind(combat)
	return bandit


func _on_site_finished(site: ConstructionSite) -> void:
	sites.erase(site)
	sim.remove_construction_site(site.record)
	var building: Node3D = site.release_model(self)
	if building != null:
		building.name = site.record.recipe.node_name
		_adopt_building(building, site.record.recipe.id)
	site.queue_free()
	_refresh_board()


func _adopt_building(building: Node3D, recipe_id: StringName) -> void:
	buildings.append(building)
	_building_recipes[building] = catalog.find(recipe_id)
	_built[recipe_id] = built_count(recipe_id) + 1
	refresh_army_routes()
	if building is Lumberhouse and _lumberhouse == null:
		_lumberhouse = building as Lumberhouse
		sim.pile_position = _lumberhouse.delivery_position()
		sim.drop_off_reach = _lumberhouse.reach
		_lumberhouse.bind(sim)
		sim.has_drop_off = true
	elif building is Masonhouse and _masonhouse == null:
		_masonhouse = building as Masonhouse
		_masonhouse.bind(sim, _try_spawn_mason)
	elif building is Refinery and sim.refinery == null:
		(building as Refinery).bind(sim)
	elif building is ArtisanWorkshop:
		(building as ArtisanWorkshop).open()
	elif building is Blacksmith:
		(building as Blacksmith).open()
	elif building is Barracks:
		barracks = building as Barracks
		barracks.bind(self)
	_update_progress()
	building_finished.emit(building)
	_refresh_board()


func _refresh_board() -> void:
	if _board != null:
		_board.refresh()


func _gate_lane_rect() -> Rect2:
	var gate: Vector3 = perimeter.gate_point(0.0)
	var start_z: float = hall.keep_out_rect().end.y if hall != null else perimeter.global_position.z
	return Rect2(gate.x - GATE_LANE_HALF_WIDTH, start_z,
		GATE_LANE_HALF_WIDTH * 2.0, maxf(gate.z - start_z, 0.0) + 1.0)


## The placement footprint retained by a finished building.
func building_rect(building: Node3D) -> Rect2:
	var recipe: BuildingRecipe = _building_recipes.get(building)
	if recipe != null:
		return footprint_rect(recipe, building.global_position, building.rotation.y)
	return Rect2(Vector2(building.global_position.x, building.global_position.z) - Vector2(2.0, 2.0), Vector2(4.0, 4.0))


func refresh_army_routes() -> void:
	army_routes.set_obstacles(army_obstacles())


## Army routes use the current yard layout, including sites and the hall's
## work area. Soldiers leave the worker jobs and their waypoints alone.
func army_obstacles() -> Array[Rect2]:
	var obstacles: Array[Rect2] = []
	if hall != null:
		var origin: Vector3 = hall.global_position
		obstacles.append(Rect2(origin.x - 2.83, origin.z - 0.1, 5.66, 3.43))
		obstacles.append(hall.building_rect())
		obstacles.append(_centred_rect(hall.worker_spawn.global_position, Vector2(0.85, 0.85)))
	if _board != null:
		obstacles.append(_centred_rect(_board.global_position, Vector2(2.36, 0.42)))
	if attack_flag != null:
		obstacles.append(_centred_rect(attack_flag.global_position, Vector2(0.56, 0.56)))
	for child: Node in get_children():
		if child is TrainingDummy:
			obstacles.append(_centred_rect((child as TrainingDummy).global_position, Vector2(1.35, 1.0)))
	for building: Node3D in buildings:
		if building is Barracks:
			obstacles.append((building as Barracks).walk_obstacle())
		else:
			obstacles.append(building_rect(building))
	for site: ConstructionSite in sites:
		obstacles.append(footprint_rect(site.record.recipe, site.global_position, site.rotation.y))
	for node: Node in get_tree().get_nodes_in_group(Interactable.GROUP):
		if node is MineableRock:
			obstacles.append(_centred_rect((node as MineableRock).global_position, Vector2(2.0, 2.0)))
		elif node is HarvestableTree:
			obstacles.append(_centred_rect((node as HarvestableTree).global_position, Vector2(1.36, 1.36)))
	return obstacles


static func _centred_rect(position: Vector3, size: Vector2) -> Rect2:
	return Rect2(Vector2(position.x, position.z) - size * 0.5, size)


static func _distance_to_rect(rect: Rect2, point: Vector3) -> float:
	var flat: Vector2 = Vector2(point.x, point.z)
	var nearest: Vector2 = flat.clamp(rect.position, rect.end)
	return flat.distance_to(nearest)


func _worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	var points: Array[Vector3] = hall.worker_detour(from, to) if hall != null else []
	points.append(to)
	var obstacles: Array[Node3D] = []
	for building: Node3D in buildings:
		if building.has_method("worker_detour"):
			obstacles.append(building)
	for site: ConstructionSite in sites:
		obstacles.append(site)
	var result: Array[Vector3] = []
	var start: Vector3 = from
	for point: Vector3 in points:
		for obstacle: Node3D in obstacles:
			var corners: Array[Vector3] = obstacle.call("worker_detour", start, point)
			if not corners.is_empty():
				result.append_array(corners)
				start = corners[-1]
		result.append(point)
		start = point
	result.pop_back()
	return result


func _try_spawn_worker() -> HubEconomy.SpawnStatus:
	# Both outside slots start here and follow the yard's gate route to work.
	var start: Vector3 = hall.worker_spawn.global_position
	var result: HubEconomy.SpawnResult = sim.try_spawn_worker(start)
	if result.status != HubEconomy.SpawnStatus.SUCCESS:
		return result.status
	var worker_view: PeasantWorker = WORKER_SCENE.instantiate() as PeasantWorker
	worker_view.name = "Worker%d" % (result.worker.id + 1)
	worker_view.position = to_local(start)
	add_child(worker_view)
	_bind_worker(worker_view, result.worker)
	return result.status


## The masonhouse's Spawn Mason button. Masons appear on its pad, inside the walls.
func _try_spawn_mason() -> HubEconomy.SpawnStatus:
	if _masonhouse == null:
		return HubEconomy.SpawnStatus.AT_CAP
	var start: Vector3 = _masonhouse.spawn_position()
	var result: HubEconomy.SpawnResult = sim.try_spawn_mason(start)
	if result.status != HubEconomy.SpawnStatus.SUCCESS:
		return result.status
	var mason_view: PeasantWorker = WORKER_SCENE.instantiate() as PeasantWorker
	mason_view.name = "Mason%d" % sim.masons.size()
	mason_view.position = to_local(start)
	add_child(mason_view)
	_bind_worker(mason_view, result.worker)
	return result.status


func _bind_worker(worker_view: PeasantWorker, agent: WorkerAgent) -> void:
	worker_view.bind(agent)
	_strike_exclusions.append(worker_view.get_rid())
	if leader != null:
		worker_view.add_collision_exception_with(leader)
	# Carriers share delivery waypoints and cross each other at the gate.
	for other: PeasantWorker in _worker_views:
		worker_view.add_collision_exception_with(other)
	_worker_views.append(worker_view)


func _physics_process(delta: float) -> void:
	sim.advance(delta)
	advance_combat(delta)


func advance_combat(delta: float) -> void:
	if leader is Player:
		(leader as Player).combatant.position = leader.global_position
	combat.advance(delta)


func _has_strike_path(from: Vector3, to: Vector3) -> bool:
	if from.is_equal_approx(to):
		return true
	# Check at torso height. The mask covers solid scenery and the palisade.
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		from + Vector3.UP, to + Vector3.UP, 1, _strike_exclusions)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

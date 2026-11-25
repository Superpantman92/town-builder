class_name BuildingRecipe
extends Resource
## One buildable building: what it costs, how long each construction stage
## takes, and which scene appears once the site is finished.
##
## The bootstrap lumber yard is paid in raw logs delivered by hand to its site
## (`log_cost`). Every later building pays planks and slabs from spendable town
## stock when the site is placed, never raw hub wood or stone.

const LUMBER_YARD: StringName = &"lumber_yard"
const LUMBERHOUSE_SCENE_PATH: String = "res://scenes/props/lumberhouse.tscn"
const MASONHOUSE: StringName = &"masonhouse"
const MASONHOUSE_SCENE_PATH: String = "res://scenes/props/masonhouse.tscn"
## Gatehouse, stone pile, cutting bench, and slab rack side by side.
const MASONHOUSE_FOOTPRINT: Vector2 = Vector2(6.0, 2.8)
const REFINERY: StringName = &"refinery"
const REFINERY_SCENE_PATH: String = "res://scenes/props/refinery.tscn"
const REFINERY_FOOTPRINT: Vector2 = Vector2(5.2, 2.8)

## Suggested defaults for the later buildings. Their own issues register them
## (with a finished scene) on the town's `BuildingCatalog` and may adjust these.
const MASONHOUSE_PLANKS: int = 15
const REFINERY_PLANKS: int = 12
const REFINERY_SLABS: int = 8
const ARTISAN: StringName = &"artisan"
const ARTISAN_SCENE_PATH: String = "res://scenes/props/artisan_workshop.tscn"
const ARTISAN_FOOTPRINT: Vector2 = Vector2(3.9, 2.8)
const ARTISAN_PLANKS: int = 10
const ARTISAN_SLABS: int = 6
const BLACKSMITH: StringName = &"blacksmith"
const BLACKSMITH_SCENE_PATH: String = "res://scenes/props/blacksmith.tscn"
const BLACKSMITH_FOOTPRINT: Vector2 = Vector2(4.2, 2.8)
const BLACKSMITH_PLANKS: int = 12
const BLACKSMITH_SLABS: int = 8
const BARRACKS: StringName = &"barracks"
const BARRACKS_SCENE_PATH: String = "res://scenes/props/barracks.tscn"
const BARRACKS_FOOTPRINT: Vector2 = Vector2(5.8, 3.8)
const BARRACKS_PLANKS: int = 20
const BARRACKS_SLABS: int = 15

@export var id: StringName
@export var display_name: String = ""
## Name the finished node takes under `Town`, such as "Lumberhouse".
@export var node_name: String = ""
## The finished building. A recipe without one is listed as "not available".
@export var scene: PackedScene
## Width (local X) and depth (local Z) of the site and finished building, in metres.
@export var footprint: Vector2 = Vector2(3.4, 1.4)
## Raw logs carried to the site by hand before work can start (bootstrap only).
@export_range(0, 100, 1, "or_greater") var log_cost: int = 0
@export_range(0, 100, 1, "or_greater") var plank_cost: int = 0
@export_range(0, 100, 1, "or_greater") var slab_cost: int = 0
## Seconds of one worker's work per stage. The player's hammer adds work per strike.
@export_range(0.1, 120.0, 0.1, "or_greater", "suffix:s") var foundation_seconds: float = 4.0
@export_range(0.1, 120.0, 0.1, "or_greater", "suffix:s") var frame_seconds: float = 6.0
@export_range(0.1, 120.0, 0.1, "or_greater", "suffix:s") var rise_seconds: float = 5.0
## How many copies of this building the town may have (sites included).
@export_range(1, 10, 1, "or_greater") var max_count: int = 1


func is_available() -> bool:
	return scene != null


func pays_with_logs() -> bool:
	return log_cost > 0


func total_work_seconds() -> float:
	return foundation_seconds + frame_seconds + rise_seconds


func cost_text() -> String:
	if pays_with_logs():
		return "%d logs" % log_cost
	var parts: PackedStringArray = []
	if plank_cost > 0:
		parts.append("%d planks" % plank_cost)
	if slab_cost > 0:
		parts.append("%d slabs" % slab_cost)
	return "free" if parts.is_empty() else " + ".join(parts)


## The first building: raw logs delivered to the site, finishing as the lumberhouse.
static func lumber_yard(cost_in_logs: int = 10) -> BuildingRecipe:
	var recipe: BuildingRecipe = BuildingRecipe.new()
	recipe.id = LUMBER_YARD
	recipe.display_name = "Lumber yard"
	recipe.node_name = "Lumberhouse"
	recipe.scene = load(LUMBERHOUSE_SCENE_PATH) as PackedScene
	# #63: log rack, saw station, and plank rack side by side.
	recipe.footprint = Vector2(5.8, 1.4)
	recipe.log_cost = cost_in_logs
	return recipe


## A later building paid in planks / slabs. Pass `finished_scene` once it exists.
static func material_recipe(
	recipe_id: StringName, label: String, planks: int, slabs: int,
	finished_scene: PackedScene = null, size: Vector2 = Vector2(3.4, 2.4)
) -> BuildingRecipe:
	var recipe: BuildingRecipe = BuildingRecipe.new()
	recipe.id = recipe_id
	recipe.display_name = label
	recipe.node_name = label.to_pascal_case()
	recipe.scene = finished_scene
	recipe.footprint = size
	recipe.plank_cost = planks
	recipe.slab_cost = slabs
	return recipe


## The masonhouse makes slabs, so it must not cost any. Town registers it
## with `MASONHOUSE_SCENE_PATH` (#49).
static func masonhouse(finished_scene: PackedScene = null, planks: int = MASONHOUSE_PLANKS) -> BuildingRecipe:
	return material_recipe(MASONHOUSE, "Masonhouse", planks, 0, finished_scene, MASONHOUSE_FOOTPRINT)


static func refinery(
	finished_scene: PackedScene = null, planks: int = REFINERY_PLANKS, slabs: int = REFINERY_SLABS
) -> BuildingRecipe:
	return material_recipe(REFINERY, "Refinery", planks, slabs, finished_scene, REFINERY_FOOTPRINT)


static func artisan(
	finished_scene: PackedScene = null, planks: int = ARTISAN_PLANKS, slabs: int = ARTISAN_SLABS
) -> BuildingRecipe:
	var recipe: BuildingRecipe = material_recipe(ARTISAN, "Artisan", planks, slabs, finished_scene, ARTISAN_FOOTPRINT)
	recipe.node_name = "ArtisanWorkshop"
	return recipe


static func blacksmith(
	finished_scene: PackedScene = null, planks: int = BLACKSMITH_PLANKS, slabs: int = BLACKSMITH_SLABS
) -> BuildingRecipe:
	return material_recipe(BLACKSMITH, "Blacksmith", planks, slabs, finished_scene, BLACKSMITH_FOOTPRINT)


static func barracks(
	finished_scene: PackedScene = null, planks: int = BARRACKS_PLANKS, slabs: int = BARRACKS_SLABS
) -> BuildingRecipe:
	return material_recipe(BARRACKS, "Barracks", planks, slabs, finished_scene, BARRACKS_FOOTPRINT)

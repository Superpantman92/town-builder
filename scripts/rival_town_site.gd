@tool
class_name RivalTownSite
extends Node3D
## Places the site's landmarks and displays its simulated population.

@export_range(1, 6) var site_index: int = 1

@onready var walls: PerimeterWalls = $PerimeterWalls
@onready var road: Node3D = $Road
@onready var banner: Label3D = $NameBanner/Label
@onready var hall_board: Label3D = $Hall/PopulationBoard/Label
@onready var villagers: RivalVillagers = $Villagers
@onready var _name_banner: Node3D = $NameBanner
@onready var _hall_collision: CollisionShape3D = $Hall/CollisionShape3D


func _ready() -> void:
	var site: Dictionary = LumbriaMap.TOWN_SITES[site_index]
	position = site["position"]
	rotation.y = site["facing"]
	banner.text = site["name"]
	hall_board.text = site["name"]

	var gate_z: float = walls.gate_center.z
	_name_banner.position.z = gate_z
	# Let the verge reach just inside the gate, then tuck its far end under the plaza.
	var road_start: float = gate_z - 0.15
	road.position.z = (road_start + LumbriaMap.TOWN_RING_RADIUS) * 0.5
	road.scale.z = LumbriaMap.TOWN_RING_RADIUS - road_start


func bind(town: RivalTown) -> void:
	villagers.setup(site_index)
	town.changed.connect(_show_town)
	_show_town(town)


func _show_town(town: RivalTown) -> void:
	hall_board.text = "%s\nPopulation %d · %s" % [town.name, town.population, town.mood]
	villagers.show_population(town.population)


func walk_obstacles() -> Array[Rect2]:
	var obstacles: Array[Rect2] = []
	for child: Node in walls.get_children():
		var stake: CollisionShape3D = child as CollisionShape3D
		if stake == null:
			continue
		var shape: CylinderShape3D = stake.shape as CylinderShape3D
		var diameter: float = 2.0 * shape.radius
		obstacles.append(_footprint(stake, Vector3(diameter, shape.height, diameter)))
	obstacles.append(_footprint(_hall_collision, (_hall_collision.shape as BoxShape3D).size))
	return obstacles


static func _footprint(collision: CollisionShape3D, size: Vector3) -> Rect2:
	var bounds: AABB = collision.global_transform * AABB(-size * 0.5, size)
	return Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)

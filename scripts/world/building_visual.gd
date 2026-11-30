extends Node3D
## Visual for one plot building (or the Town Hall). Grows with its level: the footprint scales
## up and higher levels add a second storey or tower.
##
## When `data/models.json` maps `bld_<building_id>` to a model, that model is
## used instead of the primitives, scaled by level. A `FlagTop` node inside
## the model marks where the town's banner flies.

@export var building_id: String = "barracks"
@export var level: int = 1
@export var banner_color: Color = Color.BLUE
@export var producing: bool = false

const STYLES: Dictionary = {
	"town_hall": {"size": Vector3(5.5, 3.5, 4.5), "wall": Palette.STONE, "roof": Palette.ROOF_TILE},
	"barracks": {"size": Vector3(5.0, 2.2, 3.0), "wall": Palette.TIMBER, "roof": Palette.ROOF_TILE},
	"storehouse": {"size": Vector3(4.5, 2.6, 3.2), "wall": Palette.TIMBER, "roof": Palette.ROOF_ORANGE},
	"archery_range": {"size": Vector3(4.0, 1.6, 2.6), "wall": Palette.TIMBER, "roof": Palette.ROOF_TILE},
	"siege_workshop": {"size": Vector3(5.0, 2.8, 4.0), "wall": Palette.WOOD_DARK, "roof": Palette.STONE_DARK},
	"blacksmith": {"size": Vector3(3.2, 2.0, 2.8), "wall": Palette.STONE_DARK, "roof": Palette.ROOF_TILE},
	"watchtower": {"size": Vector3(1.8, 6.0, 1.8), "wall": Palette.STONE, "roof": Palette.ROOF_TILE},
	"market": {"size": Vector3(3.6, 1.8, 3.0), "wall": Palette.PLASTER, "roof": Color(0.85, 0.75, 0.3)},
	"embassy": {"size": Vector3(3.6, 2.6, 3.0), "wall": Palette.PLASTER, "roof": Color(0.4, 0.45, 0.7)},
	"sawmill": {"size": Vector3(3.6, 1.8, 2.6), "wall": Palette.TIMBER, "roof": Palette.ROOF_ORANGE},
	"stonemason": {"size": Vector3(3.2, 1.8, 2.6), "wall": Palette.STONE, "roof": Palette.ROOF_TILE},
	"foundry": {"size": Vector3(3.2, 2.0, 2.6), "wall": Palette.STONE_DARK, "roof": Palette.STONE_DARK},
	"mill": {"size": Vector3(2.4, 3.2, 2.4), "wall": Palette.PLASTER, "roof": Palette.ROOF_TILE, "round": true},
}


func _ready() -> void:
	if level <= 0:
		return
	var style: Dictionary = STYLES.get(building_id, STYLES["barracks"])
	var size: Vector3 = style["size"]
	var grow: float = 1.0 + 0.1 * (level - 1)
	var id: String = model_id()
	if ModelLibrary.has_model(id):
		_add_model(id, grow)
	else:
		_build_primitives(style, size, grow)
	if building_id == "town_hall" and level >= 2:
		_build_hall_growth(grow)


func _build_primitives(style: Dictionary, size: Vector3, grow: float) -> void:
	size = Vector3(size.x * grow, size.y * (1.0 + 0.06 * (level - 1)), size.z * grow)
	if style.get("round", false):
		MeshKit.cylinder(self, size.x / 2.0, size.y, Vector3(0, size.y / 2.0, 0), style["wall"], 8)
		MeshKit.cone(self, size.x / 2.0 + 0.3, 1.6, Vector3(0, size.y + 0.8, 0), style["roof"], 8)
	else:
		MeshKit.box(self, size, Vector3(0, size.y / 2.0, 0), style["wall"])
		MeshKit.roof(self, Vector3(size.x + 0.3, 1.4, size.z + 0.3), Vector3(0, size.y + 0.7, 0), style["roof"])
	# Higher levels: a tower block on the side.
	if level >= 3 and building_id != "town_hall":
		var h: float = size.y + 1.2 + 0.3 * level
		MeshKit.box(self, Vector3(1.4, h, 1.4), Vector3(size.x / 2.0, h / 2.0, -size.z / 2.0), style["wall"])
		MeshKit.cone(self, 1.1, 1.2, Vector3(size.x / 2.0, h + 0.6, -size.z / 2.0), style["roof"], 4)
	if building_id == "town_hall":
		MeshKit.banner(self, Vector3(0, size.y + 1.0, 0), banner_color, 3.5)
	elif building_id == "mill":
		MeshKit.box(self, Vector3(0.3, 4.0, 0.15), Vector3(0, size.y * 0.75, size.x / 2.0 + 0.2), Palette.WOOD_DARK)
		MeshKit.box(self, Vector3(4.0, 0.3, 0.15), Vector3(0, size.y * 0.75, size.x / 2.0 + 0.2), Palette.WOOD_DARK)
	if building_id == "foundry" or Economy.is_producer(building_id):
		var outlet := Vector3(-size.x / 3.0, size.y + 2.05, -size.z * 0.18)
		MeshKit.cylinder(self, 0.30, 1.65, outlet - Vector3.UP * 0.84, Palette.STONE_DARK, 6)
		if producing:
			TownParticles.chimney(self, outlet)


func model_id() -> String:
	return model_for_level(building_id, level)


static func model_for_level(id: String, lv: int) -> String:
	var base: String = "bld_" + id
	var variant: String = "%s_l%d" % [base, lv]
	return variant if ModelLibrary.has_model(variant) else base


func _add_model(id: String, grow: float) -> void:
	var model: Node3D = ModelLibrary.instance(id)
	model.scale = Vector3.ONE * grow
	add_child(model)
	var flag_top: Node3D = model.find_child("FlagTop", true, false) as Node3D
	if flag_top != null:
		# Flag cloth hanging from the model's own pole, in the town's colour.
		var top: Vector3 = to_local(flag_top.global_position)
		MeshKit.box(self, Vector3(1.4, 0.9, 0.06) * grow, top + Vector3(0.7, -0.55, 0) * grow, banner_color)
	if producing:
		var outlet: Node3D = model.find_child("ChimneyTop", true, false) as Node3D
		if outlet != null:
			TownParticles.chimney(self, to_local(outlet.global_position))


func _build_hall_growth(grow: float) -> void:
	var wings := Node3D.new()
	wings.name = "HallGrowth"
	wings.scale = Vector3.ONE * grow
	add_child(wings)
	_add_hall_tower(wings, Vector3(-2.35, 0, -1.05), 5.15)
	if level >= 3:
		_add_hall_tower(wings, Vector3(2.35, 0, -1.05), 5.75)
		MeshKit.box(wings, Vector3(4.1, 0.24, 1.05), Vector3(0, 0.12, 2.46), Palette.STONE_DARK)
		for side: int in [-1, 1]:
			MeshKit.banner(wings, Vector3(side * 2.32, 0, 2.28), banner_color, 3.25)


func _add_hall_tower(wings: Node3D, base: Vector3, height: float) -> void:
	var tower := Node3D.new()
	tower.name = "WestTower" if base.x < 0 else "EastTower"
	tower.position = base
	wings.add_child(tower)
	MeshKit.cylinder(tower, 0.96, height, Vector3.UP * height / 2.0, Palette.STONE, 8, 0.82)
	MeshKit.cylinder(tower, 1.02, 0.35, Vector3.UP * 0.175, Palette.STONE_DARK, 8)
	MeshKit.cylinder(tower, 0.97, 0.23, Vector3.UP * (height - 0.10), Palette.STONE_DARK, 8)
	MeshKit.cone(tower, 1.06, 1.72, Vector3.UP * (height + 0.82), Palette.ROOF_TILE, 8)
	MeshKit.box(tower, Vector3(0.23, 0.71, 0.13), Vector3(0, height - 1.0, 0.80), Palette.WOOD_DARK)
	MeshKit.banner(tower, Vector3.UP * (height + 1.58), banner_color, 1.35)

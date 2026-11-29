extends Node3D
## Visual for one inner building. Grows with its level: the footprint scales
## up and higher levels add a second storey or tower.
##
## When `data/models.json` maps `bld_<building_id>` to a model, that model is
## used instead of the primitives, scaled by level. A `FlagTop` node inside
## the model marks where the town's banner flies.

@export var building_id: String = "barracks"
@export var level: int = 1
@export var banner_color: Color = Color.BLUE

const STYLES: Dictionary = {
	"town_hall": {"size": Vector3(5.5, 3.5, 4.5), "wall": Palette.STONE, "roof": Palette.ROOF_TILE},
	"barracks": {"size": Vector3(5.0, 2.2, 3.0), "wall": Palette.TIMBER, "roof": Palette.ROOF_TILE},
	"warehouse": {"size": Vector3(4.5, 2.6, 3.2), "wall": Palette.TIMBER, "roof": Palette.ROOF_ORANGE},
	"granary": {"size": Vector3(2.6, 3.0, 2.6), "wall": Palette.PLASTER, "roof": Palette.ROOF_ORANGE, "round": true},
	"hideout": {"size": Vector3(2.0, 1.0, 2.0), "wall": Palette.STONE_DARK, "roof": Palette.WOOD_DARK},
	"archery_range": {"size": Vector3(4.0, 1.6, 2.6), "wall": Palette.TIMBER, "roof": Palette.ROOF_TILE},
	"siege_workshop": {"size": Vector3(5.0, 2.8, 4.0), "wall": Palette.WOOD_DARK, "roof": Palette.STONE_DARK},
	"blacksmith": {"size": Vector3(3.2, 2.0, 2.8), "wall": Palette.STONE_DARK, "roof": Palette.ROOF_TILE},
	"watchtower": {"size": Vector3(1.8, 6.0, 1.8), "wall": Palette.STONE, "roof": Palette.ROOF_TILE},
	"market": {"size": Vector3(3.6, 1.8, 3.0), "wall": Palette.PLASTER, "roof": Color(0.85, 0.75, 0.3)},
	"embassy": {"size": Vector3(3.6, 2.6, 3.0), "wall": Palette.PLASTER, "roof": Color(0.4, 0.45, 0.7)},
	"sawmill": {"size": Vector3(3.6, 1.8, 2.6), "wall": Palette.TIMBER, "roof": Palette.ROOF_ORANGE},
	"masonry": {"size": Vector3(3.2, 1.8, 2.6), "wall": Palette.STONE, "roof": Palette.ROOF_TILE},
	"foundry": {"size": Vector3(3.2, 2.0, 2.6), "wall": Palette.STONE_DARK, "roof": Palette.STONE_DARK},
	"mill": {"size": Vector3(2.4, 3.2, 2.4), "wall": Palette.PLASTER, "roof": Palette.ROOF_TILE, "round": true},
}


func _ready() -> void:
	if level <= 0:
		return
	var style: Dictionary = STYLES.get(building_id, STYLES["barracks"])
	var size: Vector3 = style["size"]
	var grow: float = 1.0 + 0.1 * (level - 1)
	if ModelLibrary.has_model(model_id()):
		_add_model(grow)
		return
	size = Vector3(size.x * grow, size.y * (1.0 + 0.06 * (level - 1)), size.z * grow)
	if style.get("round", false):
		MeshKit.cylinder(self, size.x / 2.0, size.y, Vector3(0, size.y / 2.0, 0), style["wall"], 8)
		MeshKit.cone(self, size.x / 2.0 + 0.3, 1.6, Vector3(0, size.y + 0.8, 0), style["roof"], 8)
	else:
		MeshKit.box(self, size, Vector3(0, size.y / 2.0, 0), style["wall"])
		MeshKit.roof(self, Vector3(size.x + 0.3, 1.4, size.z + 0.3), Vector3(0, size.y + 0.7, 0), style["roof"])
	# Higher levels: a tower block on the side.
	if level >= 3:
		var h: float = size.y + 1.2 + 0.3 * level
		MeshKit.box(self, Vector3(1.4, h, 1.4), Vector3(size.x / 2.0, h / 2.0, -size.z / 2.0), style["wall"])
		MeshKit.cone(self, 1.1, 1.2, Vector3(size.x / 2.0, h + 0.6, -size.z / 2.0), style["roof"], 4)
	if building_id == "town_hall":
		MeshKit.banner(self, Vector3(0, size.y + 1.0, 0), banner_color, 3.5)
	elif building_id == "mill":
		MeshKit.box(self, Vector3(0.3, 4.0, 0.15), Vector3(0, size.y * 0.75, size.x / 2.0 + 0.2), Palette.WOOD_DARK)
		MeshKit.box(self, Vector3(4.0, 0.3, 0.15), Vector3(0, size.y * 0.75, size.x / 2.0 + 0.2), Palette.WOOD_DARK)
	elif building_id == "foundry":
		MeshKit.cylinder(self, 0.35, 2.0, Vector3(-size.x / 3.0, size.y + 1.2, 0), Palette.STONE_DARK, 6)


func model_id() -> String:
	return "bld_" + building_id


func _add_model(grow: float) -> void:
	var model: Node3D = ModelLibrary.instance(model_id())
	model.scale = Vector3.ONE * grow
	add_child(model)
	var flag_top: Node3D = model.find_child("FlagTop", true, false) as Node3D
	if flag_top != null:
		# Flag cloth hanging from the model's own pole, in the town's colour.
		var top: Vector3 = model.transform * flag_top.position
		MeshKit.box(self, Vector3(1.4, 0.9, 0.06) * grow, top + Vector3(0.7, -0.55, 0) * grow, banner_color)

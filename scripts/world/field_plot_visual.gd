extends Node3D
## One outer field plot. Shows its type (forest patch, quarry, mine,
## wheat field) and gets busier as its level rises. Burned plots show charred
## remains of their field under a PlotFire (blaze, then smoulder).

@export var field_type: String = "farm"
@export var level: int = 1
@export var burned: bool = false
@export var producing: bool = false
## Seconds since it burned (TownVisual keeps it across rebuilds).
@export var burn_age: float = 0.0

var fire: PlotFire
var _crop_rows: Array[MeshInstance3D] = []
var _wind_time: float = 0.0
var _model_crops: MeshInstance3D
var _crop_material: Material
var _crop_base_scale: float = 1.0
var _withered: bool = false
static var _wind_material: ShaderMaterial
static var _dry_crop_material: ShaderMaterial
const DRY_STUBBLE := Color("#827360")
const RIPE_WHEAT := Color(0.84, 0.68, 0.25)

const BUILDING_VISUAL := preload("res://scripts/world/building_visual.gd")
const CROP_WIND := preload("res://scripts/world/crop_wind.gdshader")
const SIZE := 7.0


func _ready() -> void:
	set_process(false)
	if burned:
		_build_fire()
		return
	var model_id: String = BUILDING_VISUAL.model_for_level(field_type, level)
	if ModelLibrary.has_model(model_id):
		var model: Node3D = ModelLibrary.instance(model_id)
		model.scale.y = 1.0 + 0.1 * (level - 1)
		add_child(model)
		if producing:
			TownParticles.chimney_on_model(self, model)
		if field_type == "farm":
			_find_crops(model)
	else:
		_build_primitives()
		set_process(not _crop_rows.is_empty() and DisplayServer.get_name() != "headless")
	# The plots have fixed footprints. Posts mark the level on either art path.
	for i: int in mini(level, 10):
		MeshKit.box(self, Vector3(0.18, 0.6, 0.18), Vector3(-SIZE / 2.0 + 0.3 + i * 0.7, 0.3, SIZE / 2.0 + 0.3), Palette.WOOD_DARK)

	if field_type == "farm":
		Game.late_game_changed.connect(_refresh_famine)
		_refresh_famine()


func _find_crops(model: Node3D) -> void:
	_model_crops = model.find_child("Crops", true, false) as MeshInstance3D
	if _model_crops == null:
		return
	_crop_base_scale = _model_crops.scale.y
	_crop_material = _model_crops.material_override
	if DisplayServer.get_name() != "headless":
		if _wind_material == null:
			_wind_material = ShaderMaterial.new()
			_wind_material.shader = CROP_WIND
		_crop_material = _wind_material
		_model_crops.material_override = _crop_material
		_model_crops.custom_aabb = _model_crops.get_aabb().grow(0.24)


func _refresh_famine() -> void:
	var withered: bool = Game.late_game.crisis.get("kind") == "famine"
	if _withered == withered:
		return
	_withered = withered
	if _model_crops != null:
		if _dry_crop_material == null:
			_dry_crop_material = ShaderMaterial.new()
			_dry_crop_material.shader = CROP_WIND
			_dry_crop_material.set_shader_parameter("withered", true)
		_model_crops.material_override = _dry_crop_material if withered else _crop_material
		_model_crops.scale.y = _crop_base_scale * (0.39 if withered else 1.0)
	for row: MeshInstance3D in _crop_rows:
		row.material_override = MeshKit.material(DRY_STUBBLE if withered else RIPE_WHEAT)
		row.scale.y = 0.34 if withered else 1.0
		if withered:
			row.rotation.x = 0.0
	set_process(not withered and not _crop_rows.is_empty() and DisplayServer.get_name() != "headless")


func _process(delta: float) -> void:
	_wind_time += delta
	for i: int in _crop_rows.size():
		_crop_rows[i].rotation.x = sin(_wind_time * 2.3 + i * 0.76) * 0.16


func _build_primitives() -> void:
	var ground: Color = Palette.SOIL
	match field_type:
		"woodcutter":
			ground = Color(0.3, 0.45, 0.22)
		"quarry":
			ground = Color(0.6, 0.58, 0.52)
		"iron_mine":
			ground = Color(0.4, 0.33, 0.3)
		"farm":
			ground = Palette.WHEAT
	MeshKit.box(self, Vector3(SIZE, 0.12, SIZE), Vector3(0, 0.06, 0), ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(field_type) + level
	var count: int = 2 + level
	match field_type:
		"woodcutter":
			for i: int in count:
				var p := Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3))
				MeshKit.cylinder(self, 0.15, 0.8, p + Vector3(0, 0.4, 0), Palette.TIMBER, 5)
				MeshKit.cone(self, 0.9, 2.2, p + Vector3(0, 1.8, 0), Palette.PINE)
			MeshKit.box(self, Vector3(1.6, 0.5, 0.6), Vector3(2.5, 0.35, 2.8), Palette.TIMBER)
			var shelter := Vector3(1.8, 0, 1.8)
			MeshKit.box(self, Vector3(1.5, 1.3, 1.3), shelter + Vector3.UP * 0.65, Palette.TIMBER)
			MeshKit.roof(self, Vector3(1.7, 0.68, 1.5), shelter + Vector3.UP * 1.62, Palette.ROOF_TILE)
			var outlet: Vector3 = shelter + Vector3(0.47, 2.18, -0.35)
			MeshKit.box(self, Vector3(0.31, 0.76, 0.31), outlet - Vector3.UP * 0.39, Palette.STONE_DARK)
			if producing:
				TownParticles.chimney(self, outlet)
		"quarry":
			MeshKit.box(self, Vector3(4.5, 0.2, 4.5), Vector3(0, 0.15, 0), Palette.STONE_DARK)
			for i: int in count:
				var s: float = rng.randf_range(0.6, 1.2)
				MeshKit.box(self, Vector3(s, s, s), Vector3(rng.randf_range(-3, 3), s / 2.0, rng.randf_range(-3, 3)), Palette.ROCK, rng.randf())
		"iron_mine":
			MeshKit.box(self, Vector3(4.0, 2.5 + 0.1 * level, 3.0), Vector3(0, 1.25, -1.5), Palette.STONE_DARK)
			MeshKit.box(self, Vector3(1.4, 1.6, 0.2), Vector3(0, 0.8, 0.05), Color(0.08, 0.07, 0.07))
			MeshKit.box(self, Vector3(1.8, 0.25, 0.3), Vector3(0, 1.7, 0.1), Palette.TIMBER)
			for i: int in mini(count, 6):
				MeshKit.box(self, Vector3(0.5, 0.4, 0.5), Vector3(-2.5 + i * 0.9, 0.3, 2.6), Color(0.5, 0.35, 0.3))
		"farm":
			for i: int in 5:
				_crop_rows.append(MeshKit.box(self, Vector3(SIZE - 0.6, 0.25 + 0.04 * level, 0.5),
					Vector3(0, 0.2, -2.6 + i * 1.3), RIPE_WHEAT))
			if level >= 3:
				MeshKit.box(self, Vector3(1.2, 1.0, 1.0), Vector3(2.8, 0.5, 2.8), Palette.TIMBER)


## Burned plot: charred remains of the field and a living fire on top
## (output 0 until repaired; repair rebuilds the plot without it).
func _build_fire() -> void:
	fire = PlotFire.new()
	fire.name = "Fire"
	fire.size = SIZE
	fire.age = burn_age
	add_child(fire)
	_build_charred()


const CHAR := Color(0.07, 0.06, 0.055)
const CHAR_WOOD := Color(0.16, 0.11, 0.08)
const SOOT_STONE := Color(0.27, 0.26, 0.25)


## What is left of the field: blackened stumps and fallen trunks, soot-stained
## stones, a collapsed mine frame, or rows of burnt stubble.
func _build_charred() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(field_type) + level
	match field_type:
		"woodcutter":
			for i: int in 3 + mini(level, 4):
				var p := Vector3(rng.randf_range(-2.8, 2.8), 0, rng.randf_range(-2.8, 2.8))
				var h: float = rng.randf_range(0.4, 1.3)
				MeshKit.cylinder(self, 0.2, h, p + Vector3(0, h / 2.0, 0), CHAR_WOOD, 5, 0.12)
			for i: int in 3:
				var log: MeshInstance3D = MeshKit.cylinder(self, 0.16, 2.2, Vector3(rng.randf_range(-2, 2), 0.2, rng.randf_range(-2, 2)), CHAR, 5)
				log.rotation = Vector3(PI / 2.0, rng.randf() * TAU, 0)
		"quarry":
			MeshKit.box(self, Vector3(4.5, 0.18, 4.5), Vector3(0, 0.15, 0), Color(0.12, 0.11, 0.1))
			for i: int in 2 + level:
				var sz: float = rng.randf_range(0.6, 1.1)
				MeshKit.box(self, Vector3(sz, sz, sz), Vector3(rng.randf_range(-3, 3), sz / 2.0, rng.randf_range(-3, 3)), SOOT_STONE, rng.randf())
			MeshKit.box(self, Vector3(1.6, 0.2, 0.5), Vector3(2.3, 0.15, 2.6), CHAR, 0.4)
		"iron_mine":
			MeshKit.box(self, Vector3(4.0, 2.3 + 0.1 * level, 3.0), Vector3(0, 1.15, -1.5), Color(0.17, 0.16, 0.16))
			MeshKit.box(self, Vector3(1.4, 1.6, 0.2), Vector3(0, 0.8, 0.05), Color(0.02, 0.02, 0.02))
			# The timber lintel came down.
			MeshKit.box(self, Vector3(1.8, 0.22, 0.3), Vector3(0.3, 0.2, 0.9), CHAR_WOOD, 0.5)
			MeshKit.box(self, Vector3(0.22, 1.2, 0.22), Vector3(-0.8, 0.5, 0.3), CHAR_WOOD).rotation.z = 0.5
		"farm":
			for i: int in 5:
				MeshKit.box(self, Vector3(SIZE - 0.6, 0.08, 0.45), Vector3(0, 0.13, -2.6 + i * 1.3), Color(0.2, 0.14, 0.07) if i % 2 == 0 else CHAR)
			if level >= 3:
				MeshKit.box(self, Vector3(1.2, 0.5, 1.0), Vector3(2.8, 0.25, 2.8), CHAR_WOOD, 0.2)

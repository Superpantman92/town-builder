extends Node3D
## One outer field plot. Shows its type (forest patch, quarry, mine,
## wheat field) and gets busier as its level rises. Burned plots go black.

@export var field_type: String = "farm"
@export var level: int = 1
@export var burned: bool = false

const SIZE := 7.0


func _ready() -> void:
	if burned:
		MeshKit.box(self, Vector3(SIZE, 0.12, SIZE), Vector3(0, 0.06, 0), Color(0.15, 0.13, 0.12))
		_build_fire()
		return
	var model_id: String = "bld_" + field_type
	if ModelLibrary.has_model(model_id):
		add_child(ModelLibrary.instance(model_id))
	else:
		_build_primitives()
	# The plots have fixed footprints. Posts mark the level on either art path.
	for i: int in mini(level, 10):
		MeshKit.box(self, Vector3(0.18, 0.6, 0.18), Vector3(-SIZE / 2.0 + 0.3 + i * 0.7, 0.3, SIZE / 2.0 + 0.3), Palette.WOOD_DARK)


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
				MeshKit.box(self, Vector3(SIZE - 0.6, 0.25 + 0.04 * level, 0.5), Vector3(0, 0.2, -2.6 + i * 1.3), Color(0.84, 0.68, 0.25))
			if level >= 3:
				MeshKit.box(self, Vector3(1.2, 1.0, 1.0), Vector3(2.8, 0.5, 2.8), Palette.TIMBER)


var _flames: Array[MeshInstance3D] = []


## Burned plot: flickering placeholder fire (output 0 until repaired).
func _build_fire() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(field_type) + 7
	for i: int in 6:
		var p := Vector3(rng.randf_range(-2.5, 2.5), 0, rng.randf_range(-2.5, 2.5))
		var f: MeshInstance3D = MeshKit.cone(self, 0.6, 1.6, p + Vector3(0, 0.8, 0), Color(1.0, 0.45 + 0.1 * (i % 3), 0.1))
		var m: StandardMaterial3D = MeshKit.material(Color(1.0, 0.5, 0.1))
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		f.material_override = m
		_flames.append(f)


func _process(_delta: float) -> void:
	if _flames.is_empty():
		return
	var t: float = Time.get_ticks_msec() / 1000.0
	for i: int in _flames.size():
		var k: float = 0.75 + 0.35 * sin(t * 9.0 + float(i) * 1.7)
		_flames[i].scale = Vector3(1.0, k, 1.0)

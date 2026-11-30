class_name WonderModels
extends RefCounted
## Shared stage meshes. Construction adds actual floors and rooflines.

enum Stage { FOUNDATION, SCAFFOLD, HALF, COMPLETE }

const SCAFFOLD_AT := 1.0 / 3.0
const HALF_AT := 2.0 / 3.0
const ASHLAR := Color("#c6ba9c")
const SLATE := Color("#3b4c63")
const COPPER := Color("#487c73")
const MORTAR := Color("#7b7161")
static var _meshes: Dictionary[String, Mesh] = {}


static func stage_at(progress: float, done: bool) -> Stage:
	if done:
		return Stage.COMPLETE
	if progress >= HALF_AT:
		return Stage.HALF
	if progress >= SCAFFOLD_AT:
		return Stage.SCAFFOLD
	return Stage.FOUNDATION


static func mesh_for(wonder: String, stage: Stage, distant: bool) -> Mesh:
	var key: String = "%s:%d:%s" % [wonder, stage, distant]
	if not _meshes.has(key):
		var model := Node3D.new()
		populate(model, wonder, stage, distant)
		_meshes[key] = MeshKit.primitive_mesh(model)
		model.free()
	return _meshes[key]


static func populate(root: Node3D, wonder: String, stage: Stage, distant: bool = false) -> void:
	MeshKit.box(root, Vector3(17, 0.5, 15), Vector3(0, 0.25, 0), MORTAR)
	match wonder:
		"cathedral":
			_cathedral(root, stage, distant)
		"market_hall":
			_market(root, stage, distant)
		"citadel":
			_citadel(root, stage, distant)
	if stage in [Stage.SCAFFOLD, Stage.HALF]:
		_scaffold(root, 5.4 if stage == Stage.SCAFFOLD else 9.6, distant)


static func _cathedral(root: Node3D, stage: Stage, distant: bool) -> void:
	MeshKit.box(root, Vector3(7, 0.65, 12), Vector3(0, 0.75, 0), ASHLAR)
	MeshKit.box(root, Vector3(4, 0.72, 4), Vector3(0, 0.8, -6), ASHLAR)
	if stage == Stage.FOUNDATION:
		return
	var nave_height: float = 3.4 if stage == Stage.SCAFFOLD else 7.0
	var tower_height: float = [1.0, 5.5, 11.0, 15.0][stage]
	MeshKit.box(root, Vector3(7, nave_height, 11.6), Vector3(0, nave_height / 2.0, 0), ASHLAR)
	MeshKit.box(root, Vector3(4, tower_height, 4), Vector3(0, tower_height / 2.0, -6), Palette.PLASTER)
	if stage == Stage.COMPLETE:
		MeshKit.roof(root, Vector3(7.8, 3.9, 12.2), Vector3(0, nave_height, 0), SLATE, PI / 2.0)
		MeshKit.cone(root, 2.8, 7.2, Vector3(0, 18.6, -6), SLATE, 4)
		MeshKit.sphere(root, 0.44, Vector3(0, 22.2, -6), Color("#e5ba63"))
		MeshKit.box(root, Vector3(4.6, 0.45, 4.6), Vector3(0, 14.9, -6), ASHLAR)
	if distant:
		return
	for x: float in [-3.5, 3.5]:
		for z: float in [-4.1, -1.4, 1.4, 4.1]:
			MeshKit.box(root, Vector3(0.65, nave_height * 0.83, 0.58), Vector3(x, nave_height * 0.42, z), Palette.PLASTER)
	if stage >= Stage.HALF:
		var rose: MeshInstance3D = MeshKit.cylinder(root, 1.36, 0.22, Vector3(0, 5.42, 5.88), SLATE, 12)
		rose.rotation.x = PI / 2.0
		for i: int in 6:
			var angle: float = TAU * float(i) / 6.0
			MeshKit.sphere(root, 0.28, Vector3(cos(angle) * 0.75, 5.42 + sin(angle) * 0.75, 6.02), Color("#77a6b7"))
		MeshKit.box(root, Vector3(1.5, 2.6, 0.25), Vector3(0, 1.65, 5.92), Palette.WOOD_DARK)


static func _market(root: Node3D, stage: Stage, distant: bool) -> void:
	MeshKit.box(root, Vector3(14, 0.72, 8.0), Vector3(0, 0.77, 0), ASHLAR)
	if stage == Stage.FOUNDATION:
		for x: float in [-5.8, 0.0, 5.8]:
			MeshKit.box(root, Vector3(1.2, 0.5, 8.8), Vector3(x, 0.94, 0), MORTAR)
		return
	var height: float = 3.0 if stage == Stage.SCAFFOLD else 5.0
	for i: int in (3 if distant else 6):
		var x: float = lerpf(-6.1, 6.1, float(i) / (2.0 if distant else 5.0))
		for z: float in [-3.45, 3.45]:
			MeshKit.cylinder(root, 0.33, height, Vector3(x, 1.0 + height / 2.0, z), ASHLAR, 6)
			if not distant:
				MeshKit.box(root, Vector3(0.88, 0.25, 0.88), Vector3(x, height + 0.92, z), Palette.PLASTER)
	if stage >= Stage.HALF:
		MeshKit.box(root, Vector3(14.5, 0.9, 7.9), Vector3(0, 6.2, 0), Palette.TIMBER)
	if stage == Stage.COMPLETE:
		MeshKit.roof(root, Vector3(15.2, 3.4, 8.7), Vector3(0, 6.6, 0), Palette.ROOF_ORANGE)
		MeshKit.box(root, Vector3(2.6, 4.6, 2.6), Vector3(0, 9.7, 0), Palette.PLASTER)
		MeshKit.cone(root, 2.1, 2.9, Vector3(0, 13.4, 0), COPPER, 4)
		if not distant:
			for x: float in [-4.6, 0.0, 4.6]:
				MeshKit.box(root, Vector3(3.4, 0.16, 2.4), Vector3(x, 4.9, 4.5), COPPER if x == 0.0 else Palette.ROOF_TILE).rotation.x = 0.18


static func _citadel(root: Node3D, stage: Stage, distant: bool) -> void:
	MeshKit.box(root, Vector3(11, 0.85, 10), Vector3(0, 0.7, 0), Palette.STONE_DARK)
	var height: float = [1.1, 3.4, 7.0, 11.4][stage]
	if stage != Stage.FOUNDATION:
		MeshKit.box(root, Vector3(9.3, height, 8.8), Vector3(0, height / 2.0 + 0.4, 0), Palette.STONE)
	for x: float in [-5.0, 5.0]:
		for z: float in [-4.3, 4.3]:
			var tower: float = height * (1.18 if z < 0.0 else 1.02)
			MeshKit.cylinder(root, 1.75, tower, Vector3(x, tower / 2.0 + 0.4, z), MORTAR, 8)
			if stage == Stage.COMPLETE:
				MeshKit.cylinder(root, 2.02, 0.7, Vector3(x, tower + 0.55, z), ASHLAR, 8)
				MeshKit.cone(root, 2.08, 3.4, Vector3(x, tower + 2.6, z), SLATE, 8)
	if stage == Stage.COMPLETE:
		MeshKit.box(root, Vector3(10, 0.6, 9.3), Vector3(0, 11.7, 0), ASHLAR)
		for i: int in (3 if distant else 5):
			var x: float = lerpf(-4.2, 4.2, float(i) / (2.0 if distant else 4.0))
			for z: float in [-4.3, 4.3]:
				MeshKit.box(root, Vector3(1.05, 0.95, 0.75), Vector3(x, 12.3, z), ASHLAR)
	if stage >= Stage.HALF and not distant:
		MeshKit.box(root, Vector3(2.4, 3.25, 0.32), Vector3(0, 2.04, 4.46), Palette.WOOD_DARK)
		for x: float in [-2.7, 2.7]:
			MeshKit.box(root, Vector3(0.32, 1.45, 0.17), Vector3(x, 5.65, 4.47), SLATE)


static func _scaffold(root: Node3D, height: float, distant: bool) -> void:
	for x: float in [-7.0, 7.0]:
		for z: float in [-5.8, 5.8]:
			MeshKit.box(root, Vector3(0.28, height, 0.28), Vector3(x, height / 2.0, z), Palette.TIMBER)
		MeshKit.box(root, Vector3(0.75, 0.21, 11.8), Vector3(x, height * 0.72, 0), Palette.TIMBER)
	for z: float in [-5.8, 5.8]:
		MeshKit.box(root, Vector3(14.2, 0.25, 0.25), Vector3(0, height * 0.72, z), Palette.TIMBER)
		if not distant:
			MeshKit.box(root, Vector3(Vector2(14, height * 0.7).length(), 0.22, 0.24),
				Vector3(0, height * 0.36 + 0.12, z), Palette.WOOD_DARK).rotation.z = atan2(height * 0.7, 14.0)

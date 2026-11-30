class_name PlotDressing
extends RefCounted
## One shared, shadowless mesh for each type of plot. The footprint remains
## the same so buildings, workers, and construction can use their normal pads.

const RANGE: Array[float] = [0.0, 85.0, 125.0]
static var _meshes: Dictionary[String, Mesh] = {}


static func add(parent: Node3D, building: String, inside: bool) -> MeshInstance3D:
	var style: String = _style(building, inside)
	if not _meshes.has(style):
		_meshes[style] = _make_mesh(style)
	var detail := MeshInstance3D.new()
	detail.name = "PlotDressing"
	detail.mesh = _meshes[style]
	detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(detail)
	return detail


static func _style(building: String, inside: bool) -> String:
	match building:
		"":
			return "stakes" if inside else "fallow"
		"woodcutter", "sawmill":
			return "logs_inside" if inside else "logs"
		"quarry", "iron_mine", "stonemason", "foundry", "blacksmith":
			return "stone_inside" if inside else "stone"
		"farm":
			return "crops"
		"mill", "market", "storehouse":
			return "sacks_inside" if inside else "sacks"
		_:
			return "crates_inside" if inside else "crates"


static func _make_mesh(style: String) -> Mesh:
	var pieces := Node3D.new()
	var inside: bool = style.ends_with("_inside") or style == "stakes"
	var edge: float = 2.2 if inside else 3.55
	if not inside:
		_fence(pieces, -edge)
		if style != "fallow":
			_fence(pieces, edge)
	var stock: Vector3 = Vector3(edge - 0.5, 0.12, -edge + 0.5)
	match style.trim_suffix("_inside"):
		"fallow":
			for i: int in 6:
				var soil: Color = Color("#806548") if i % 2 == 0 else Color("#916f4a")
				MeshKit.box(pieces, Vector3(0.46, 0.07, 4.7 - 0.33 * (i % 3)),
					Vector3(-2.1 + i * 0.84, 0.16, 0.12 * (i % 2)), soil)
		"crops":
			for i: int in 5:
				MeshKit.box(pieces, Vector3(0.54, 0.09, 1.0), Vector3(-2.35 + i * 0.92, 0.15, 3.32), Palette.SOIL, 0.02)
			_sacks(pieces, stock)
		"logs":
			for i: int in 5:
				var log_piece: MeshInstance3D = MeshKit.cylinder(pieces, 0.18, 1.5,
					stock + Vector3((i % 3 - 1) * 0.38, 0.15 + 0.30 * floorf(i / 3.0), 0.0), Palette.TIMBER, 6)
				log_piece.rotation.x = PI / 2.0
		"stone":
			for i: int in 5:
				var size: float = 0.29 + 0.11 * (i % 3)
				MeshKit.box(pieces, Vector3(size, size * 0.82, size * 1.1),
					stock + Vector3((i % 3 - 1) * 0.52, size * 0.4, -0.42 * floorf(i / 3.0)),
					Palette.STONE.lerp(Palette.ROCK, 0.16 * i), i * 0.55)
		"sacks":
			_sacks(pieces, stock)
		"crates":
			for i: int in 2:
				var at: Vector3 = stock + Vector3(-0.54 * i, 0.21, 0.12 * i)
				MeshKit.box(pieces, Vector3(0.49, 0.42, 0.5), at, Palette.TIMBER, 0.18)
				MeshKit.box(pieces, Vector3(0.12, 0.44, 0.52), at, Palette.WOOD_DARK, 0.18)
		"stakes":
			for sign_dir: float in [-1.0, 1.0]:
				MeshKit.box(pieces, Vector3(0.10, 0.37, 0.10), Vector3(sign_dir * 1.35, 0.21, 0.94), Palette.TIMBER)
	var mesh: Mesh = MeshKit.primitive_mesh(pieces)
	pieces.free()
	return mesh


static func _sacks(pieces: Node3D, stock: Vector3) -> void:
	for i: int in 3:
		var sack: MeshInstance3D = MeshKit.sphere(pieces, 0.28, stock + Vector3(-0.43 * i, 0.20, 0.18 * (i % 2)), Color("#b99b67"))
		sack.scale.y = 1.15


static func _fence(pieces: Node3D, x: float) -> void:
	for z: float in [-2.65, -1.35, -0.05]:
		MeshKit.box(pieces, Vector3(0.17, 0.77, 0.17), Vector3(x, 0.40, z), Palette.WOOD_DARK)
	for y: float in [0.25, 0.57]:
		MeshKit.box(pieces, Vector3(0.12, 0.12, 2.66), Vector3(x, y, -1.35), Palette.TIMBER)

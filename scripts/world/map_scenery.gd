class_name MapScenery
extends RefCounted
## Primitive scenery for generated maps. All positions come from the layout.

const WATER := Color("#427f96")
const BANK := Color("#8a9673")
const HILL := Color("#697954")


static func build(parent: Node3D, data: Dictionary) -> void:
	var river: Dictionary = data.get("river", {})
	if not river.is_empty():
		var from: Vector3 = MapGen.point(river["from"])
		var to: Vector3 = MapGen.point(river["to"])
		var direction: Vector3 = (to - from).normalized()
		# The river continues beyond the roads and landmarks.
		var extent: float = float(data["extent"]) * 4.0
		var width: float = float(river["width"])
		_strip(parent, -direction * extent, direction * extent, width + 3.0, 0.012, BANK)
		_strip(parent, -direction * extent, direction * extent, width, 0.020, WATER)
	for tile: Dictionary in data.get("terrain_tiles", []):
		var p: Vector3 = MapGen.point(tile["pos"])
		var radius: float = float(tile["radius"])
		if tile["type"] == "hill":
			MeshKit.cylinder(parent, radius, radius * 0.5, p + Vector3.UP * radius * 0.25,
				HILL, 7, radius * 0.4)
		else:
			for i: int in 5:
				var angle: float = TAU * i / 5.0
				var ground: Vector3 = p + Vector3(cos(angle), 0, sin(angle)) * radius * 0.55
				MeshKit.cylinder(parent, 0.23, 2.2, ground + Vector3.UP * 1.1, Palette.WOOD_DARK, 5)
				MeshKit.cone(parent, 1.9, 4.5, ground + Vector3.UP * (3.3 + (i % 2) * 0.35), Palette.PINE, 6)
	for entry: Dictionary in data.get("landmarks", []):
		_landmark(parent, entry)


static func bridge(parent: Node3D, from: Vector3, to: Vector3) -> void:
	_strip(parent, from, to, 5.0, 0.07, Palette.TIMBER)
	var axis: Vector3 = (to - from).normalized().cross(Vector3.UP)
	for side: int in [-1, 1]:
		var offset: Vector3 = axis * 2.35 * side
		_strip(parent, from + offset, to + offset, 0.2, 0.7, Palette.WOOD_DARK)
		for fraction: float in [0.1, 0.5, 0.9]:
			MeshKit.box(parent, Vector3(0.26, 0.8, 0.26),
				from.lerp(to, fraction) + offset + Vector3.UP * 0.4, Palette.WOOD_DARK)


static func _strip(parent: Node3D, from: Vector3, to: Vector3, width: float,
		height: float, color: Color) -> void:
	var d: Vector3 = to - from
	MeshKit.box(parent, Vector3(width, 0.035, d.length()),
		(from + to) * 0.5 + Vector3.UP * height, color, atan2(d.x, d.z))


static func _landmark(parent: Node3D, entry: Dictionary) -> void:
	var model := Node3D.new()
	model.name = "Landmark_" + String(entry["id"])
	model.position = MapGen.point(entry["pos"])
	model.rotation.y = float(entry["yaw"])
	parent.add_child(model)
	match String(entry["id"]):
		"stones":
			for i: int in 6:
				var angle: float = i * TAU / 6.0
				var height: float = 2.7 + (i % 3) * 0.55
				var stone: MeshInstance3D = MeshKit.box(model, Vector3(1.2, height, 0.85),
					Vector3(cos(angle) * 4.4, height * 0.5, sin(angle) * 4.4), Palette.STONE, angle)
				stone.rotation.z = (i - 2.5) * 0.05
		"tower":
			MeshKit.cylinder(model, 3.2, 3.2, Vector3.UP * 1.6, Palette.STONE, 7)
			for i: int in 7:
				if i == 1 or i == 2:
					continue
				var angle: float = i * TAU / 7.0
				var height: float = 3.4 + (i % 3) * 1.1
				MeshKit.box(model, Vector3(1.1, height, 2.5),
					Vector3(cos(angle) * 2.6, 3.1 + height * 0.5, -sin(angle) * 2.6), Palette.STONE, angle)
		"mill":
			MeshKit.cylinder(model, 7.5, 2.4, Vector3.UP * 1.2, HILL, 9, 5.1)
			MeshKit.cylinder(model, 2.2, 4.8, Vector3.UP * 4.8, Palette.STONE, 8, 1.75)
			MeshKit.cone(model, 2.4, 2.4, Vector3.UP * 8.4, Palette.ROOF_TILE, 8)
			for i: int in 4:
				var angle: float = PI * 0.25 + i * TAU / 4.0
				var offset := Vector3(-sin(angle), cos(angle), 0.0)
				var blade: MeshInstance3D = MeshKit.box(model, Vector3(0.75, 3.3, 0.16),
					Vector3(0, 7.0, 2.25) + offset * 1.8, Color("#d5c39c"))
				blade.rotation.z = angle
		"shrine":
			MeshKit.cylinder(model, 8.0, 0.05, Vector3.UP * 0.025, WATER, 13)
			MeshKit.cylinder(model, 3.3, 0.32, Vector3.UP * 0.16, BANK, 9)
			MeshKit.box(model, Vector3(4.1, 0.35, 2.4), Vector3(0, 0.18, 5.4), Palette.STONE)
			MeshKit.box(model, Vector3(3.5, 1.6, 2.7), Vector3(0, 1.1, 0), Palette.STONE)
			MeshKit.roof(model, Vector3(4.6, 1.4, 3.8), Vector3(0, 2.5, 0), Palette.ROOF_TILE)

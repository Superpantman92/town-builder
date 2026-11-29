extends Node3D
## The Lumbria Exchange: a paved market square with striped stalls.

const AWNINGS: Array[Color] = [
	Color(0.8, 0.25, 0.2), Color(0.25, 0.5, 0.8), Color(0.9, 0.75, 0.25),
	Color(0.3, 0.65, 0.35), Color(0.75, 0.4, 0.7), Color(0.9, 0.55, 0.2),
]


func _ready() -> void:
	MeshKit.cylinder(self, 13.0, 0.15, Vector3(0, 0.08, 0), Color(0.72, 0.68, 0.6), 10)
	MeshKit.cylinder(self, 1.8, 0.9, Vector3(0, 0.6, 0), Palette.STONE, 8)
	MeshKit.cylinder(self, 1.4, 0.1, Vector3(0, 1.05, 0), Color(0.35, 0.55, 0.8), 8)
	MeshKit.cylinder(self, 0.2, 5.0, Vector3(0, 2.5, 0), Palette.WOOD_DARK, 6)
	MeshKit.box(self, Vector3(2.0, 1.2, 0.08), Vector3(1.0, 4.4, 0), Color(0.9, 0.75, 0.3))
	for i: int in AWNINGS.size():
		var a: float = TAU * i / AWNINGS.size()
		var p := Vector3(sin(a), 0, cos(a)) * 8.0
		MeshKit.box(self, Vector3(2.6, 1.0, 1.6), p + Vector3(0, 0.5, 0), Palette.TIMBER, a)
		for s: int in [-1, 1]:
			MeshKit.box(self, Vector3(0.15, 2.4, 0.15), p + Vector3(s * 1.2, 1.2, 0).rotated(Vector3.UP, a), Palette.WOOD_DARK, a)
		MeshKit.roof(self, Vector3(3.0, 0.8, 2.0), p + Vector3(0, 2.7, 0), AWNINGS[i], a)
		MeshKit.box(self, Vector3(0.6, 0.5, 0.6), p + Vector3(0.6, 1.25, 0.2).rotated(Vector3.UP, a), Palette.WHEAT if i % 2 == 0 else Palette.ROCK, a)
	var label := Label3D.new()
	label.text = "Lumbria Exchange"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.09
	label.font_size = 40
	label.outline_size = 8
	label.no_depth_test = true
	label.modulate = Color(1.0, 0.9, 0.6)
	label.position = Vector3(0, 10, 0)
	add_child(label)

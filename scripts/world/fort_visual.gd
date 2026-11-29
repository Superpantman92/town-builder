extends Node3D
## Neutral fort: a small square walled keep at a crossroads.

@export var display_name: String = "Fort"


func _ready() -> void:
	var half: float = 7.0
	var h: float = 3.2
	for i: int in 4:
		var a: float = TAU * i / 4.0
		var n := Vector3(sin(a), 0, cos(a))
		MeshKit.box(self, Vector3(half * 2.0, h, 1.0), n * half + Vector3(0, h / 2.0, 0), Palette.STONE, a)
		var c: Vector3 = Vector3(sin(a + PI / 4.0), 0, cos(a + PI / 4.0)) * half * sqrt(2.0)
		MeshKit.box(self, Vector3(2.2, h + 1.6, 2.2), c + Vector3(0, (h + 1.6) / 2.0, 0), Palette.STONE)
		MeshKit.box(self, Vector3(2.6, 0.4, 2.6), c + Vector3(0, h + 1.8, 0), Palette.STONE_DARK)
	MeshKit.box(self, Vector3(4.5, 6.0, 4.5), Vector3(0, 3.0, 0), Palette.STONE_DARK)
	MeshKit.box(self, Vector3(5.0, 0.6, 5.0), Vector3(0, 6.3, 0), Palette.STONE)
	MeshKit.banner(self, Vector3(0, 6.6, 0), Palette.NEUTRAL, 3.0)
	var label := Label3D.new()
	label.text = display_name
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.09
	label.font_size = 32
	label.outline_size = 7
	label.no_depth_test = true
	label.position = Vector3(0, 11, 0)
	add_child(label)

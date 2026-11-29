extends Node3D
## Timber house with a tiled roof. Placeholder for a .glb model.

@export var roof_color: Color = Palette.ROOF_TILE


func _ready() -> void:
	MeshKit.box(self, Vector3(3.0, 2.0, 2.4), Vector3(0, 1.0, 0), Palette.PLASTER)
	MeshKit.box(self, Vector3(3.1, 0.25, 2.5), Vector3(0, 2.0, 0), Palette.TIMBER)
	MeshKit.box(self, Vector3(0.7, 1.2, 0.1), Vector3(0, 0.6, 1.22), Palette.WOOD_DARK)
	MeshKit.roof(self, Vector3(3.4, 1.5, 2.8), Vector3(0, 2.85, 0), roof_color)

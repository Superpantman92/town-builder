extends Node3D
## Placeholder army on the map: a banner and a few chunky soldiers in the
## owner's colour, plus a floating label (owner, size, ETA).

const FIGURES := 5

var army_id: int = -1
var color: Color = Color.WHITE
var _label: Label3D


func _ready() -> void:
	for i: int in FIGURES:
		var fig := Node3D.new()
		fig.position = Vector3((i % 3 - 1) * 1.1, 0, (i / 3) * 1.2 - 0.4)
		add_child(fig)
		MeshKit.box(fig, Vector3(0.7, 0.9, 0.45), Vector3(0, 0.75, 0), color)
		MeshKit.sphere(fig, 0.3, Vector3(0, 1.45, 0), Palette.PLASTER)
		MeshKit.box(fig, Vector3(0.12, 0.6, 0.5), Vector3(0.42, 0.8, 0), Palette.WOOD_DARK)
		MeshKit.box(fig, Vector3(0.25, 0.5, 0.25), Vector3(0, 0.25, 0), Palette.WOOD_DARK)
	MeshKit.banner(self, Vector3(-0.3, 0, -1.2), color, 3.2)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.06
	_label.font_size = 32
	_label.outline_size = 7
	_label.no_depth_test = true
	_label.position = Vector3(0, 4.6, 0)
	add_child(_label)


func sync(a: Army) -> void:
	var prev: Vector3 = position
	position = a.position(Game.roads)
	var d: Vector3 = position - prev
	if d.length() > 0.001:
		rotation.y = atan2(d.x, d.z)
	_label.text = "%s · %d · %s" % [Game.owner_name(a.owner), a.size(), Game.format_clock(ceilf(a.eta()))]

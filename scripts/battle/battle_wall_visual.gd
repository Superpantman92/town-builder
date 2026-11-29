extends Node3D
## Grey crenellated town wall with square towers and a gatehouse for town
## battles. The gate and wall darken, crack and finally break at HP thresholds.

const HEIGHT := 3.0

var width: float = 44.0
var gate_half: float = 2.5
var _gate: Node3D
var _gate_door: MeshInstance3D
var _segments: Array[MeshInstance3D] = []
var _rubble: Node3D
var _gate_state: int = -1
var _wall_state: int = -1


func build(p_width: float, p_gate_half: float) -> void:
	width = p_width
	gate_half = p_gate_half
	var half: float = width * 0.5
	for side: float in [-1.0, 1.0]:
		var x0: float = gate_half + 1.5
		var len: float = half - x0
		var seg: MeshInstance3D = MeshKit.box(self, Vector3(len, HEIGHT, 2.0), Vector3(side * (x0 + len * 0.5), HEIGHT * 0.5, 0), Palette.STONE)
		_segments.append(seg)
		var n: int = int(len / 1.4)
		for i: int in n:
			MeshKit.box(self, Vector3(0.7, 0.6, 0.5), Vector3(side * (x0 + 0.5 + i * 1.4), HEIGHT + 0.3, 0.8), Palette.STONE)
		# Square corner tower.
		MeshKit.box(self, Vector3(3.2, HEIGHT + 2.2, 3.2), Vector3(side * (half + 1.0), (HEIGHT + 2.2) * 0.5, 0), Palette.STONE_DARK)
		for c: int in 4:
			MeshKit.box(self, Vector3(0.7, 0.7, 0.7), Vector3(side * (half + 1.0) + (c % 2 - 0.5) * 2.4, HEIGHT + 2.55, (c / 2 - 0.5) * 2.4), Palette.STONE_DARK)
	# Gatehouse: two towers and an arch over the gate.
	_gate = Node3D.new()
	add_child(_gate)
	for side: float in [-1.0, 1.0]:
		MeshKit.box(_gate, Vector3(2.6, HEIGHT + 2.8, 3.0), Vector3(side * (gate_half + 0.9), (HEIGHT + 2.8) * 0.5, 0), Palette.STONE_DARK)
		MeshKit.banner(_gate, Vector3(side * (gate_half + 0.9), HEIGHT + 2.8, 0), Color(0.75, 0.2, 0.15), 2.0)
	MeshKit.box(_gate, Vector3(gate_half * 2.0, 1.4, 3.0), Vector3(0, HEIGHT + 0.6, 0), Palette.STONE_DARK)
	_gate_door = MeshKit.box(_gate, Vector3(gate_half * 2.0, HEIGHT - 0.1, 0.5), Vector3(0, (HEIGHT - 0.1) * 0.5, 0.6), Palette.WOOD_DARK)
	_rubble = Node3D.new()
	add_child(_rubble)
	for i: int in 6:
		MeshKit.box(_rubble, Vector3(0.8, 0.4, 0.6), Vector3(-gate_half + 0.5 + i * 0.8, 0.2, 1.4 + (i % 2) * 0.6), Palette.STONE_DARK, i * 0.7)
	_rubble.visible = false


## Updates the cracked / broken look from the sim's HP shares.
func show_hp(gate_share: float, wall_share: float) -> void:
	var gs: int = 0 if gate_share > 0.66 else (1 if gate_share > 0.33 else (2 if gate_share > 0.0 else 3))
	if gs != _gate_state:
		_gate_state = gs
		_gate_door.visible = gs < 3
		_rubble.visible = gs == 3
		_gate_door.material_override = MeshKit.material(Palette.WOOD_DARK.darkened(0.2 * gs))
		_gate_door.rotation.z = [0.0, 0.04, -0.12, 0.0][gs]
		_gate_door.scale.y = [1.0, 0.95, 0.75, 1.0][gs]
	var ws: int = 0 if wall_share > 0.66 else (1 if wall_share > 0.33 else 2)
	if ws != _wall_state:
		_wall_state = ws
		for seg: MeshInstance3D in _segments:
			seg.material_override = MeshKit.material(Palette.STONE.darkened(0.15 * ws))

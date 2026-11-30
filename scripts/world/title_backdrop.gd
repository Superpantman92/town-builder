extends Node3D
## A small town vignette built from the same art as the match. It owns no match state.

const BUILDING := preload("res://scenes/art/building.tscn")
const PINE := preload("res://scenes/art/pine_tree.tscn")
const BANNER_COLOR := Color("#254977")
const CAMERA_SPEED := 0.09

var camera: Camera3D
var _environment: Environment
var _sun: DirectionalLight3D
var _time: float = 0.0
var _banners: Array[MeshInstance3D] = []


func _ready() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#8D9B95")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#E0E9FF")
	environment.environment.ambient_light_energy = 0.50
	_environment = environment.environment
	add_child(environment)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-28, -35, 0)
	_sun.light_color = Color("#FFD9A0")
	_sun.light_energy = 1.15
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 105.0
	add_child(_sun)
	Settings.changed.connect(_apply_lighting)
	_apply_lighting()
	MeshKit.box(self, Vector3(340, 1, 340), Vector3(0, -0.5, 0), Palette.GRASS.darkened(0.15))
	MeshKit.box(self, Vector3(4.0, 0.04, 100), Vector3(0, 0.02, 60), Palette.ROAD)
	MeshKit.cylinder(self, 17.8, 0.06, Vector3(0, 0.03, 0), Color("#938360"), 12)
	camera = Camera3D.new()
	camera.fov = 46.0
	add_child(camera)
	camera.current = true
	get_viewport().size_changed.connect(_place_camera)
	_place_camera()
	_building("town_hall", Vector3(0, 0, -3), 3)
	_building("watchtower", Vector3(9, 0, -7), 2)
	_building("military", Vector3(-9, 0, -4), 2)
	_building("foundry", Vector3(7, 0, 3), 1, true)
	_building("blacksmith", Vector3(-7, 0, 5), 1, true)
	_building("market", Vector3(5, 0, 10))
	_building("storehouse", Vector3(-6, 0, 11))
	_building("mill", Vector3(15, 0, 24), 1, true)
	_building("farm", Vector3(10, 0, 27))
	_build_walls()
	_scatter_pines()


func _apply_lighting() -> void:
	Atmosphere.apply_presentation(_environment, _sun, true)
	_sun.shadow_enabled = Settings.shadows_enabled()


func _building(id: String, at: Vector3, level: int = 1, smoke: bool = false) -> void:
	var building: Node3D = BUILDING.instantiate()
	building.set("building_id", id)
	building.set("level", level)
	building.set("banner_color", BANNER_COLOR)
	building.set("producing", smoke)
	building.position = at
	add_child(building)


func _build_walls() -> void:
	var gate: Node3D = ModelLibrary.instance("wall_gate_t2")
	gate.position = Vector3(0, 0, 17)
	add_child(gate)
	for i: int in range(1, 12):
		var angle: float = TAU * i / 12.0
		var wall: Node3D = ModelLibrary.instance("wall_segment_t2")
		wall.position = Vector3(sin(angle) * 17, 0, cos(angle) * 17)
		wall.rotation.y = angle
		wall.scale.x = 1.7
		add_child(wall)
	for i: int in [-1, 1]:
		var tower: Node3D = ModelLibrary.instance("wall_tower_t2")
		tower.position = Vector3(i * 7.0, 0, 16)
		add_child(tower)
		var pole: Vector3 = tower.position + Vector3.UP * 4.5
		MeshKit.cylinder(self, 0.07, 2.2, pole + Vector3.UP * 1.1, Palette.WOOD_DARK, 5)
		_banners.append(MeshKit.box(self, Vector3(1.2, 0.85, 0.06), pole + Vector3(0.6, 1.62, 0), BANNER_COLOR))


func _scatter_pines() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 183
	for i: int in 45:
		var angle: float = rng.randf_range(0.75, TAU - 0.65)
		var radius: float = rng.randf_range(25, 83)
		var pine: Node3D = PINE.instantiate()
		pine.position = Vector3(sin(angle) * radius, 0, cos(angle) * radius)
		pine.scale *= rng.randf_range(0.85, 2.2)
		add_child(pine)


func _process(delta: float) -> void:
	if Settings.reduce_motion:
		return
	_time += delta
	_place_camera()
	for i: int in _banners.size():
		_banners[i].rotation.y = sin(_time * 1.9 + i) * 0.23


func _place_camera() -> void:
	var angle: float = 0.48 + sin(_time * CAMERA_SPEED) * 0.20
	var radial := Vector3(sin(angle), 0, cos(angle))
	camera.position = radial * 58.0 + Vector3.UP * 29.0
	# Offset the skyline into the open part of the title screen.
	var right := Vector3(radial.z, 0, -radial.x)
	var shift: float = 14.0 if get_viewport().get_visible_rect().size.aspect() >= 1.25 else 0.0
	camera.look_at(Vector3.UP * 2.0 - right * shift)

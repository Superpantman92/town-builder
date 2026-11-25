class_name CombatFeedback
extends Node3D
## Shared hit flash, impact audio, and optional floating HP bar.

const HIT_SOUND: AudioStream = preload("res://assets/audio/tree_thud.wav")
const FLASH_COLOR: Color = Color(1.0, 0.60, 0.35, 0.68)
const BAR_SIZE: Vector2i = Vector2i(160, 16)
const BAR_FILL: Color = Color(1.0, 0.36, 0.23)
const BAR_EMPTY: Color = Color(0.13, 0.08, 0.07)
const FLASH_SECONDS: float = 0.12

var _health: Health
var _meshes: Array[Node]
var _bar: Sprite3D
var _bar_gradient: Gradient
var _sound: AudioStreamPlayer3D
var _flash: Tween


func _init(health: Health, model: Node3D, bar_height: float = 0.0) -> void:
	name = "CombatFeedback"
	_health = health
	_meshes = model.find_children("*", "MeshInstance3D", true, false)
	if bar_height > 0.0:
		_make_bar(bar_height)
		health.changed.connect(_update_bar)
		_update_bar(health.hp)

	_sound = AudioStreamPlayer3D.new()
	_sound.stream = HIT_SOUND
	_sound.volume_db = -16.0
	_sound.pitch_scale = 1.35
	_sound.unit_size = 2.0
	_sound.max_distance = 25.0
	add_child(_sound)
	health.damaged.connect(_on_damaged)


func _make_bar(height: float) -> void:
	# One billboard with a hard edge between the filled and empty regions.
	_bar_gradient = Gradient.new()
	_bar_gradient.colors = PackedColorArray([BAR_FILL, BAR_EMPTY])
	_bar_gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.width = BAR_SIZE.x
	texture.height = BAR_SIZE.y
	texture.gradient = _bar_gradient
	_bar = Sprite3D.new()
	_bar.name = "HealthBar"
	_bar.position.y = height
	_bar.texture = texture
	_bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bar.pixel_size = 0.005
	add_child(_bar)


func _update_bar(hp: int) -> void:
	_bar.visible = hp > 0 and hp < _health.max_hp
	if _bar.visible:
		_bar_gradient.set_offset(1, float(hp) / _health.max_hp)


func _on_damaged() -> void:
	if DisplayServer.get_name() != "headless":
		_sound.play()
	if _flash != null:
		_flash.kill()
	_set_overlay(BuildPalette.material(FLASH_COLOR))
	_flash = create_tween()
	_flash.tween_interval(FLASH_SECONDS)
	_flash.tween_callback(_set_overlay.bind(null))


func _set_overlay(material: Material) -> void:
	for node: Node in _meshes:
		(node as MeshInstance3D).material_overlay = material

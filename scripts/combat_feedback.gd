class_name CombatFeedback
extends Node3D
## Shared hit flash, impact audio, and optional floating HP bar.

const HIT_SOUND: AudioStream = preload("res://assets/audio/tree_thud.wav")
const FLASH_COLOR: Color = Color(1.0, 0.60, 0.35, 0.68)
const BAR_SIZE: Vector2i = Vector2i(160, 16)
const BAR_BORDER: int = 3
const FLASH_SECONDS: float = 0.12

static var _bar_texture: ImageTexture

var _health: Health
var _meshes: Array[Node]
var _bar: Sprite3D
var _fill: Sprite3D
var _sound: AudioStreamPlayer3D
var _flash: Tween


func _init(health: Health, model: Node3D, bar_height: float = 0.0) -> void:
	_health = health
	_meshes = model.find_children("*", "MeshInstance3D", true, false)
	if bar_height > 0.0:
		_bar = _make_bar(Color(0.13, 0.08, 0.07))
		_bar.position.y = bar_height
		add_child(_bar)
		_fill = _make_bar(Color(1.0, 0.36, 0.23))
		_fill.offset += Vector2.ONE * BAR_BORDER
		_fill.render_priority = 1
		_bar.add_child(_fill)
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


static func _make_bar(color: Color) -> Sprite3D:
	if _bar_texture == null:
		var white: Image = Image.create_empty(BAR_SIZE.x, BAR_SIZE.y, false, Image.FORMAT_RGBA8)
		white.fill(Color.WHITE)
		_bar_texture = ImageTexture.create_from_image(white)
	var sprite: Sprite3D = Sprite3D.new()
	sprite.texture = _bar_texture
	sprite.modulate = color
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = 0.005
	sprite.centered = false
	sprite.offset = -Vector2(BAR_SIZE) * 0.5
	sprite.region_enabled = true
	sprite.region_rect = Rect2(Vector2.ZERO, Vector2(BAR_SIZE))
	return sprite


func _update_bar(hp: int) -> void:
	_bar.visible = hp > 0 and hp < _health.max_hp
	var ratio: float = float(hp) / _health.max_hp
	_fill.region_rect.size = Vector2((BAR_SIZE.x - 2 * BAR_BORDER) * ratio, BAR_SIZE.y - 2 * BAR_BORDER)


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

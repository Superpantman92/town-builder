extends Node3D
## Main menu: title over the map with a slowly orbiting camera; New game
## (Easy / Normal / Hard), How to play, Stress test (FPS debug), Quit (hidden on web).

const MAIN_SCENE := "res://scenes/main.tscn"
const MapBuilder := preload("res://scripts/world/map_builder.gd")
const HowToPlay := preload("res://scripts/ui/how_to_play.gd")

var _camera: Camera3D
var _angle: float = 0.0
var _how: PanelContainer
var _difficulty: OptionButton


func _ready() -> void:
	Game.paused = true
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.68, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 0.95, 0.85)
	env.environment.ambient_light_energy = 0.4
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var world := Node3D.new()
	world.set_script(MapBuilder)
	add_child(world)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_camera.far = 1000.0
	add_child(_camera)
	_camera.current = true
	_place_camera()
	_build_ui()


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var box := VBoxContainer.new()
	box.name = "Menu"
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.2
	box.offset_left = -220
	box.offset_right = 220
	box.add_theme_constant_override("separation", 10)
	ui.add_child(box)
	var title := Label.new()
	title.text = "Lumbria: Crowns & Roads"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_constant_override("outline_size", 8)
	title.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.05))
	box.add_child(title)
	_difficulty = OptionButton.new()
	_difficulty.name = "Difficulty"
	for d: String in ["Easy", "Normal", "Hard"]:
		_difficulty.add_item(d)
	_difficulty.select(1)
	_difficulty.tooltip_text = "AI production x0.8 / x1.0 / x1.25"
	box.add_child(_difficulty)
	_button(box, "NewGame", "New game", "Start a match against the Baron, the Warlord and the Merchant", start_game)
	_button(box, "HowToPlayButton", "How to play", "The rules in one page", func() -> void: _how.show())
	_button(box, "StressTest", "Stress test", "Debug: 300 soldiers fight a wall assault on the map, FPS logged to the console (also ?stress=1)", start_stress_test)
	var quit := _button(box, "Quit", "Quit", "Close the game", func() -> void: get_tree().quit())
	quit.visible = not OS.has_feature("web")
	_how = HowToPlay.new()
	_how.anchor_left = 0.5
	_how.anchor_right = 0.5
	_how.anchor_top = 0.08
	_how.offset_left = -320
	_how.offset_right = 320
	_how.hide()
	ui.add_child(_how)


func _button(parent: Control, n: String, text: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func difficulty() -> String:
	return ["easy", "normal", "hard"][maxi(_difficulty.selected, 0)]


func start_game() -> void:
	Game.new_game(-1, difficulty())
	Game.stress_test = false
	Game.paused = false
	get_tree().change_scene_to_file(MAIN_SCENE)


## Debug: a match that opens with a 300-unit battle and logs FPS (docs 1.7).
func start_stress_test() -> void:
	Game.new_game(-1, difficulty())
	Game.stress_test = true
	Game.paused = false
	get_tree().change_scene_to_file(MAIN_SCENE)


func _process(delta: float) -> void:
	_angle += delta * 0.05
	_place_camera()


func _place_camera() -> void:
	_camera.position = Vector3(cos(_angle) * 170.0, 110.0, sin(_angle) * 170.0)
	_camera.look_at(Vector3.ZERO, Vector3.UP)

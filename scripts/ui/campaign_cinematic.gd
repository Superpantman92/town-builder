class_name CampaignCinematic
extends CanvasLayer
## Short camera moves over the actual mission terrain. Match time is held until
## the player dismisses the briefing or the shot finishes.

signal finished(victory: bool)

const INTRO_SECONDS := 8.0
const OUTRO_SECONDS := 6.0

var rig: CameraRig
var hud: CanvasLayer
var active: bool = false
var _victory: bool
var _was_paused: bool
var _hud_was_visible: bool
var _elapsed: float
var _positions: Array[Vector3] = []
var _look_points: Array[Vector3] = []
var _root: Control
var _panel: PanelContainer
var _heading: Label
var _speaker: Label
var _narration: Label
var _portrait: TextureRect
var _skip: Button


func _ready() -> void:
	name = "CampaignCinematic"
	layer = 19
	_root = Control.new()
	_root.theme = UiTheme.get_theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -22.0
	_panel.offset_top = -22.0
	_root.add_child(_panel)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	_panel.add_child(body)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(68, 68)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(_portrait)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(lines)
	_heading = Label.new()
	_heading.theme_type_variation = "Heading"
	_heading.add_theme_font_size_override("font_size", 23)
	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(_heading)
	_speaker = Label.new()
	_speaker.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
	lines.add_child(_speaker)
	_narration = Label.new()
	_narration.name = "Narration"
	_narration.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_narration.add_theme_font_size_override("font_size", 15)
	lines.add_child(_narration)
	_skip = Button.new()
	_skip.name = "SkipCinematic"
	_skip.theme_type_variation = "GoldButton"
	_skip.size_flags_horizontal = Control.SIZE_SHRINK_END
	_skip.pressed.connect(skip)
	lines.add_child(_skip)
	_root.resized.connect(_fit)
	_fit()
	_root.hide()
	set_process(false)


func _fit() -> void:
	var half_width: float = clampf(_root.size.x * 0.5 - 12.0, 1.0, 350.0)
	_panel.offset_left = -half_width
	_panel.offset_right = half_width
	_portrait.visible = _root.size.x >= 510.0


func play(mission: Dictionary, victory: bool) -> bool:
	if active or mission.is_empty() or Game.campaign.story_skipped or Settings.reduce_motion or not rig.begin_presentation():
		return false
	active = true
	_victory = victory
	_elapsed = 0.0
	_was_paused = Game.paused
	_hud_was_visible = hud.visible
	Game.paused = true
	Game.speed_changed.emit(Game.speed)
	hud.hide()
	_heading.text = "Mission complete" if victory else String(mission["name"])
	_speaker.text = Game.owner_name(String(mission["lord"]))
	_portrait.texture = CampaignMap.portrait_of(String(mission["lord"]))
	_narration.text = String(mission["story"]["victory"]) if victory else String(mission["briefing"])
	_skip.text = "Skip to results" if victory else "Skip intro"
	_root.show()
	UiMotion.fade_in(_panel)
	_skip.grab_focus()
	if victory:
		_plan_outro()
	else:
		_plan_intro(String(mission["id"]))
	set_process(true)
	_pose(0.0)
	return true


func _plan_intro(mission: String) -> void:
	var home: Vector3 = Game.roads.position_of(Game.player_town_id())
	var feature: Vector3 = home.lerp(Game.roads.position_of("exchange"), 0.55)
	match mission:
		"ashford_rises":
			feature = _near_crossing(home, "bridge", feature)
		"a_price_for_timber":
			feature = Game.roads.position_of("exchange")
		"the_high_passes":
			feature = _near_crossing(home, "pass", feature)
		"fires_at_the_ford":
			feature = _near_crossing(home, "ford", feature)
		"ink_and_iron":
			feature = Game.roads.position_of("fort_west")
		"road_to_the_crown":
			feature = Game.roads.position_of("exchange")
	var from_home: Vector3 = (feature - home).normalized()
	if from_home.is_zero_approx():
		from_home = Vector3.FORWARD
	var flank: Vector3 = Vector3.UP.cross(from_home)
	var middle: Vector3 = feature.lerp(home, 0.52)
	_positions = [feature + from_home * 48.0 + flank * 33.0 + Vector3.UP * 49.0,
		middle - flank * 42.0 + Vector3.UP * 37.0, rig.camera.global_position]
	_look_points = [feature + Vector3.UP * 2.0, middle.lerp(home, 0.48) + Vector3.UP * 4.0, rig.global_position]


func _plan_outro() -> void:
	var held: Array[Vector3] = []
	for id: String in Game.town_order:
		if Game.town(id).owner == Game.PLAYER_TOWN:
			held.append(Game.roads.position_of(id))
	for id: String in Game.forts:
		if Game.site(id).owner == Game.PLAYER_TOWN:
			held.append(Game.roads.position_of(id))
	var realm: Vector3 = Vector3.ZERO
	for at: Vector3 in held:
		realm += at
	realm /= maxf(1.0, held.size())
	var radius: float = 56.0
	for at: Vector3 in held:
		radius = maxf(radius, realm.distance_to(at) * 1.28)
	var target: Vector3 = realm + Vector3.UP * 3.0
	_positions = [realm + Vector3(-0.87, 0.62, 0.44) * radius,
		realm + Vector3(-0.24, 0.79, 1.0) * radius, realm + Vector3(0.55, 0.91, 0.8) * radius]
	_look_points = [target, target, target]


static func _near_crossing(home: Vector3, terrain: String, fallback: Vector3) -> Vector3:
	var best: float = INF
	for edge: Array in Game.roads.edges:
		if Terrain.route_type(edge[0], edge[1], Game.roads) != terrain:
			continue
		var a: Vector3 = Game.roads.position_of(edge[0])
		var b: Vector3 = Game.roads.position_of(edge[1])
		var center: Vector3 = a.lerp(b, 0.5)
		if terrain in ["bridge", "ford"]:
			var crossing: Array[Vector3] = MapScenery.river_crossing(a, b, Game.map_data.get("river", {}))
			if not crossing.is_empty():
				center = crossing[0].lerp(crossing[1], 0.5)
		var distance: float = home.distance_squared_to(center)
		if distance < best:
			best = distance
			fallback = center
	return fallback


func _process(delta: float) -> void:
	if not active:
		return
	_elapsed += delta
	var duration: float = OUTRO_SECONDS if _victory else INTRO_SECONDS
	if _elapsed >= duration or Settings.reduce_motion:
		skip()
		return
	_pose(smoothstep(0.0, duration, _elapsed))


func _pose(progress: float) -> void:
	var camera: Camera3D = rig.camera
	camera.global_position = _along(_positions, progress)
	camera.look_at(_along(_look_points, progress))
	camera.fov = 55.0 if _victory else lerpf(50.0, 30.0, progress)


static func _along(points: Array[Vector3], progress: float) -> Vector3:
	var segment: int = mini(floori(progress * 2.0), 1)
	return points[segment].cubic_interpolate(points[segment + 1],
		points[maxi(0, segment - 1)], points[mini(2, segment + 2)], progress * 2.0 - segment)


func _input(event: InputEvent) -> void:
	if active and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		skip()
		get_viewport().set_input_as_handled()


func skip() -> void:
	if not active:
		return
	active = false
	set_process(false)
	_root.hide()
	rig.end_presentation()
	hud.visible = _hud_was_visible
	if not Game.match_over:
		Game.paused = _was_paused
	Game.speed_changed.emit(Game.speed)
	finished.emit(_victory)

class_name CampaignMap
extends ScreenPanel

signal mission_requested(id: String, skip_story: bool)

const PORTRAITS := preload("res://assets/portraits/campaign_lords.webp")
const PORTRAIT_ORDER := ["baron", "warlord", "merchant"]
const MENU_SCENE := "res://scenes/menu.tscn"
const MAP_ROUTE := "@map"

## Set when returning from a result screen. Consumed by the title scene.
static var title_destination: String = ""

var _briefing: String = ""
var _skip_story: bool = false


func _init() -> void:
	super(String(Defs.campaign["title"]), Vector2(740, 420))
	name = "CampaignMap"


func open() -> void:
	show_map()
	super.open()


func open_from_result(route: String, skip_story: bool) -> void:
	_skip_story = skip_story
	open()
	if route != MAP_ROUTE:
		show_briefing(route)


func show_map() -> void:
	_briefing = ""
	_clear()
	title_label.text = String(Defs.campaign["title"])
	UiAccessibility.set_tip(close_button, "Back to title (Esc)")
	fit()
	var board := RouteBoard.new()
	board.name = "MissionRoute"
	board.configure(CampaignProgress.read())
	board.selected.connect(show_briefing)
	content.add_child(board)


func show_briefing(id: String) -> void:
	if not CampaignProgress.unlocked(id, CampaignProgress.read()):
		return
	var mission: Dictionary = Campaign.mission(id)
	_briefing = id
	_clear()
	title_label.text = String(mission["name"])
	UiAccessibility.set_tip(close_button, "Back to mission map (Esc)")
	fit()
	var intro := HBoxContainer.new()
	intro.add_theme_constant_override("separation", UiTheme.GAP)
	content.add_child(intro)
	var portrait := TextureRect.new()
	portrait.name = "LordPortrait"
	portrait.texture = portrait_of(String(mission["lord"]))
	portrait.custom_minimum_size = Vector2(96, 96)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	intro.add_child(portrait)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro.add_child(lines)
	var lord: Label = add_heading(Game.owner_name(String(mission["lord"])))
	lord.reparent(lines)
	var briefing: Label = add_text(String(mission["briefing"]), 16)
	briefing.reparent(lines)
	add_heading("Objectives")
	for goal: Dictionary in mission["goals"]:
		add_text(String(goal["text"]))
	for goal: Dictionary in mission.get("bonus", []):
		var bonus: Label = add_text("Bonus star · " + String(goal["text"]))
		bonus.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
	var limit: int = int(mission.get("time_limit_s", 0))
	if limit > 0:
		add_text("Time limit · %s" % Game.format_clock(limit))
	var skip := CheckBox.new()
	skip.name = "SkipLordStory"
	skip.text = "Skip story"
	UiAccessibility.set_tip(skip, "Skip mission cinematics and lord messages.")
	skip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	skip.button_pressed = _skip_story
	skip.toggled.connect(func(on: bool) -> void: _skip_story = on)
	content.add_child(skip)
	var launch := Button.new()
	launch.name = "StartMission"
	launch.text = "Begin mission"
	launch.theme_type_variation = "BigGold"
	launch.size_flags_horizontal = Control.SIZE_SHRINK_END
	launch.custom_minimum_size.y = 44
	launch.pressed.connect(func() -> void: mission_requested.emit(id, _skip_story))
	content.add_child(launch)


func fit() -> void:
	if is_inside_tree():
		wanted.y = 540.0 if _briefing.is_empty() and get_viewport_rect().size.x < 565.0 else 420.0
	super.fit()


func close() -> void:
	if _briefing != "":
		show_map()
	else:
		super.close()


func _clear() -> void:
	for node: Node in content.get_children():
		content.remove_child(node)
		node.queue_free()
	scroll.set_deferred("scroll_vertical", 0)


static func portrait_of(owner: String) -> AtlasTexture:
	var portrait := AtlasTexture.new()
	portrait.atlas = PORTRAITS
	var side: int = PORTRAITS.get_height()
	portrait.region = Rect2(maxi(0, PORTRAIT_ORDER.find(owner)) * side, 0, side, side)
	return portrait


class RouteBoard extends Control:
	signal selected(id: String)

	const PARCHMENT := Color("#d9bd87")
	const INK := Color("#352419")
	const GOLD_INK := Color("#79501e")
	const SEAL_SIZE := 49.0

	var _entries: Array[Dictionary] = []
	var _positions := PackedVector2Array([])
	var _flecks := PackedVector2Array([])


	func configure(completed: Dictionary) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rng := RandomNumberGenerator.new()
		rng.seed = 194
		for i: int in 220:
			_flecks.append(Vector2(rng.randf(), rng.randf()))
		for mission: Dictionary in Campaign.missions():
			var id: String = mission["id"]
			var available: bool = CampaignProgress.unlocked(id, completed)
			var completed_before: bool = completed.has(id)
			var seal := Button.new()
			seal.name = id
			seal.text = str(_entries.size() + 1)
			seal.custom_minimum_size = Vector2.ONE * SEAL_SIZE
			seal.disabled = not available
			UiAccessibility.set_tip(seal, String(mission["name"]) if available else "Complete the previous mission to unlock")
			seal.pressed.connect(func() -> void: selected.emit(id))
			_style_seal(seal, completed_before)
			add_child(seal)
			var caption := Label.new()
			caption.text = String(mission["name"])
			caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			caption.add_theme_font_size_override("font_size", 14)
			caption.add_theme_color_override("font_color", INK)
			caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(caption)
			var status := Label.new()
			var stars: int = maxi(0, int(completed.get(id, 0)))
			var possible: int = (mission.get("bonus", []) as Array).size() if completed_before else 0
			status.text = "Complete" if completed_before else ("Ready" if available else "Locked")
			UiAccessibility.set_tip(status, "%d of %d bonus stars" % [stars, possible] if possible > 0 else status.text)
			status.mouse_filter = Control.MOUSE_FILTER_PASS
			status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			status.add_theme_font_size_override("font_size", 12)
			status.add_theme_color_override("font_color", GOLD_INK)
			add_child(status)
			_entries.append({"seal": seal, "caption": caption, "status": status,
				"stars": stars, "possible": possible})
		resized.connect(_layout)
		_layout()


	func _layout() -> void:
		if size.x <= 0.0:
			return
		var columns: int = 3 if size.x >= 510.0 else (2 if size.x >= 280.0 else 1)
		custom_minimum_size.y = ceilf(float(_entries.size()) / columns) * 152.0 + 24.0
		_positions.clear()
		var col_width: float = (size.x - 40.0) / columns
		for i: int in _entries.size():
			@warning_ignore("integer_division")
			var row: int = i / columns
			var col: int = i % columns
			if row % 2 == 1:
				col = columns - col - 1
			var y: float = 59.0 + row * 152.0 + sin(float(col) * 1.4) * 12.0
			var point := Vector2(20.0 + (col + 0.5) * col_width, y)
			_positions.append(point)
			var button: Button = _entries[i]["seal"]
			button.position = point - Vector2.ONE * SEAL_SIZE * 0.5
			var caption: Label = _entries[i]["caption"]
			caption.position = point + Vector2(-col_width * 0.5, 30.0)
			caption.size = Vector2(col_width, 36.0)
			var status: Label = _entries[i]["status"]
			status.position = point + Vector2(-col_width * 0.5, 70.0)
			status.size.x = col_width
		queue_redraw()


	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), PARCHMENT)
		draw_rect(Rect2(Vector2(6, 6), size - Vector2(12, 12)), GOLD_INK, false, 1.0)
		draw_rect(Rect2(Vector2(11, 11), size - Vector2(22, 22)), Color(GOLD_INK, 0.38), false, 1.0)
		for p: Vector2 in _flecks:
			draw_circle(p * size, 0.8, Color(GOLD_INK, 0.15))
		for i: int in range(1, _positions.size()):
			var a: Vector2 = _positions[i - 1]
			var b: Vector2 = _positions[i]
			var curve := Curve2D.new()
			var offset := Vector2(0, -28)
			if absf(a.x - b.x) <= 8.0:
				var right: bool = a.x >= size.x * 0.5
				var room: float = size.x - a.x if right else a.x
				offset = Vector2(maxf(0.0, room - 16.0) * (1.0 if right else -1.0), 0.0)
			curve.add_point(a, Vector2.ZERO, (b - a) / 3.0 + offset)
			curve.add_point(b, (a - b) / 3.0 + offset, Vector2.ZERO)
			var points: PackedVector2Array = curve.get_baked_points()
			for j: int in range(1, points.size(), 2):
				draw_line(points[j - 1], points[j], GOLD_INK, 1.5, true)
		for i: int in _positions.size():
			var total: int = _entries[i]["possible"]
			for j: int in total:
				var centre: Vector2 = _positions[i] + Vector2((j - (total - 1) * 0.5) * 15.0, 96.0)
				_draw_star(centre, j < int(_entries[i]["stars"]))


	func _draw_star(centre: Vector2, earned: bool) -> void:
		var points := PackedVector2Array()
		for i: int in 10:
			points.append(centre + Vector2.from_angle(i * TAU / 10.0 - PI * 0.5) * (6.5 if i % 2 == 0 else 3.0))
		if earned:
			draw_colored_polygon(points, GOLD_INK)
		points.append(points[0])
		draw_polyline(points, GOLD_INK, 1.0, true)


	static func _style_seal(seal: Button, done: bool) -> void:
		seal.add_theme_font_override("font", UiTheme.get_theme().get_font("font", "Heading"))
		seal.add_theme_font_size_override("font_size", 21)
		for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			var box := StyleBoxFlat.new()
			box.set_corner_radius_all(24)
			box.set_border_width_all(2)
			box.border_color = Color("#eed194") if state == "focus" else Color("#6d472c")
			box.bg_color = Color("#55734b") if done else Color("#792f2d")
			if state == "hover" or state == "pressed":
				box.bg_color = box.bg_color.lightened(0.16)
			elif state == "disabled":
				box.bg_color = Color("#b19a72")
			box.draw_center = state != "focus"
			seal.add_theme_stylebox_override(state, box)
		seal.add_theme_color_override("font_color", Color("#fae4b4"))
		seal.add_theme_color_override("font_disabled_color", INK)

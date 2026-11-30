extends VBoxContainer
## Issue #164 match-arc HUD, top-right under the top bar: the compact Crown
## standings strip (crowns per lord, target, time left), a "Crown in danger"
## flash when a rival nears the target, and the world-event banner (with a
## Hire button while a mercenary company is for hire). Event starts also ping
## the minimap.

## Set by main.gd so events can ping the minimap.
var minimap: Control

var strip: PanelContainer
var standings: HBoxContainer
var title: Label
var _scores: Dictionary[String, Label] = {}
var clock_label: Label
var danger: Label
var _danger_panel: PanelContainer
var event_panel: PanelContainer
var event_label: Label
var hire_button: Button
var realm_button: Button
## Issue #209: opens the Edicts & Mood panel.
var edicts_button: Button
var _danger_left: float = 0.0
var _refresh_left: float = 0.0


func _ready() -> void:
	name = "ArcHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	strip = PanelContainer.new()
	strip.name = "CrownStrip"
	var border: StyleBoxFlat = UiTheme.panel_box()
	border.set_content_margin_all(5)
	strip.add_theme_stylebox_override("panel", border)
	strip.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(strip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	strip.add_child(row)
	var target := HBoxContainer.new()
	target.add_theme_constant_override("separation", 2)
	target.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(target)
	var crest: TextureRect = UiTheme.icon_rect("crest", 14)
	crest.modulate = UiTheme.GOLD
	target.add_child(crest)
	title = Label.new()
	title.name = "CrownTarget"
	title.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
	title.add_theme_font_size_override("font_size", 12)
	target.add_child(title)
	row.add_child(VSeparator.new())
	standings = HBoxContainer.new()
	standings.name = "Standings"
	standings.add_theme_constant_override("separation", 6)
	standings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(standings)
	clock_label = Label.new()
	clock_label.name = "TimeLeft"
	clock_label.add_theme_font_size_override("font_size", 11)
	clock_label.mouse_filter = Control.MOUSE_FILTER_PASS
	clock_label.tooltip_text = "Time left"
	row.add_child(clock_label)
	row.add_child(VSeparator.new())
	realm_button = _panel_button(row, "RealmButton", "title_chancellor", "Wonders & Titles", "realm_panel")
	edicts_button = _panel_button(row, "EdictsButton", "log", "Edicts & Mood", "edicts_panel")
	_danger_panel = _notice_panel("Danger")
	danger = _notice_label(_danger_panel)
	danger.add_theme_color_override("font_color", UiTheme.RED)
	_danger_panel.hide()
	event_panel = _notice_panel("EventBanner")
	var event_column := VBoxContainer.new()
	event_panel.add_child(event_column)
	event_label = _notice_label(event_column)
	hire_button = Button.new()
	hire_button.name = "HireMercenaries"
	hire_button.theme_type_variation = "GoldButton"
	hire_button.focus_mode = Control.FOCUS_NONE
	hire_button.add_theme_font_size_override("font_size", 12)
	hire_button.pressed.connect(func() -> void:
		Game.hire_mercenaries(Game.player_town_id())
		refresh())
	event_column.add_child(hire_button)
	event_panel.hide()
	Game.crown_danger.connect(_on_danger)
	Game.world_event_started.connect(_on_event_started)
	Game.world_event_ended.connect(func(_e: Dictionary) -> void: refresh())
	Game.crowns_changed.connect(func(_o: String, _a: int, _b: int) -> void: refresh())
	Game.late_game_changed.connect(refresh)
	refresh()


func _exit_tree() -> void:
	if Game.crown_danger.is_connected(_on_danger):
		Game.crown_danger.disconnect(_on_danger)
	if Game.world_event_started.is_connected(_on_event_started):
		Game.world_event_started.disconnect(_on_event_started)


func _panel_button(row: HBoxContainer, node_name: String, icon: String, tip: String, group: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.tooltip_text = tip
	button.custom_minimum_size = Vector2(24, 24)
	button.theme_type_variation = "TextLink"
	button.focus_mode = Control.FOCUS_NONE
	UiTheme.set_button_icon(button, icon, 15)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(func() -> void: get_tree().call_group(group, "open_panel"))
	row.add_child(button)
	return button


func _notice_panel(node_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var border: StyleBoxFlat = UiTheme.panel_box()
	border.set_content_margin_all(5)
	panel.add_theme_stylebox_override("panel", border)
	add_child(panel)
	return panel


func _notice_label(parent: Control) -> Label:
	var label := Label.new()
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", 12)
	parent.add_child(label)
	return label


func _refresh_standings() -> void:
	var active: Array[String] = Game.lords().filter(
		func(owner: String) -> bool: return Game.towns_held(owner) > 0 or Game.crowns_of(owner) > 0)
	for owner: String in _scores:
		(_scores[owner].get_parent() as Control).visible = active.has(owner)
	for owner: String in active:
		if not _scores.has(owner):
			var cell := HBoxContainer.new()
			cell.name = "Crowns_" + owner
			cell.add_theme_constant_override("separation", 2)
			cell.mouse_filter = Control.MOUSE_FILTER_PASS
			standings.add_child(cell)
			cell.add_child(UiTheme.icon_rect("crest", 13))
			var score := Label.new()
			score.name = "Score"
			score.add_theme_font_size_override("font_size", 12)
			cell.add_child(score)
			_scores[owner] = score
		var score: Label = _scores[owner]
		var cell: HBoxContainer = score.get_parent()
		var icon: TextureRect = cell.get_child(0)
		var title_id: String = Game.title_of(owner)
		icon.texture = UiTheme.icon(TitleCeremony.icon_id(title_id) if title_id != "" else "crest")
		icon.modulate = MapOverlay.owner_color(owner).lightened(0.2)
		score.text = str(Game.crowns_of(owner))
		cell.tooltip_text = "%s · %s crowns" % [Game.owner_name(owner), score.text]


static func events_text() -> String:
	var lines: PackedStringArray = []
	for e: Dictionary in Game.world_events.active:
		lines.append("%s (%ds): %s" % [String(e["name"]), maxi(roundi(float(e["until"]) - Game.clock), 0), String(e.get("text", ""))])
	if not Game.late_game.crisis.is_empty():
		lines.append("CRISIS " + RealmPanel.crisis_text())
	for c: Dictionary in Game.late_game.contests:
		lines.append("Title contest: %s vs %s for %s (%ds)" % [Game.owner_name(String(c["challenger"])), Game.owner_name(String(c["holder"])),
			String(LateGame.title_def(String(c["title"])).get("name", "")), maxi(roundi(float(c["until"]) - Game.clock), 0)])
	var goal: String = goal_text(Game.quiet.goal, Game.clock)
	if goal != "":
		lines.append(goal)
	return "\n".join(lines)


## Issue #187: the open advisor goal, e.g. "Advisor goal (95s): train 2/4 soldiers for 8 gold".
static func goal_text(goal: Dictionary, clock: float) -> String:
	if goal.is_empty():
		return ""
	var left: int = maxi(roundi(float(goal["until"]) - clock), 0)
	var what: String = "train %d/%d soldiers" % [int(goal["done"]), int(goal["need"])] if String(goal["kind"]) == "train" \
		else "finish %d/%d builds" % [int(goal["done"]), int(goal["need"])]
	return "Advisor goal (%ds): %s for %d gold" % [left, what, int(goal["reward"])]


func refresh() -> void:
	strip.visible = Game.campaign.allows("crowns")
	_refresh_standings()
	var left: float = Game.time_left()
	clock_label.visible = not Game.campaign.active() and left >= 0.0
	clock_label.text = Game.format_clock(left) if left >= 0.0 else ""
	var target: int = Game.crown_target_for(Game.PLAYER_TOWN)
	title.text = str(target)
	var tip: String = "First to %d crowns wins" % target
	if target != Crowns.target():
		tip = "You need %d crowns · Rivals need %d" % [target, Crowns.target()]
	if left < 0.0 and not Game.campaign.active():
		tip += " · No time limit"
	(title.get_parent() as Control).tooltip_text = tip
	var details: String = events_text()
	var headlines: PackedStringArray = []
	for event: Dictionary in Game.world_events.active:
		headlines.append(String(event["name"]))
	if not Game.late_game.crisis.is_empty():
		headlines.append("Endgame crisis")
	if not Game.late_game.contests.is_empty():
		headlines.append("Title contest")
	var goal: String = goal_text(Game.quiet.goal, Game.clock)
	if goal != "":
		headlines.append(goal)
	event_label.text = headlines[0] if not headlines.is_empty() else ""
	if headlines.size() > 1:
		event_label.text += " +%d" % (headlines.size() - 1)
	event_panel.tooltip_text = details
	var offer: Dictionary = Game.mercenary_offer()
	hire_button.visible = not offer.is_empty()
	event_panel.visible = not headlines.is_empty() or hire_button.visible
	event_label.visible = not headlines.is_empty()
	if not offer.is_empty():
		var why: String = Game.mercenary_block_reason(Game.player_town_id())
		hire_button.text = "Hire mercenaries (%d gold)" % int(offer.get("cost", 0))
		hire_button.disabled = why != ""
		hire_button.tooltip_text = why if why != "" else "A ready army with a commander joins your town"


func _process(delta: float) -> void:
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = 0.5
		refresh()
	if _danger_left > 0.0:
		_danger_left -= delta
		danger.modulate.a = 0.6 + 0.4 * sin(_danger_left * 6.0)
		if _danger_left <= 0.0:
			_danger_panel.hide()


func _on_danger(owner: String, crowns: int) -> void:
	danger.text = "%s · %d/%d crowns" % [Game.owner_name(owner), crowns, Crowns.target()]
	_danger_panel.tooltip_text = "Crown in danger. Capture a rival town to stop them."
	_danger_panel.show()
	_danger_left = 12.0


func _on_event_started(e: Dictionary) -> void:
	refresh()
	if minimap == null:
		return
	var at: Vector3 = Vector3.ZERO
	var tid: String = String(e.get("town", ""))
	if tid != "" and Game.roads.nodes.has(tid):
		at = Game.roads.position_of(tid)
	(minimap.get("pings") as Array).append({"pos": at, "age": 0.0, "color": UiTheme.GOLD})

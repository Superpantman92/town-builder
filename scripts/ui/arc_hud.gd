extends VBoxContainer
## Issue #164 match-arc HUD, top-right under the top bar: the compact Crown
## standings strip (crowns per lord, target, time left), a "Crown in danger"
## flash when a rival nears the target, and the world-event banner (with a
## Hire button while a mercenary company is for hire). Event starts also ping
## the minimap.

## Set by main.gd so events can ping the minimap.
var minimap: Control

var strip: PanelContainer
var standings: RichTextLabel
var title: Label
var clock_label: Label
var danger: Label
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
	var target: int = Game.crown_target_for(Game.PLAYER_TOWN)
	strip.tooltip_text = "Earn crowns from towns, forts, Town Hall levels, battle wins and milestones."
	if target == Crowns.target():
		strip.tooltip_text += " First to %d wins." % target
	else:
		strip.tooltip_text += " You need %d. Rivals need %d." % [target, Crowns.target()]
	add_child(strip)
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	strip.add_child(row)
	var head := HBoxContainer.new()
	row.add_child(head)
	var ic := TextureRect.new()
	ic.texture = UiTheme.icon("crest")
	ic.modulate = UiTheme.GOLD
	ic.custom_minimum_size = Vector2(16, 16)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(ic)
	title = Label.new()
	title.text = "Crowns"
	title.add_theme_font_size_override("font_size", 12)
	title.theme_type_variation = "Heading"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	# Issue #195: the Wonders & Titles panel.
	realm_button = Button.new()
	realm_button.name = "RealmButton"
	realm_button.text = "Wonders & Titles"
	realm_button.theme_type_variation = "TextLink"
	realm_button.focus_mode = Control.FOCUS_NONE
	realm_button.add_theme_font_size_override("font_size", 12)
	realm_button.tooltip_text = "Wonders & Titles: every lord's wonders, the royal titles and the endgame crisis"
	realm_button.pressed.connect(func() -> void: get_tree().call_group("realm_panel", "open_panel"))
	realm_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	edicts_button = Button.new()
	edicts_button.name = "EdictsButton"
	edicts_button.text = "Edicts"
	edicts_button.theme_type_variation = "TextLink"
	edicts_button.focus_mode = Control.FOCUS_NONE
	edicts_button.add_theme_font_size_override("font_size", 12)
	edicts_button.tooltip_text = "Edicts & Mood: your policies, each town's mood and every lord's reputation"
	edicts_button.pressed.connect(func() -> void: get_tree().call_group("edicts_panel", "open_panel"))
	edicts_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	clock_label = Label.new()
	clock_label.name = "TimeLeft"
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_label.add_theme_font_size_override("font_size", 12)
	head.add_child(clock_label)
	standings = RichTextLabel.new()
	standings.name = "Standings"
	standings.bbcode_enabled = true
	standings.fit_content = true
	standings.scroll_active = false
	standings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	standings.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	standings.add_theme_font_size_override("normal_font_size", 13)
	row.add_child(standings)
	row.add_child(realm_button)
	row.add_child(edicts_button)
	danger = Label.new()
	danger.name = "Danger"
	danger.add_theme_font_size_override("font_size", 13)
	danger.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
	danger.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	danger.hide()
	row.add_child(danger)
	event_panel = PanelContainer.new()
	event_panel.name = "EventBanner"
	add_child(event_panel)
	var ecol := VBoxContainer.new()
	event_panel.add_child(ecol)
	event_label = Label.new()
	event_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	event_label.add_theme_font_size_override("font_size", 12)
	ecol.add_child(event_label)
	hire_button = Button.new()
	hire_button.name = "HireMercenaries"
	hire_button.theme_type_variation = "GoldButton"
	hire_button.focus_mode = Control.FOCUS_NONE
	hire_button.pressed.connect(func() -> void:
		Game.hire_mercenaries(Game.player_town_id())
		refresh())
	ecol.add_child(hire_button)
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


## "You 4 · Baron 3 · ..." with the leader first.
static func standings_text(crests: bool = false) -> String:
	var parts: PackedStringArray = []
	var order: Array[String] = Game.lords()
	order.sort_custom(func(a: String, b: String) -> bool: return Game.crowns_of(a) > Game.crowns_of(b))
	for o: String in order:
		if Game.towns_held(o) == 0 and Game.crowns_of(o) == 0:
			continue
		var title_id: String = Game.title_of(o) if crests else ""
		var gap: String = "\u00a0" if crests else " "
		var crest: String = UiTheme.icon_bb(TitleCeremony.icon_id(title_id), 14) + gap if title_id != "" else ""
		parts.append("%s%s%s%d" % [crest, Game.owner_name(o).trim_prefix("The "), gap, Game.crowns_of(o)])
	return "  |  ".join(parts)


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
	var crown_line: String = standings_text(true)
	if standings.text != crown_line:
		standings.text = crown_line
	var left: float = Game.time_left()
	clock_label.visible = not Game.campaign.active()
	clock_label.text = "No limit" if left < 0.0 else "%s left" % Game.format_clock(left)
	title.text = "Crowns · %d" % Game.crown_target_for(Game.PLAYER_TOWN)
	var text: String = events_text()
	event_panel.visible = text != ""
	event_label.text = text
	var offer: Dictionary = Game.mercenary_offer()
	hire_button.visible = not offer.is_empty()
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
			danger.hide()


func _on_danger(owner: String, crowns: int) -> void:
	danger.text = "CROWN IN DANGER: %s has %d of %d crowns. Take their towns!" % [Game.owner_name(owner), crowns, Crowns.target()]
	danger.show()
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

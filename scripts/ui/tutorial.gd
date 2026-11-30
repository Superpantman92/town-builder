extends PanelContainer
## Issue #167: the guided first match. A short, skippable objective chain
## (top-left card) that teaches the economy, the army, stances, raids,
## battle reports, the market sell price, commanders and crowns. Each step
## completes from game signals / state, never from the Next button (only the
## last, "watch", step has a Got it button). The matching HUD control pulses
## gold while its step is active. Runs on a player's first match and again
## by enabling Guided match in New Game; Skip step / End tutorial always work.

const STEPS: Array[Dictionary] = [
	{"id": "producer", "title": "Build a Farm or Woodcutter", "highlight": "BuildModeButton",
		"text": "Welcome to Ashford! Nothing produces yet. Press Build ({build}) to highlight your free plots. Click a green field plot outside the walls for a Farm or a Woodcutter."},
	{"id": "town_hall", "title": "Upgrade the Town Hall", "highlight": "TownCard",
		"text": "Town Hall 1 limits your plots (top bar: Plots). Click the Town Hall in your town and choose Upgrade ({upgrade}) for more plots and higher building levels."},
	{"id": "military", "title": "Build a Military", "highlight": "BuildModeButton",
		"text": "Build a Military on a gold plot inside the walls. Footmen, spearmen and archers all train there (catapults at the Siege Workshop, once the Town Hall is maxed)."},
	{"id": "mixed_army", "title": "Train a mixed army", "highlight": "Actions",
		"text": "Click the Military, then Train ({train}) at least two different unit types: roles counter each other (see each unit's Strong vs / weak vs). Your first recruits form your army. Watch your grain upkeep."},
	{"id": "stance", "title": "Set a stance", "highlight": "SelectArmy",
		"text": "Press {select_army} (or use the HUD Army button) to select your army, then pick a stance: Shield Wall holds the line and Aggressive hits hard and fast."},
	{"id": "raid", "title": "Raid a weak town", "highlight": "Minimap",
		"text": "With the army selected press Raid ({raid}) and click a weak rival town (the Advisor Report ranks Military Power). Return ({return}) recalls it. Military Intelligence (Military 2) unlocks Split and New Army ({new_army}) for more armies."},
	{"id": "report", "title": "Read the battle report", "highlight": "Toasts",
		"text": "After a fight a report toast appears: click it to see who countered whom. A red banner means an attack is coming: answer with Defend Outskirts, Defend Walls or Meet on road."},
	{"id": "sell_price", "title": "Set a sell price", "highlight": "Resources",
		"text": "Click a resource in the top bar and move its sell-price slider: other towns buy your surplus at your price. A Market L1 unlocks the trade board (Trade {trade}, Place Trade {place_trade})."},
	{"id": "commander", "title": "Hire or level a commander", "highlight": "Actions",
		"text": "Your first army came with a commander. Click the Military and open Commanders to hire a second, or win battles to level one up (level 3 picks a trait)."},
	{"id": "crowns", "title": "Watch the crown strip", "highlight": "CrownStrip", "manual": true,
		"text": "Crowns come from towns, forts, Town Hall levels, battle wins and milestones (top right). The first lord to the crown target wins, or take enough towns to win by territory. Press ? any time to open the encyclopedia."},
]

## Real seconds between state checks (signals also trigger a check).
const POLL_S := 0.5

var index: int = 0
## Signal-only steps already seen this match: id -> true.
var flags: Dictionary = {}
var _title: Label
var _label: Label
var _progress: Label
var _got_it: Button
var _highlighted: CanvasItem
var _highlight_base: Color = Color.WHITE
var _poll_left: float = 0.0


func _ready() -> void:
	name = "Tutorial"
	add_to_group("tutorial")
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_title = Label.new()
	_title.name = "Objective"
	_title.add_theme_font_size_override("font_size", 14)
	_title.add_theme_color_override("font_color", UiTheme.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(_title)
	_progress = Label.new()
	_progress.name = "Progress"
	_progress.add_theme_font_size_override("font_size", 12)
	_progress.add_theme_color_override("font_color", UiTheme.MUTED)
	head.add_child(_progress)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 12)
	col.add_child(_label)
	Settings.changed.connect(_refresh_step_text)
	var row := HFlowContainer.new()
	col.add_child(row)
	_got_it = _make_button(row, "Next", "Got it", advance)
	_got_it.theme_type_variation = "GoldButton"
	_make_button(row, "SkipStep", "Skip step", advance).tooltip_text = "Skip this objective"
	_make_button(row, "Skip", "End tutorial", finish).tooltip_text = "End the guided match (enable Guided match in New Game to play it again)"
	for sig: Signal in [Game.build_started, Game.build_finished, Game.training_finished, Game.commanders_changed]:
		sig.connect(_on_any)
	Game.army_stance_changed.connect(func(_id: int, _s: String) -> void: _flag("stance"))
	Game.raid_launched.connect(_on_raid)
	Game.ask_changed.connect(func(town_id: String, _r: String) -> void:
		var t: Town = Game.town(town_id)
		if t != null and t.owner == Game.PLAYER_TOWN:
			_flag("sell_price"))
	Game.ui_milestone.connect(func(id: String) -> void:
		if id == "report_read":
			_flag("report"))
	if should_run():
		_show_step()
	else:
		hide()


func _make_button(row: Container, n: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	row.add_child(b)
	return b


## First match ever (Settings) or a Guided Match from the menu, once per session.
static func should_run() -> bool:
	if Game.tutorial_done:
		return false
	return Game.guided_match or not Settings.guided_done


func _exit_tree() -> void:
	_clear_highlight()


func _on_any(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	check()


func _on_raid(army_id: int, _targets: Array) -> void:
	var a: Army = Game.army(army_id)
	if a != null and a.owner == Game.PLAYER_TOWN:
		_flag("raid")


func _flag(id: String) -> void:
	flags[id] = true
	check()


func current_id() -> String:
	return String(STEPS[index]["id"]) if index < STEPS.size() else ""


## True when step `id` is complete (game state, or a flag from a signal).
func step_done(id: String) -> bool:
	if flags.has(id):
		return true
	var t: Town = Game.town(Game.PLAYER_TOWN)
	if t == null:
		return false
	match id:
		"producer":
			return _has_building(t, ["farm", "woodcutter"])
		"town_hall":
			if t.level("town_hall") > int(Defs.building("town_hall").get("start_level", 1)):
				return true
			for q: Dictionary in t.queue:
				if String(q.get("building", "")) == "town_hall":
					return true
			return false
		"military":
			return _has_building(t, ["military"])
		"mixed_army":
			return _unit_types_owned() >= 2
		"commander":
			var mine: Array[Commander] = Game.commanders_of(Game.PLAYER_TOWN)
			if mine.size() >= 2:
				return true
			for c: Commander in mine:
				if c.level >= 2:
					return true
			return false
	return false


static func _has_building(t: Town, ids: Array) -> bool:
	for p: Dictionary in t.plots:
		if ids.has(String(p.get("building", ""))):
			return true
	for q: Dictionary in t.queue:
		if ids.has(String(q.get("building", ""))):
			return true
	return false


## Distinct unit types the player has at home, away or in training.
static func _unit_types_owned() -> int:
	var kinds: Dictionary = {}
	for id: String in Game.town_order:
		var t: Town = Game.towns[id]
		if t.owner != Game.PLAYER_TOWN:
			continue
		for d: Dictionary in [t.units, t.away]:
			for u: String in d:
				if int(d[u]) > 0:
					kinds[u] = true
	for a: Army in Game.armies_of(Game.PLAYER_TOWN):
		for u: String in a.units:
			if int(a.units[u]) > 0:
				kinds[u] = true
	return kinds.size()


## Advances past every completed step. Returns true when it moved.
func check() -> bool:
	if not visible or index >= STEPS.size():
		return false
	var moved: bool = false
	while index < STEPS.size() and not bool(STEPS[index].get("manual", false)) and step_done(current_id()):
		index += 1
		moved = true
	if moved:
		if index >= STEPS.size():
			finish()
		else:
			_show_step()
	return moved


func _process(delta: float) -> void:
	if _highlighted != null and is_instance_valid(_highlighted):
		var pulse: float = 0.75 if Settings.reduce_motion else 0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0)
		_highlighted.modulate = _highlight_base.lerp(Color(1.6, 1.35, 0.7), pulse)
	_poll_left -= delta
	if _poll_left <= 0.0:
		_poll_left = POLL_S
		check()


func _show_step() -> void:
	var step: Dictionary = STEPS[index]
	_title.text = String(step["title"])
	_refresh_step_text()
	_progress.text = "%d/%d" % [index + 1, STEPS.size()]
	_got_it.visible = bool(step.get("manual", false))
	show()
	_set_highlight(String(step.get("highlight", "")))


static func step_text(step: Dictionary) -> String:
	var labels: Dictionary = {"select_army": OS.get_keycode_string(Keybinds.code_for("select_army", KEY_SPACE))}
	for action: String in ["build", "upgrade", "train", "raid", "return", "new_army", "trade", "place_trade"]:
		labels[action] = ActionCatalog.key_label(action)
	return String(step["text"]).format(labels)


func _refresh_step_text() -> void:
	if index < STEPS.size():
		_label.text = step_text(STEPS[index])


func _set_highlight(node_name: String) -> void:
	_clear_highlight()
	if node_name == "" or not is_inside_tree():
		return
	var n: Node = get_tree().root.find_child(node_name, true, false)
	if n is CanvasItem:
		_highlighted = n
		_highlight_base = (n as CanvasItem).modulate


func highlighted_name() -> String:
	return String(_highlighted.name) if _highlighted != null and is_instance_valid(_highlighted) else ""


func _clear_highlight() -> void:
	if _highlighted != null and is_instance_valid(_highlighted):
		_highlighted.modulate = _highlight_base
	_highlighted = null


## Got it / Skip step: on to the next objective.
func advance() -> void:
	index += 1
	if index >= STEPS.size():
		finish()
	else:
		_show_step()


func finish() -> void:
	_clear_highlight()
	Game.tutorial_done = true
	Game.guided_match = false
	if not Settings.guided_done:
		Settings.set_option("guided_done", true)
	hide()

class_name SaveLoadPanel
extends ScreenPanel
## Issue #170: Save / Load screen. `mode` "save" lists the 3 manual slots
## with a Save button each; "load" lists the 2 autosaves and the 3 manual
## slots with a Load button (disabled with the reason when a slot is empty
## or incompatible). A failed load shows the error and leaves the match as
## it was; a good one emits `loaded` (the caller reloads the match scene).

signal loaded(slot: String)

const MAIN_SCENE := "res://scenes/main.tscn"

var mode: String = "load"
var status: Label
var rows: VBoxContainer
## Change to the match scene after a load (main menu and pause menu).
var change_scene_on_load: bool = true


func _init(p_mode: String = "load") -> void:
	super("Save Game" if p_mode == "save" else "Load Game", Vector2(620, 440))
	mode = p_mode
	name = "SavePanel" if p_mode == "save" else "LoadPanel"
	rows = VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", UiTheme.GAP)
	content.add_child(rows)
	status = add_text("", 13)
	status.name = "Status"
	refresh()


func open() -> void:
	status.text = ""
	refresh()
	super.open()


static func slot_title(slot: String) -> String:
	if slot.begins_with("auto"):
		return "Autosave %s" % slot.substr(4)
	return "Slot %s" % slot.substr(4)


## One line with the time, difficulty, map, towns held and seed.
static func slot_summary(slot: String) -> String:
	var h: Dictionary = SaveGame.read_header(slot)
	if h.is_empty():
		return "Empty"
	if h.has("error"):
		return String(h["error"])
	var info: Dictionary = h["info"]
	var mission: Dictionary = Campaign.mission(String(info.get("mission", "")))
	if not mission.is_empty():
		return "%s · %s · Campaign" % [String(mission["name"]), Game.format_clock(float(info.get("clock", 0.0)))]
	var held: int = int(info.get("towns", 0))
	var style: String = String(info.get("map_style", MapGen.CLASSIC))
	var map_label: String = style.capitalize()
	if style != MapGen.CLASSIC:
		map_label += " (%s)" % String(info.get("map_size", MapGen.NORMAL)).capitalize()
	return "%s · %s · %s · %d town%s · seed %d" % [Game.format_clock(float(info.get("clock", 0.0))),
		String(info.get("difficulty", "normal")).capitalize(), map_label, held, "" if held == 1 else "s", int(info.get("seed", 0))]


func slots() -> Array[String]:
	if mode == "save":
		return SaveGame.manual_slots()
	return SaveGame.autosave_slots() + SaveGame.manual_slots()


func refresh() -> void:
	for c: Node in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	for s: String in slots():
		var row := HBoxContainer.new()
		row.name = s
		row.add_theme_constant_override("separation", UiTheme.GAP)
		var l := Label.new()
		l.name = "Info"
		l.text = "%s — %s" % [slot_title(s), slot_summary(s)]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(l)
		var b := Button.new()
		b.name = "Go"
		b.custom_minimum_size = Vector2(110, 40)
		if mode == "save":
			b.text = "Save"
			b.tooltip_text = "Save the match to %s (overwrites it)" % slot_title(s)
			b.pressed.connect(save_slot.bind(s))
		else:
			b.text = "Load"
			var h: Dictionary = SaveGame.read_header(s)
			b.disabled = h.is_empty() or h.has("error")
			b.tooltip_text = ("Load %s" % slot_title(s)) if not b.disabled \
				else ("Cannot load: %s" % ("empty slot" if h.is_empty() else String(h["error"]).to_lower()))
			b.pressed.connect(load_slot.bind(s))
		b.theme_type_variation = "GoldButton"
		row.add_child(b)
		rows.add_child(row)


func save_slot(slot: String) -> String:
	var err: String = Game.save_match(slot)
	if err.is_empty() and is_inside_tree():
		get_tree().call_group("context_hints", "save_progress", slot)
	status.text = err if err != "" else "Saved to %s." % slot_title(slot)
	refresh()
	return err


func load_slot(slot: String) -> String:
	var err: String = Game.load_match(slot)
	if err != "":
		status.text = err
		return err
	loaded.emit(slot)
	if change_scene_on_load and is_inside_tree():
		Game.set_meta(ContextHints.LOAD_SLOT, slot)
		get_tree().change_scene_to_file(MAIN_SCENE)
	return ""

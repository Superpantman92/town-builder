class_name TitleCeremony
extends PanelContainer
## A single royal dispatch card, reused when several events land in one tick.

const HOLD_SECONDS := 3.5
const MAX_PENDING := 4

var _icon: TextureRect
var _heading: Label
var _text: Label
var _remaining: float
var _pending: Array[Dictionary] = []
var _known_contests: Dictionary = {}


static func icon_id(title: String) -> String:
	return "title_" + title


func _ready() -> void:
	name = "TitleCeremony"
	theme = UiTheme.get_theme()
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	z_index = 12
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(44.0, 44.0)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_icon)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lines)
	_heading = Label.new()
	_heading.theme_type_variation = "Heading"
	_heading.add_theme_color_override("font_color", UiTheme.GOLD_LIGHT)
	lines.add_child(_heading)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(_text)
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	_snapshot_contests()
	Game.late_game_event.connect(_on_event)
	Game.late_game_changed.connect(_snapshot_contests)
	Game.match_started.connect(_reset)
	set_process(false)
	hide()


func _snapshot_contests() -> void:
	_known_contests.clear()
	for c: Dictionary in Game.late_game.contests:
		_known_contests[c["title"]] = c["challenger"]


func _reset() -> void:
	_pending.clear()
	_known_contests.clear()
	_remaining = 0.0
	set_process(false)
	hide()


func _on_event(event: Dictionary) -> void:
	var owner: String = event.get("owner", "")
	match String(event.get("kind", "")):
		"title_claimed", "title_result":
			var title: String = Game.title_of(owner)
			if title != "":
				_enqueue(title, "Royal title claimed" if event["kind"] == "title_claimed" else "Royal vote decided", event["text"])
		"title_contest", "crisis":
			for c: Dictionary in Game.late_game.contests:
				var title: String = c["title"]
				var challenger: String = c["challenger"]
				if _known_contests.get(title) == challenger:
					continue
				var title_name: String = LateGame.title_def(title).get("name", title)
				var verb: String = "challenge" if challenger == Game.PLAYER_TOWN else "challenges"
				var defender: String = "you" if c["holder"] == Game.PLAYER_TOWN else Game.owner_name(c["holder"])
				var line: String = "%s %s %s for the title of %s." % [
					Game.owner_name(challenger), verb, defender, title_name]
				_enqueue(title, "Royal title contested", line)


func _enqueue(title: String, heading: String, line: String) -> void:
	if _pending.size() == MAX_PENDING:
		_pending.pop_front()
	_pending.append({"title": title, "heading": heading, "text": line})
	if not is_processing():
		_show_next()


func _show_next() -> void:
	if _pending.is_empty():
		hide()
		set_process(false)
		return
	var notice: Dictionary = _pending.pop_front()
	_icon.texture = UiTheme.icon(icon_id(notice["title"]))
	_heading.text = notice["heading"]
	_text.text = notice["text"]
	_remaining = HOLD_SECONDS
	show()
	UiMotion.fade_in(self, 0.0, 0.0, Vector2(0.94, 0.94))
	set_process(true)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_remaining -= delta
	if _remaining <= 0.0 and not UiMotion.is_closing(self):
		UiMotion.dismiss(self, _show_next)

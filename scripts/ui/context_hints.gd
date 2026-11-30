class_name ContextHints
extends PanelContainer
## First encounters with newer systems. Queue distinct events so an arriving
## proposal or a crisis cannot replace a hint the player is already reading.

signal article_requested(id: String)

const PROGRESS_PATH := "user://onboarding.cfg"
const LOAD_SLOT := &"onboarding_load_slot"

const ARTICLES: Dictionary = {
	"caravan_ambushes": ["Caravan ambushed", "Choose safer routes or add an escort under Diplomacy → Trade. A trade pact can protect your cargo on a partner’s roads."],
	"joint_attacks": ["Joint attack request", "Check the lord feed to answer. If you accept, both armies will stage nearby and arrive together."],
	"aid": ["An ally asks for help", "Answer in the lord feed. You can send an available army, gold or grain to help your ally."],
	"crises": ["A crisis has begun", "Open Wonders & Titles from the crown strip to see who is affected and how you can respond."],
	"title_contests": ["A title is contested", "Open Wonders & Titles to see the contenders. Eligible lords can vote, and battles between the rivals can affect the result."],
	"wonders": ["A wonder is under construction", "Open Wonders & Titles to track the project. Finished wonders bring crowns and a lasting bonus."],
	"embargoes": ["Trade embargo", "An embargo blocks standing-ask trades between the two lords and forces the target’s caravans to avoid the embargoing lord’s land."],
	"trade_pacts": ["Trade pact offer", "Check the lord feed to answer. A trade pact lets both lords send caravans safely through each other’s land."],
}

var article_id: String = ""
var _seen: Dictionary[String, bool] = {}
var _pending: Array[String] = []
var _title: Label
var _body: Label


func _ready() -> void:
	name = "ContextHints"
	add_to_group("context_hints")
	theme_type_variation = "Card"
	var column := VBoxContainer.new()
	add_child(column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", UiTheme.GAP)
	column.add_child(heading)
	_title = Label.new()
	_title.theme_type_variation = "Heading"
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_title)
	var dismiss_button := Button.new()
	dismiss_button.name = "Dismiss"
	UiTheme.set_button_icon(dismiss_button, "close", 16)
	dismiss_button.accessibility_name = "Dismiss hint"
	UiAccessibility.set_tip(dismiss_button, "Dismiss hint")
	dismiss_button.custom_minimum_size = Vector2.ONE * (TouchMap.CONTROL_TARGET if TouchMap.available() else 34.0)
	dismiss_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	dismiss_button.pressed.connect(dismiss)
	heading.add_child(dismiss_button)
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_body)
	var more := Button.new()
	more.name = "LearnMore"
	more.text = "Learn more"
	more.theme_type_variation = "TextLink"
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	more.custom_minimum_size.y = TouchMap.CONTROL_TARGET if TouchMap.available() else 32.0
	more.pressed.connect(_open_article)
	column.add_child(more)

	Game.caravan_ambushed.connect(_on_caravan_ambushed)
	Game.proposal_received.connect(_on_proposal)
	Game.late_game_event.connect(_on_late_game_event)
	Game.embargo_changed.connect(_on_embargo_changed)
	Game.match_started.connect(_reset)
	Game.match_ended.connect(_on_match_ended)
	Settings.changed.connect(_on_settings_changed)
	hide()
	if Game.loaded_from_save and Game.has_meta(LOAD_SLOT):
		_restore_progress(String(Game.get_meta(LOAD_SLOT)))
		Game.remove_meta(LOAD_SLOT)


func _on_caravan_ambushed(caravan: Dictionary, raider: String, _place: String, _taken: bool) -> void:
	if caravan.get("owner", "") == Game.PLAYER_TOWN or raider == Game.PLAYER_TOWN:
		_offer("caravan_ambushes")


func _on_proposal(proposal: Dictionary) -> void:
	if proposal.get("to", "") != Game.PLAYER_TOWN:
		return
	match proposal.get("kind", ""):
		"joint_op":
			_offer("joint_attacks")
		"aid":
			_offer("aid")
		"trade_pact":
			_offer("trade_pacts")


func _on_late_game_event(event: Dictionary) -> void:
	match event.get("kind", ""):
		"crisis":
			_offer("crises")
		"title_contest":
			_offer("title_contests")
		"wonder_started":
			_offer("wonders")


func _on_embargo_changed(by: String, against: String, active: bool) -> void:
	if active and Game.PLAYER_TOWN in [by, against]:
		_offer("embargoes")


func _offer(id: String) -> void:
	if Settings.hide_hints or Game.match_over or Game.is_spectating() or _seen.has(id) or id in _pending:
		return
	_pending.append(id)
	if article_id.is_empty():
		_show_next()


func _show_next() -> void:
	if _pending.is_empty():
		article_id = ""
		hide()
		return
	article_id = _pending.pop_front()
	_seen[article_id] = true
	var hint: Array = ARTICLES[article_id]
	_title.text = hint[0]
	_body.text = hint[1]
	show()


func dismiss() -> void:
	_show_next()


func _open_article() -> void:
	if not article_id.is_empty():
		article_requested.emit(article_id)
		dismiss()


func _clear() -> void:
	_pending.clear()
	_show_next()


func _reset() -> void:
	_seen.clear()
	_clear()


func _on_match_ended(_won: bool) -> void:
	_clear()


func _on_settings_changed() -> void:
	if Settings.hide_hints:
		_clear()


## Store hint progress alongside the save slots without changing match state.
func save_progress(slot: String, path: String = PROGRESS_PATH) -> void:
	var header: Dictionary = SaveGame.read_header(slot)
	if not header.has("info"):
		return
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(slot, "save", _save_key(header["info"]))
	cfg.set_value(slot, "seen", _seen.keys())
	cfg.set_value(slot, "pending", _pending)
	cfg.save(path)


func _restore_progress(slot: String, path: String = PROGRESS_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	var header: Dictionary = SaveGame.read_header(slot)
	if not header.has("info") or _save_key(header["info"]) != cfg.get_value(slot, "save", ""):
		return
	for id: String in cfg.get_value(slot, "seen", []):
		if ARTICLES.has(id):
			_seen[id] = true
	for id: String in cfg.get_value(slot, "pending", []):
		if ARTICLES.has(id):
			_offer(id)



static func _save_key(info: Dictionary) -> String:
	return "%d/%d/%d" % [int(info.get("serial", 0)), int(info.get("saved_unix", 0)), int(info.get("seed", 0))]

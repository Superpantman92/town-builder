extends PanelContainer
## Skippable first-time hint sequence (Next / Skip).

const HINTS: Array[String] = [
	"Welcome to Ashford! Nothing produces yet: press Build (Q): your free plots glow. Click a green field plot outside the walls for a Woodcutter and a Quarry.",
	"Town Hall 1 gives 5 plots (top bar: Plots 0/5). Outside plots give +25% but raiders can burn them. Upgrade the Town Hall for more plots and levels.",
	"Build a Military, click it, then Train (E): footmen, spearmen and archers all train there (catapults at the Siege Workshop, once the Town Hall is maxed). Your first recruits form your army. Watch your grain upkeep.",
	"Arrows, screen edge or middle-drag pan; wheel zooms. Click a rival town for Raid, Capture, Alliance and Trade.",
	"Press Space (or the HUD Army button) to select your army, then RAID (R) or ATTACK (A) and click a target. Every new recruit walks to join it, wherever it is. Return (B) recalls it; recall is free until 75% of the march. Military Intelligence (Military 2) unlocks Split and New Army (N) for more armies.",
	"A red banner means an attack is coming. Build a Watchtower for better intel, then answer with Defend Outskirts, Defend Walls or Meet on road.",
	"A cheap Market L1 (15 wood, 10 stone, 10s, buildable at Town Hall 1) unlocks trade; L2 adds price trends, L3 adds Bulk Sell. Embassy is only needed for alliances. Trade is T, Place Trade is K, Diplomacy is D. P pauses.",
	"Goal: hold 3 of the 4 towns. AIs leave you alone for the first 6 minutes. Good luck!",
]

var index: int = 0
var _label: Label


func _ready() -> void:
	name = "Tutorial"
	custom_minimum_size = Vector2(UiTheme.CARD_W, 0)
	var col := VBoxContainer.new()
	add_child(col)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 12)
	col.add_child(_label)
	var row := HBoxContainer.new()
	col.add_child(row)
	var next := Button.new()
	next.name = "Next"
	next.text = "Next"
	next.theme_type_variation = "GoldButton"
	next.focus_mode = Control.FOCUS_NONE
	next.pressed.connect(advance)
	row.add_child(next)
	var skip := Button.new()
	skip.name = "Skip"
	skip.text = "Skip tutorial"
	skip.focus_mode = Control.FOCUS_NONE
	skip.pressed.connect(finish)
	row.add_child(skip)
	if Game.tutorial_done:
		hide()
	else:
		_show_hint()


func _show_hint() -> void:
	_label.text = "Tip %d/%d: %s" % [index + 1, HINTS.size(), HINTS[index]]


func advance() -> void:
	index += 1
	if index >= HINTS.size():
		finish()
	else:
		_show_hint()


func finish() -> void:
	Game.tutorial_done = true
	hide()

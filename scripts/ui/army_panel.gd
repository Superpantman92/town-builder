extends PanelContainer
## Card for one of your armies: mode, target, size, progress, ETA, Recall.

var army_id: int = -1
var _title: Label
var _info: Label
var _bar: ProgressBar
var _recall: Button


func _ready() -> void:
	custom_minimum_size = Vector2(300, 0)
	var root := VBoxContainer.new()
	add_child(root)
	var head := HBoxContainer.new()
	root.add_child(head)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 16)
	head.add_child(_title)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	head.add_child(close)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_font_size_override("font_size", 12)
	root.add_child(_info)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	root.add_child(_bar)
	_recall = Button.new()
	_recall.text = "Recall"
	_recall.focus_mode = Control.FOCUS_NONE
	_recall.pressed.connect(func() -> void:
		Game.recall_army(army_id)
		refresh())
	root.add_child(_recall)
	Game.army_removed.connect(func(id: int) -> void:
		if id == army_id:
			hide())


func show_army(id: int) -> void:
	army_id = id
	show()
	refresh()


func _process(_delta: float) -> void:
	if visible:
		refresh()


func refresh() -> void:
	var a: Army = Game.army(army_id)
	if a == null:
		hide()
		return
	var dest: Town = Game.site(a.target)
	_title.text = "%s army: %s → %s" % [Game.owner_name(a.owner), a.mode_name(), dest.display_name if dest != null else a.target]
	var text: String = "%s\nETA %s" % [MilitaryTab.units_text(a.units), Game.format_clock(ceilf(a.eta()))]
	if not a.loot.is_empty():
		text += "\nCarrying %s" % MilitaryTab.cost_short(a.loot)
	_info.text = text
	_bar.value = a.progress()
	var reason: String = a.recall_block_reason()
	_recall.visible = a.owner == "player"
	_recall.disabled = reason != ""
	_recall.text = "Recall" if reason == "" else reason

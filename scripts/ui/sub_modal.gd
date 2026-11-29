extends PanelContainer
## Centred sub-screen modal (~720x480, C2) with tabs Build | Train |
## Research | Trade | Diplomacy | Info. Esc or X closes it. The game keeps
## running unless paused. (Phase C-b polishes the content.)

const TABS: Array[String] = ["build", "train", "research", "trade", "diplomacy", "info"]
const MilitaryTabScript: GDScript = preload("res://scripts/ui/military_tab.gd")
const DiplomacyPanelScript: GDScript = preload("res://scripts/ui/diplomacy_panel.gd")

var tabs: TabContainer
var build_tab: BuildTab
var train_tab: MilitaryTab
var research_tab: MilitaryTab
var trade_tab: PanelContainer
var diplomacy_tab: PanelContainer
var info_label: RichTextLabel
var _title: Label
var _sel: Dictionary = {}
var _timer: float = 0.0


func _ready() -> void:
	name = "SubModal"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -360
	offset_right = 360
	# Centred in the map area between the top bar and the command panel.
	offset_top = -308
	offset_bottom = 132
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var col := VBoxContainer.new()
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", UiTheme.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var close := Button.new()
	close.name = "Close"
	close.text = "✕"
	close.tooltip_text = "Close (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	head.add_child(close)
	tabs = TabContainer.new()
	tabs.name = "Tabs"
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.focus_mode = Control.FOCUS_NONE
	col.add_child(tabs)
	build_tab = BuildTab.new()
	tabs.add_child(build_tab)
	train_tab = MilitaryTabScript.new()
	train_tab.section = "train"
	tabs.add_child(train_tab)
	train_tab.name = "Train"
	research_tab = MilitaryTabScript.new()
	research_tab.section = "research"
	tabs.add_child(research_tab)
	research_tab.name = "Research"
	trade_tab = _scroll_wrap("Trade", DiplomacyPanelScript.new(), "trade")
	diplomacy_tab = _scroll_wrap("Diplomacy", DiplomacyPanelScript.new(), "diplomacy")
	var info_scroll := ScrollContainer.new()
	info_scroll.name = "Info"
	tabs.add_child(info_scroll)
	info_label = RichTextLabel.new()
	info_label.bbcode_enabled = true
	info_label.fit_content = true
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_scroll.add_child(info_label)
	tabs.tab_changed.connect(func(_i: int) -> void: refresh())
	hide()


func _scroll_wrap(tab_name: String, panel: PanelContainer, section: String) -> PanelContainer:
	var scroll := ScrollContainer.new()
	scroll.name = tab_name
	tabs.add_child(scroll)
	panel.set("section", section)
	scroll.add_child(panel)
	panel.name = "DiplomacyPanel"
	return panel


func open(tab: String, sel: Dictionary = {}) -> void:
	_sel = sel
	var i: int = maxi(TABS.find(tab), 0)
	tabs.current_tab = i
	var site: Town = Game.site(sel.get("site", ""))
	if tab == "trade" and site != null and site.owner != Game.PLAYER_TOWN:
		trade_tab.call("set_partner", site.owner)
	show()
	refresh()


func current() -> String:
	return TABS[tabs.current_tab]


func _process(delta: float) -> void:
	if not visible:
		return
	_timer += delta
	if _timer >= 0.5:
		_timer = 0.0
		refresh()


func refresh() -> void:
	var t: String = current()
	_title.text = {"build": "Build", "train": "Train", "research": "Research", "trade": "Trade",
		"diplomacy": "Diplomacy", "info": "Info"}[t]
	match t:
		"build":
			build_tab.refresh()
		"train":
			train_tab.refresh()
		"research":
			research_tab.refresh()
		"trade":
			trade_tab.call("refresh")
		"diplomacy":
			diplomacy_tab.call("refresh")
		"info":
			info_label.text = InfoText.describe(_sel)

extends PanelContainer
## Centred sub-screen modal (~720x480, C2) with tabs Build | Train |
## Research | Trade | Diplomacy | Info. Esc or X closes it. The game keeps
## running unless paused. (Phase C-b polishes the content.)

signal place_trade_requested

const TABS: Array[String] = ["build", "train", "research", "trade", "bank", "diplomacy", "info", "trade_tools"]
const MilitaryTabScript: GDScript = preload("res://scripts/ui/military_tab.gd")
const DiplomacyPanelScript: GDScript = preload("res://scripts/ui/diplomacy_panel.gd")
const BankPanelScript: GDScript = preload("res://scripts/ui/bank_panel.gd")

var tabs: TabContainer
var build_tab: BuildTab
var train_tab: MilitaryTab
var research_tab: MilitaryTab
var trade_board: VBoxContainer
var trade_tools: PanelContainer
var diplomacy_tab: PanelContainer
var bank_tab: PanelContainer
var info_label: RichTextLabel
var _title: Label
var _sel: Dictionary = {}
var _timer: float = 0.0


func _ready() -> void:
	name = "SubModal"
	set_anchors_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var col := VBoxContainer.new()
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_title = Label.new()
	_title.name = "Title"
	_title.theme_type_variation = "Heading"
	_title.add_theme_font_size_override("font_size", 22)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var close_button := Button.new()
	close_button.name = "Close"
	UiTheme.set_button_icon(close_button, "close")
	close_button.tooltip_text = "Close (Esc)"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(36, 32)
	close_button.pressed.connect(close)
	head.add_child(close_button)
	var rule := HSeparator.new()
	rule.name = "Rule"
	col.add_child(rule)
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
	trade_board = preload("res://scripts/ui/trade_strip.gd").new()
	tabs.add_child(trade_board)
	tabs.set_tab_title(TABS.find("trade"), "Offers")
	trade_board.place_trade_pressed.connect(func() -> void: place_trade_requested.emit())
	bank_tab = _scroll_wrap("Bank", BankPanelScript.new(), "bank")
	diplomacy_tab = _scroll_wrap("Diplomacy", DiplomacyPanelScript.new(), "diplomacy")
	var info_scroll := ScrollContainer.new()
	info_scroll.name = "Info"
	tabs.add_child(info_scroll)
	info_label = RichTextLabel.new()
	info_label.bbcode_enabled = true
	info_label.fit_content = true
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_scroll.add_child(info_label)
	trade_tools = _scroll_wrap("Trade Tools", DiplomacyPanelScript.new(), "trade")
	tabs.add_theme_constant_override("icon_max_width", 18)
	for i: int in TABS.size():
		tabs.set_tab_icon(i, UiTheme.icon("trade" if TABS[i] == "trade_tools" else TABS[i]))
	tabs.tab_changed.connect(_on_tab_changed)
	tabs.get_tab_bar().tab_clicked.connect(func(_i: int) -> void: Sfx.click())
	get_viewport().size_changed.connect(fit)
	hide()


## ~720x480, centred in the map area between the top bar and the command
## panel; shrinks (and may cover the panel) when the scaled view is small.
func fit() -> void:
	if not is_inside_tree():
		return
	var vp: Vector2 = get_viewport_rect().size
	var w: float = minf(700.0, vp.x - 32.0)
	var room: float = vp.y - UiTheme.TOP_BAR_H - UiTheme.PANEL_H - 16.0
	var h: float = minf(440.0, room)
	var centre_y: float = (UiTheme.TOP_BAR_H - UiTheme.PANEL_H) / 2.0
	# Mockup: the attack banner sits above the window, never on top of it.
	var below: float = banner_bottom()
	if below > 0.0:
		var top: float = below + 6.0
		var bottom: float = vp.y - UiTheme.PANEL_H - 6.0
		if bottom - top >= 300.0:
			h = minf(h, bottom - top)
			offset_left = -w / 2.0
			offset_right = w / 2.0
			offset_top = top - vp.y / 2.0
			offset_bottom = top + h - vp.y / 2.0
			return
	if room < 360.0:
		# Not enough room above the panel: centre on the whole view instead.
		h = minf(440.0, vp.y - UiTheme.TOP_BAR_H - 16.0)
		centre_y = UiTheme.TOP_BAR_H / 2.0
	offset_left = -w / 2.0
	offset_right = w / 2.0
	offset_top = centre_y - h / 2.0
	offset_bottom = centre_y + h / 2.0


## Bottom edge of a visible attack-alert banner in this viewport, else 0.
func banner_bottom() -> float:
	for n: Node in get_tree().get_nodes_in_group("alert_banner"):
		var c: Control = n as Control
		if c != null and c.is_visible_in_tree():
			return c.get_global_rect().end.y
	return 0.0


func _scroll_wrap(tab_name: String, panel: PanelContainer, section: String) -> PanelContainer:
	var scroll := ScrollContainer.new()
	scroll.name = tab_name
	tabs.add_child(scroll)
	panel.set("section", section)
	scroll.add_child(panel)
	panel.name = "DiplomacyPanel"
	return panel


func open(tab: String, sel: Dictionary = {}) -> void:
	var opening: bool = not visible
	_sel = sel
	var i: int = maxi(TABS.find(tab), 0)
	# Mockup: the window shows its own section plus an Info tab
	# ("Build | Info"); hotkeys and the action grid open the others.
	for k: int in TABS.size():
		var trade_tools_available: bool = tab == "trade" and TABS[k] == "trade_tools"
		tabs.set_tab_hidden(k, k != i and TABS[k] != "info" and not trade_tools_available)
	tabs.current_tab = i
	if tab == "build":
		build_tab.set_selection(sel)
	if tab == "train":
		train_tab.building_filter = ActionCatalog.train_building(sel)
	var site: Town = Game.site(sel.get("site", ""))
	if tab == "trade" and site != null and site.owner != Game.PLAYER_TOWN:
		trade_tools.call("set_partner", site.owner)
	fit()
	UiMotion.reveal(self)
	refresh()
	if opening:
		_animate_items()


func close() -> void:
	UiMotion.dismiss(self)


func _on_tab_changed(index: int) -> void:
	refresh()
	if is_visible_in_tree():
		UiMotion.fade_in(tabs.get_tab_control(index))
		_animate_items()


func _animate_items() -> void:
	match current():
		"build":
			build_tab.animate_cards()
		"train":
			train_tab.animate_units()


func current() -> String:
	return TABS[tabs.current_tab]


func _process(delta: float) -> void:
	if not visible:
		return
	_timer += delta
	if _timer >= 0.5:
		_timer = 0.0
		fit()
		refresh()


func refresh() -> void:
	var t: String = current()
	_title.text = {"build": "Build", "train": "Train", "research": "Research", "trade": "Market", "trade_tools": "Market",
		"bank": "Bank", "diplomacy": "Diplomacy", "info": "Info"}[t].to_upper()
	match t:
		"build":
			build_tab.refresh()
		"train":
			train_tab.refresh()
		"research":
			research_tab.refresh()
		"trade":
			trade_board.refresh()
		"trade_tools":
			trade_tools.call("refresh")
		"bank":
			bank_tab.call("refresh")
		"diplomacy":
			diplomacy_tab.call("refresh")
		"info":
			info_label.text = InfoText.describe(_sel)

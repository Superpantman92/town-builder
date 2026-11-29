extends PanelContainer
## Top bar: stock / cap and net per minute, gold, population, clock, speed.

signal town_button_pressed

const SHOWN: Array[String] = ["wood", "stone", "iron", "grain"]

var _labels: Dictionary = {}
var _gold: Label
var _pop: Label
var _clock: Label
var _speed_buttons: Dictionary = {}
var _pause: Button


func _ready() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	theme = Theme.new()
	theme.default_font_size = 14
	add_child(row)
	for r: String in SHOWN:
		var l := Label.new()
		l.name = r.capitalize()
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.tooltip_text = "%s: stock / storage cap, net per minute. Half from outer fields, half from inner workshops." % r.capitalize()
		row.add_child(l)
		_labels[r] = l
	_gold = Label.new()
	_gold.name = "Gold"
	_gold.mouse_filter = Control.MOUSE_FILTER_PASS
	_gold.tooltip_text = "Gold: taxes (1 per 10 pop / min, x1.2 with a grain surplus), trade and raid loot"
	row.add_child(_gold)
	_pop = Label.new()
	_pop.name = "Population"
	_pop.mouse_filter = Control.MOUSE_FILTER_PASS
	_pop.tooltip_text = "Population / cap. Each inner building level costs 2, each unit 1. Houses raise the cap."
	row.add_child(_pop)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_clock = Label.new()
	_clock.name = "Clock"
	row.add_child(_clock)
	_clock.mouse_filter = Control.MOUSE_FILTER_PASS
	_clock.tooltip_text = "Match time. Rates are per minute."
	_pause = Button.new()
	_pause.name = "PauseButton"
	_pause.text = "⏸"
	_pause.toggle_mode = true
	_pause.tooltip_text = "Pause (P). Orders still work while paused."
	_pause.focus_mode = Control.FOCUS_NONE
	_pause.pressed.connect(func() -> void:
		Game.paused = _pause.button_pressed
		_refresh_speed())
	row.add_child(_pause)
	for s: float in Game.SPEEDS:
		var b := Button.new()
		b.text = "%dx" % int(s)
		b.toggle_mode = true
		b.tooltip_text = "Game speed %dx (%d)" % [int(s), Game.SPEEDS.find(s) + 1]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(Game.set_speed.bind(s))
		row.add_child(b)
		_speed_buttons[s] = b
	var town_btn := Button.new()
	town_btn.text = "Town (T)"
	town_btn.tooltip_text = "Open your town: buildings, fields, military"
	town_btn.focus_mode = Control.FOCUS_NONE
	town_btn.pressed.connect(func() -> void: town_button_pressed.emit())
	row.add_child(town_btn)
	Game.resources_changed.connect(_on_resources_changed)
	Game.speed_changed.connect(func(_s: float) -> void: _refresh_speed())
	refresh()
	_refresh_speed()


func _on_resources_changed(town_id: String) -> void:
	if town_id == Game.PLAYER_TOWN:
		refresh()


func refresh() -> void:
	var t: Town = Game.player_town()
	if t == null:
		return
	var net: Dictionary = Economy.net_rates(t)
	for r: String in SHOWN:
		var text: String = "%s %d/%d %s" % [r.capitalize(), int(t.stock[r]), int(Economy.cap(t, r)), _signed(float(net[r]))]
		if r == "grain":
			text = "Grain %d/%d %s (upkeep %d)" % [int(t.stock[r]), int(Economy.cap(t, r)), _signed(float(net[r])), int(Economy.upkeep(t))]
		(_labels[r] as Label).text = text
	_gold.text = "Gold %d %s" % [int(t.stock["gold"]), _signed(float(net["gold"]))]
	_pop.text = "Pop %d/%d" % [Economy.population(t), Economy.pop_cap(t)]
	_clock.text = Game.format_clock(Game.clock)


func _refresh_speed() -> void:
	if _pause != null:
		_pause.set_pressed_no_signal(Game.paused)
	for s: float in _speed_buttons:
		(_speed_buttons[s] as Button).button_pressed = is_equal_approx(s, Game.speed)


static func _signed(v: float) -> String:
	return ("+%.1f" % v) if v >= 0.0 else ("%.1f" % v)

extends PanelContainer
## Short illustrated "How to play" panel (coloured icon chips + text).

signal closed

const TOPICS: Array = [
	[Color(0.55, 0.38, 0.2), "Economy", "Wood, Stone, Iron, Grain + Gold. 50/50 rule: half comes from the 8 outer fields (raidable, burnable), half from inner workshops (safe). Keep grain positive or units desert."],
	[Color(0.7, 0.7, 0.72), "Building", "Open your Town (T). One build queue; Town Hall caps other buildings at 2x its level. Houses raise the pop cap."],
	[Color(0.2, 0.4, 0.85), "Training", "Barracks, Archery Range and Siege Workshop train units in batches (Military tab). Blacksmith adds damage, armour and tools."],
	[Color(0.85, 0.6, 0.2), "Raids vs captures", "Send army: RAID loots stock and can burn fields; CAPTURE breaches the wall and takes the town (needs 10+ survivors). Recall before 75% of the road."],
	[Color(0.85, 0.15, 0.1), "Warnings and intel", "A red banner warns you of attacks. Watchtower levels reveal ETA, attacker, size, composition and exact counts."],
	[Color(0.3, 0.65, 0.3), "Meet on road vs hold", "Meet on road: fight without walls at a node on their path; win = outskirts safe. Hold at town: wall bonus, but raiders plunder fields."],
	[Color(0.88, 0.66, 0.16), "Trade and alliances", "Market: swap 3:1 (2:1 at L5) or post offers to rivals. Exchange: buy/sell for gold. Embassy: allies share intel and can't attack each other."],
	[Color(0.55, 0.25, 0.7), "Win", "Hold 3 of the 4 towns to win. Lose when your last town falls. No AI attacks you in the first 5 minutes."],
]


func _ready() -> void:
	name = "HowToPlay"
	custom_minimum_size = Vector2(620, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	var title := Label.new()
	title.text = "How to play"
	title.add_theme_font_size_override("font_size", 24)
	col.add_child(title)
	for t: Array in TOPICS:
		var row := HBoxContainer.new()
		var chip := ColorRect.new()
		chip.color = t[0]
		chip.custom_minimum_size = Vector2(22, 22)
		chip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(chip)
		var l := Label.new()
		l.text = "%s: %s" % [t[1], t[2]]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(570, 0)
		l.add_theme_font_size_override("font_size", 13)
		row.add_child(l)
		col.add_child(row)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(func() -> void:
		hide()
		closed.emit())
	col.add_child(close)

extends ScreenPanel
## How to Play cheat sheet (C3): the rules in a few lines, then every key.

var _keys: GridContainer

const TOPICS: Array = [
	[Color(0.55, 0.38, 0.2), "Economy", "Nothing produces until you build it. Press Build: the camera frames your town and the free plots glow. Green outside plots take Woodcutter, Quarry, Iron Mine and Farm; gold plots inside the walls take Sawmill / Stonemason / Foundry / Mill (gold income) and every civic building. Esc or right-click leaves build mode. Gold is the only currency; every resource has a market price shown under it in the top bar. Town Hall 1/2/3 allows 7/11/15 plots and caps building levels. Outside plots give +25%, but every raided outer tile burns; repair it to produce again. Keep grain positive or units desert."],
	[Color(0.7, 0.7, 0.72), "Select, then act", "Left-click anything: the bottom panel shows its portrait and its buttons. Click a building, then Upgrade. Click an empty plot, then Build. Every action is a button; right-click only repeats one."],
	[Color(0.2, 0.4, 0.85), "Training", "Select the Military and press Train: every footman, spearman, slinger and archer trains there in one shared queue, grouped Infantry / Ranged with each unit's counters; higher Military levels unlock the better units. Catapults train at the Siege Workshop, which needs the Town Hall at its max level. Click a unit card for 1, Shift for 5, Ctrl for as many as you can afford. Every recruit joins your army wherever it is. The town centre only does Build Population (grain for citizens: each adds +2% output and eats 2 grain/min) and Upgrade."],
	[Color(0.85, 0.6, 0.2), "Armies and orders", "Early on you have one army. The Army button selects it and centres the camera. Choose Attack or Raid and click a town. Military Intelligence (Military 2 research) unlocks Split and New Army. The Select Army shortcut then cycles your armies."],
	[Color(0.75, 0.3, 0.2), "Combat", "Counters matter: footmen cut down archers in melee, archers and slingers shred footmen at range, spearmen guard catapults and stop charges, crossbows pierce armour, catapults smash walls but barely scratch troops. Archers get free volleys while the enemy closes, so put a melee screen in front. Stances on the army panel: Aggressive hits harder and takes more, Shield Wall shrugs off arrows but is slow and never chases, Skirmish lets archers back off from melee. Press the active stance again for Balanced. Every battle you fight or see files a report (click the toast, or Military tab > Battle Reports)."],
	[Color(0.85, 0.15, 0.1), "Enemy towns", "Click a rival: Raid, Capture (pick an army, then Send), Offer Alliance, Trade, Send Gift, View Intel. A red banner warns you of incoming attacks."],
	[Color(0.85, 0.6, 0.2), "Intel", "Enemy armies disappear outside your territory and the roads you can see. Build a Watchtower to see farther and learn more from attack warnings and advisor reports. The first report arrives at 10:00. Reopen it from the Log."],
	[Color(0.88, 0.66, 0.16), "Trade and alliances", "Every town posts a standing ask per resource from minute one: N units for 1 gold, N 1..5. Hover a top-bar resource chip to set your ask, see the stock-market arrow and reserve, and List surplus. Hover Gold to buy from the cheapest seller first; a bid of K units per gold accepts sellers at K:1 or better, while Any price allows the Bank's 1.5g/unit fallback. The Bank always buys at 1g per 8 units. Market L1 (15 wood, 10 stone, 10s at Town Hall 1) unlocks posting and taking player-to-player resource-for-resource trades (no gold): 25/250/1000 units per offer, 3/4/5 active slots, no expiry, Take 1 or Take all, and a 10/12/15% seller / 5/6/8% taker gold bonus capped at 4/8/15g per rolling minute. The Bank matches compatible offers automatically. Embassy: allies share intel and can't attack each other."],
	[Color(0.55, 0.25, 0.7), "Win", "Hold at least three quarters of the towns to win. You lose when your last town falls. No AI attacks you in the first 6 minutes."],
]


func _init() -> void:
	super("How to Play", Vector2(720, 520))
	name = "HowToPlay"
	for t: Array in TOPICS:
		var row := HBoxContainer.new()
		var chip := ColorRect.new()
		chip.color = t[0]
		chip.custom_minimum_size = Vector2(16, 16)
		chip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(chip)
		var l := RichTextLabel.new()
		l.bbcode_enabled = true
		l.fit_content = true
		l.scroll_active = false
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.text = "[b][color=#E2B54A]%s[/color][/b]  %s" % [t[1], t[2]]
		row.add_child(l)
		content.add_child(row)
	add_heading("Touch controls")
	add_text("Tap the map to select. Drag with one finger to pan, and pinch with two to zoom. Hold a site or road to use the selected army’s context order. While choosing a target or building plot, hold the map to cancel.")
	add_heading("Keys")
	_refresh_keys()


func open() -> void:
	_refresh_keys()
	super()


func _refresh_keys() -> void:
	if _keys != null:
		_keys.free()
	_keys = Keybinds.build_grid()
	content.add_child(_keys)

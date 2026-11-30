extends ScreenPanel
## How to Play cheat sheet (C3): the rules in a few lines, then every key.

const TOPICS: Array = [
	[Color(0.55, 0.38, 0.2), "Economy", "Nothing produces until you build it. Press Build (Q or the HUD button): the camera frames your town and the free plots glow. Green outside plots take Woodcutter, Quarry, Iron Mine and Farm; gold plots inside the walls take Sawmill / Stonemason / Foundry / Mill (gold income) and every civic building. Esc or right-click leaves build mode. Gold is the only currency; every resource has a market price shown under it in the top bar. Town Hall 1/2/3 allows 7/11/15 plots and caps building levels. Outside plots give +25%, but every raided outer tile burns; repair it to produce again. Keep grain positive or units desert."],
	[Color(0.7, 0.7, 0.72), "Select, then act", "Left-click anything: the bottom panel shows its portrait and its buttons. Click a building, then Upgrade (U). Click an empty plot, then Build. Every action is a button; right-click only repeats one."],
	[Color(0.2, 0.4, 0.85), "Training", "Select a Barracks (footmen), Archery Range (archers) or Siege Workshop (catapults) and press Train (E): each trains only its own units. Click a unit card for 1, Shift for 5, Ctrl for as many as you can afford. Every recruit joins your army wherever it is. The town centre only does Build Population (6, grain for citizens: each adds +2% output and eats 0.5 grain/min) and Upgrade (U)."],
	[Color(0.85, 0.6, 0.2), "Armies and orders", "Early on you have one army. Space (or the HUD Army button) selects it and centres the camera; Period jumps to the latest battle. Then Attack (A) or Raid (R) and click a town. Defend Walls (W), Defend Outskirts (O), Halt (H), Return (B), Retreat (X). Military Intelligence (Watchtower 2 research) unlocks Split (S) and New Army (N); Space then cycles your armies."],
	[Color(0.85, 0.15, 0.1), "Enemy towns", "Click a rival: Raid, Capture (pick an army, then Send), Offer Alliance, Trade, Send Gift, View Intel. A red banner warns you of incoming attacks."],
	[Color(0.85, 0.6, 0.2), "Intel", "Enemy armies disappear outside your territory and the roads you can see. Build a Watchtower to see farther and learn more from attack warnings and advisor reports. The first report arrives at 10:00. Reopen it from the Log."],
	[Color(0.88, 0.66, 0.16), "Trade and alliances", "Market L1 (15 wood, 10 stone, 10s at Town Hall 1) unlocks the trade board, Quick Swap, the Bank and the Exchange. Trade board (K): sell one resource and accept one or more resources (or gold) per lot. The Bank matches compatible offers between different owners automatically; each click takes one lot and Take All fills up. Selling earns 20/25/30% of the market value in gold by Market level; taking earns you 10/13/16% (no fee), capped at 4/8/15g per rolling minute. L2 adds price trends, L3 adds Bulk Sell. Quick Swap is 3:1 (2:1 at L3). The Bank buys at 45% and sells every resource at 130% of market, with one-click Sell surplus and Sell surplus grain (also on the top bar). Exchange sells keep the falling spread and the per-minute volume cap. Embassy: allies share intel and can't attack each other."],
	[Color(0.55, 0.25, 0.7), "Win", "Hold 3 of the 4 towns to win. You lose when your last town falls. No AI attacks you in the first 6 minutes."],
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
	add_heading("Keys")
	content.add_child(Keybinds.build_grid())

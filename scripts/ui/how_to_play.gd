class_name HowToPlay
extends ScreenPanel
## A short illustrated tour with links into the reference.

signal article_requested(id: String)

const TOPICS: Array = [
	["maps", "terrain_ford", "Choose your map",
		"Preview the layout in New Game. Classic has fixed capitals and alternate roads, Riverlands has contested crossings, Highlands has passes, and Crossroads has loops. Copy the seed to share a layout."],
	["campaign", "crest", "Learn through play",
		"Launch The Road to the Crown from Campaign, or enable Guided match in New Game for a skippable checklist. Campaign missions unlock in order, and optional objectives award stars."],
	["economy", "town_hall", "Build a town",
		"Select Build and choose a highlighted plot. Outside plots boost harvests and are exposed to raids. Inside plots house workshops and civic buildings. Upgrade the Town Hall for more space. Keep grain coming in to feed citizens and troops."],
	["armies", "military", "Train and organize armies",
		"Train soldiers at the Military and siege units at the Siege Workshop. Recruits are assigned automatically. Open Armies in the top bar to set a rally army, transfer stacks, split or merge. Research Military Intelligence to field more than one army."],
	["routes", "terrain_forest", "Plan a march",
		"Select an army, choose Attack or Raid, then select a target. Click a road junction first to preview a detour and its ETA. Fords slow armies, passes and bridges narrow the front, and marching on a forest track charts it on the minimap."],
	["stances", "stance_defensive", "Fight and review",
		"Mix melee and ranged units to cover their weaknesses. Choose a stance, then use terrain and commanders to protect your line. Select a battle to give live orders. Open its report for the outcome, counters and morale swings."],
	["sieges", "siege_engine", "Take or defend a town",
		"Raid exposed plots to plunder resources. To take a defended site, assault when you can breach it, or invest it to build siege engines and starve the garrison. Defenders can repair, sally, or send relief."],
	["intel", "watchtower", "See enemies coming",
		"Watchtower upgrades reveal more of the roads and improve warnings and advisor reports. Allies share sightings. Reopen an advisor report from the Log."],
	["diplomacy", "embassy", "Make agreements",
		"Open Diplomacy to propose a pact or alliance and answer requests from the lord feed. Use Together to stage a joint attack, or Ask aid when under threat. Negotiate terms to end a war."],
	["market", "market", "Trade at the Market",
		"Open the Market and press Sell 10 to turn spare goods into gold at once.\nPress Buy 10 to spend gold; the goods arrive by cart from a lord's town.\nPrices move: plenty makes a resource cheap, shortage makes it dear."],
	["caravans", "trader", "Protect trade on the road",
		"Goods you buy travel on caravans. Show their routes with Trade on the minimap. A trade pact gives caravans safe passage; an embargo stops a rival's trade with you. Lords may also ask you for goods or offer a deal: Accept or Decline."],
	["edicts", "build_population", "Manage town mood",
		"Open Edicts & Mood to see what affects your people. Issue an edict to change production, trade or defence for a time. Your actions also shape your reputation with other lords."],
	["wonders", "build", "Raise wonders and claim titles",
		"Open Wonders & Titles from the crown strip. Pay for a wonder in stages, or claim a title when you are eligible. Titles bring bonuses and duties. Other lords can contest them and eligible lords can vote."],
	["crises", "alert", "Respond to crises",
		"An invasion, revolt, famine or succession dispute can change the late game. Follow the alert in the crown strip, then open Wonders & Titles to see who is affected and how you can respond."],
	["winning", "crest", "Win the match",
		"Use the crown strip to track the target and see who is ahead. Build up towns, take forts, win fights and reach milestones to earn crowns. Holding enough towns can also win. The end screen shares your match chronicle."],
	["settings", "info", "Make the game easier to read",
		"Settings offers text size, UI scale, high contrast, a color-blind palette, Reduce Motion and shortcut rebinding. Turn on Don't show hints there to hide first-time system hints."],
	["photo_mode", "intel", "Take a photo",
		"Open Photo from the pause menu to fly the camera, preview lighting and capture a PNG with the interface hidden."],
]

var _keys: GridContainer
var _article_button: Button


func _init() -> void:
	super("How to Play", Vector2(720, 560))
	name = "HowToPlay"
	for topic: Array in TOPICS:
		_add_card(topic)
	add_heading("Touch controls")
	add_text("Tap to select, drag with one finger to pan and pinch to zoom. Hold a site or road to give the selected army a context order. Hold the map while choosing a target or plot to cancel.")
	add_heading("Keyboard shortcuts")


func _add_card(topic: Array) -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	content.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.GAP)
	card.add_child(row)
	var icon: TextureRect = UiTheme.icon_rect(topic[1], 48)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(copy)
	var heading := Label.new()
	heading.theme_type_variation = "Heading"
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.text = topic[2]
	copy.add_child(heading)
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = topic[3]
	copy.add_child(body)
	var more := Button.new()
	more.name = "Read_" + String(topic[0])
	more.text = "Read more"
	more.accessibility_name = "Read more about " + heading.text.to_lower()
	more.theme_type_variation = "TextLink"
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	more.custom_minimum_size.y = TouchMap.CONTROL_TARGET if TouchMap.available() else 28.0
	more.pressed.connect(_open_article.bind(topic[0], more))
	copy.add_child(more)


func _open_article(id: String, button: Button) -> void:
	_article_button = button
	article_requested.emit(id)


func return_from_article() -> void:
	UiMotion.reveal(self)
	if _article_button != null:
		_article_button.grab_focus()


func open() -> void:
	if _keys != null:
		_keys.free()
	_keys = Keybinds.build_grid()
	content.add_child(_keys)
	super()

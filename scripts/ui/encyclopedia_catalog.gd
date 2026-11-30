class_name EncyclopediaCatalog
extends RefCounted
## Reference articles built from the same definitions the game uses.

class Article extends RefCounted:
	var id: String
	var section: String
	var title: String
	var icon: String
	var body: String
	var links: Array[String]
	var keywords: String

	func _init(p_id: String, p_section: String, p_title: String, p_icon: String,
			p_body: String, p_links: Array[String], p_keywords: String) -> void:
		id = p_id
		section = p_section
		title = p_title
		icon = p_icon
		body = p_body
		links = p_links
		keywords = p_keywords


var articles: Dictionary[String, Article] = {}
var sections: Array[String] = []
var _section: String


func _init() -> void:
	_basics()
	_resources()
	_buildings()
	_units()
	_routes()
	_combat()
	_diplomacy()
	_trade_roads()
	_late_game()


func search(query: String, section: String = "") -> Array[Article]:
	var matches: Array[Article] = []
	var words: PackedStringArray = query.strip_edges().to_lower().split(" ", false)
	for article: Article in articles.values():
		if not section.is_empty() and article.section != section:
			continue
		var haystack: String = ("%s %s %s %s" % [article.title, article.section, article.keywords, article.id]).to_lower()
		var matched: bool = true
		for word: String in words:
			if not haystack.contains(word):
				matched = false
				break
		if matched:
			matches.append(article)
	return matches


func _add(id: String, title: String, icon: String, body: String,
		links: Array[String] = [], keywords: String = "") -> void:
	if _section not in sections:
		sections.append(_section)
	articles[id] = Article.new(id, _section, title, icon, body, links, keywords)


static func _amount(value: Variant) -> String:
	return String.num(float(value), 4).trim_suffix(".0")


static func _percent(value: Variant) -> String:
	return _amount(float(value) * 100.0) + "%"


static func _cost(costs: Dictionary) -> String:
	var parts: PackedStringArray = []
	for id: String in Defs.RESOURCE_IDS:
		var amount: float = float(costs.get(id, 0))
		if amount > 0.0:
			parts.append("%s %s" % [_amount(amount), String(Defs.resources[id]["name"]).to_lower()])
	return ", ".join(parts) if not parts.is_empty() else "Free"


static func _time(seconds: Variant) -> String:
	var s: float = float(seconds)
	if s >= 60.0 and fmod(s, 60.0) == 0.0:
		return "%s min" % _amount(s / 60.0)
	return "%s s" % _amount(s)


func _basics() -> void:
	_section = "Getting started"
	_add("maps", "Seeded maps", "terrain_ford",
		"New Game previews the towns, roads and landmarks before you start. Choose a style, size and number of rivals, then copy or enter a seed to share the layout. Restart repeats the setup.\n\nClassic follows the four-capital layout. Riverlands pushes armies toward crossings, Highlands toward defensible passes, and Crossroads offers loops and alternate approaches.",
		["routes", "campaign", "winning"], "classic riverlands highlands crossroads map seed")
	_add("campaign", String(Defs.campaign["title"]), "crest",
		"Choose Campaign from the title screen. Each mission introduces another system on a fixed map. Complete every required objective together to unlock the next mission. Optional objectives award stars at victory. Skip Story in the briefing or enable Reduce Motion to skip the camera sequences.",
		["maps", "winning", "settings"], "campaign missions stars story")
	_add("economy", "Town economy", "town_hall",
		"Select Build to see the available plots. Outside plots boost production and can burn in raids. Inside plots house workshops and civic buildings. Upgrade the Town Hall for more plots, storage and advanced buildings. Use Build Population at the town centre to grow output while keeping enough grain for citizens and soldiers.",
		["building_town_hall", "building_farm", "building_storehouse", "resource_grain", "market", "edicts"])
	_add("armies", "Armies and rallying", "military",
		"New recruits join the rally army if it is standing in town, or the home army. If all armies are away and every slot is filled, recruits walk to the rally army or the oldest army. Research Military Intelligence at the Military to unlock multiple armies.\n\nOpen Armies in the top bar to set a rally army, split or merge armies, or move unit stacks between armies standing at the same place. Drag a stack or use the count slider and Move to army. Select an army before giving a march order.",
		["building_military", "routes", "stances", "joint_attacks"], "army cards train rally split merge")
	_add("intel", "Intel and fog of war", "watchtower",
		"Build a Watchtower to extend road visibility and improve attack warnings and advisor reports. Allies share sightings. Reopen reports from the log. The minimap remembers forest tracks charted by your armies, and map-wide intel reveals tracks across the realm.",
		["building_watchtower", "route_track", "diplomacy"], "scouting advisor reports")
	_add("winning", "Winning the match", "crest",
		"The crown strip shows your standing and the target for this match. A standard match is a race to %d crowns. Towns, forts, upgrades, wins in battle, raids, milestones and late-game achievements can all contribute. You can also win through territory. Losing your last town ends your bid for the realm. The end screen recounts the decisive events in the match chronicle." % Crowns.target(),
		["wonders", "titles", "crises", "campaign"], "crowns victory chronicle")
	_add("edicts", "Town mood and realm edicts", "town_hall",
		"Open Edicts & Mood to see how food, military events and local conditions affect your towns. Low mood can lead to unrest. Edicts make temporary changes to production, trade or defence and can affect your reputation with other lords.",
		["economy", "diplomacy", "resource_grain"], "reputation unrest")
	_add("settings", "Settings and accessibility", "info",
		"Settings are shared between the title screen and pause menu. Adjust text size, UI scale, contrast, the color-blind palette, camera speed and audio. Reduce Motion skips camera transitions and shake. Use Tab and the arrow keys to navigate menus, or rebind shortcuts under Keyboard shortcuts. In a match, the shortcut list opens with F1 by default.\n\nTurn on Don't show hints to hide first-time system hints. The encyclopedia is always available from the pause menu.",
		["maps", "photo_mode"], "controls accessibility keybinds")
	_add("photo_mode", "Photo mode", "info",
		"Choose Photo from the pause menu to frame the realm. Fly with WASD and Q/E, look with right-drag, or use the on-screen touch controls. Preview a time of day and capture a PNG with the interface hidden. In the browser the picture downloads. On desktop it saves to Pictures or the game's user folder.",
		["settings", "wonders"], "camera screenshot")


func _resources() -> void:
	_section = "Resources"
	var producers: Dictionary = {
		"wood": ["building_woodcutter", "building_sawmill"], "stone": ["building_quarry", "building_stonemason"],
		"iron": ["building_iron_mine", "building_foundry"], "grain": ["building_farm", "building_mill"],
		"gold": ["caravans", "winning"],
	}
	var descriptions: Dictionary = {
		"wood": "Build and upgrade your town using wood from Woodcutters and Sawmills.",
		"stone": "Stone from Quarries and Stonemasons is used throughout the town, especially in walls.",
		"iron": "Iron Mines and Foundries supply iron for advanced buildings, units and research.",
		"grain": "Farms and Mills supply grain. Soldiers and citizens consume it. If the granary runs dry, soldiers can desert.",
		"gold": "Gold pays for units, wages, marches and purchases. Earn it through town income, trading, and successful raids.",
	}
	for id: String in Defs.RESOURCE_IDS:
		var entry: Dictionary = Defs.resources[id]
		var capped: bool = not String(entry.get("capped_by", "")).is_empty()
		var storage: String = "The Town Hall and Storehouse set the storage cap." if capped else "Gold has no storage cap."
		var links: Array[String] = ["economy", "market"]
		links.append_array(producers.get(id, []))
		if capped:
			links.append("building_storehouse")
		_add("resource_" + id, entry["name"], id, "%s\n\n%s" % [descriptions.get(id, ""), storage], links)


func _buildings() -> void:
	_section = "Buildings"
	var descriptions: Dictionary = {
		"town_hall": "Increases plot count, storage, taxes and the levels available to other buildings.",
		"wall": "Fortifies the town centre and protects defenders at the walls.",
		"military": "Trains non-siege units in one shared queue and offers Military Intelligence research.",
		"siege_workshop": "Trains siege units once your Town Hall reaches its highest level.",
		"blacksmith": "Research weapons, armour and tools.",
		"market": "Unlocks the trade board and access to the Lumbria Exchange.",
		"embassy": "Opens formal diplomacy and provides alliance slots.",
		"watchtower": "Improves road visibility, advisor reports and incoming attack warnings.",
		"storehouse": "Adds storage capacity. The hideout protects part of your stock from raids.",
	}
	var related: Dictionary = {
		"town_hall": ["wonders"], "wall": ["sieges"], "military": ["armies"],
		"siege_workshop": ["sieges"], "blacksmith": ["counters"], "market": ["market", "caravans"],
		"embassy": ["diplomacy", "joint_attacks", "aid"], "watchtower": ["intel"],
	}
	for id: String in Defs.building_order:
		var entry: Dictionary = Defs.building(id)
		var links: Array[String] = ["economy"]
		links.append_array(related.get(id, []))
		var placement: String = "Outside plot" if entry["zone"] == "outside" else "Inside plot"
		if not bool(entry.get("uses_plot", true)):
			placement = "Town centre"
		var lines: PackedStringArray = [placement, ""]
		var description: String = descriptions.get(id, "")
		if not description.is_empty():
			lines.append(description)
			lines.append("")
		if entry["zone"] == "outside":
			lines.append("Outside production bonus: +%s." % _percent(Defs.econ("outside_bonus")))
		elif id == "storehouse":
			var effects: Dictionary = entry["effects"]
			lines.append("From level %d, %s of stored resources are hidden from raids." % [
				int(effects["hideout_from_level"]), _percent(Defs.econ("hideout_share"))])
		var output: Dictionary = entry.get("output", {})
		if not output.is_empty():
			lines.append("Production shown at base rates.")
		lines.append("")
		for res: String in output:
			links.append("resource_" + res)
		var levels: Array = entry["levels"]
		for i: int in levels.size():
			var level: Dictionary = levels[i]
			var lv: int = i + 1
			var details: PackedStringArray = [_cost(level["cost"]), _time(level["time"])]
			if id != "town_hall":
				details.append("Town Hall %d" % Town.town_hall_needed(id, lv))
			var base_rates: Dictionary = Economy.base_output(id, lv)
			for res: String in base_rates:
				details.append("%s %s/min" % [_amount(base_rates[res]), String(Defs.resources[res]["name"]).to_lower()])
			if id == "town_hall":
				details.append("%d plots, %d storage per resource, %d build slots, %s tax gold/min" % [
					int(Defs.effect_at(id, "plot_cap", lv)), int(Defs.effect_at(id, "storage_cap", lv)),
					int(Defs.effect_at(id, "build_queue_slots", lv)), _amount(Defs.effect_at(id, "taxes_gold_per_min", lv))])
			elif id == "storehouse":
				details.append("+%s storage per resource" % _amount(Defs.effect_at(id, "storage_bonus", lv)))
			elif id == "embassy":
				var slots: Array = entry["effects"]["ally_slots"]
				details.append("Alliance slots: %d" % int(slots[mini(lv, slots.size() - 1)]))
			elif id == "wall":
				details.append("Defender armour and accuracy: +%s" % _percent(Military.wall_defence_bonus(lv)))
			lines.append("Level %d · %s" % [lv, " · ".join(details)])
		for unit_id: String in Defs.unit_order:
			var unit: Dictionary = Defs.unit(unit_id)
			if (unit["requires"] as Dictionary).has(id):
				links.append("unit_" + unit_id)
		_add("building_" + id, entry["name"], id, "\n".join(lines), links)


func _units() -> void:
	_section = "Units"
	for id: String in Defs.unit_order:
		var unit: Dictionary = Defs.unit(id)
		var role: String = Combat.role_of(id)
		var lines: PackedStringArray = [
			"%s · Base stats before research, terrain and stance" % Combat.role_name(role), "",
			"Training cost: %s" % _cost(unit["cost"]),
			"Training time: %s" % _time(unit["train_time"]),
			"Upkeep per minute: %s grain, %s gold" % [_amount(unit["upkeep"]), _amount(unit["gold_upkeep"])], "",
			"Health: %s · Armour: %s" % [_amount(unit["hp"]), _amount(unit["armour"])],
			"Damage: %s–%s · Attack interval: %s" % [
				_amount(unit["damage_min"]), _amount(unit["damage_max"]), _time(unit["attack_interval"])],
			"Range: %s m · Accuracy: %s" % [_amount(unit["range"]), _percent(unit["accuracy"])],
			"Battle speed: %s m/s · Carry: %s" % [_amount(unit["speed"]), _amount(unit["carry"])],
		]
		var links: Array[String] = ["armies", "counters", "stances", "resource_grain"]
		var requires: Dictionary = unit["requires"]
		for building: String in requires:
			lines.append("Requires %s level %d." % [Defs.building(building)["name"], int(requires[building])])
			links.append("building_" + building)
		var hint: String = Combat.counter_hint(id)
		if not hint.is_empty():
			lines.append_array(["", hint])
		_add("unit_" + id, unit["name"], id, "\n".join(lines), links, role)


func _routes() -> void:
	_section = "Roads"
	var route_types: Dictionary = Terrain.cfg()["routes"]
	var related: Array[String] = ["maps", "terrain", "caravans"]
	for id: String in route_types:
		related.append("route_" + id)
	_add("routes", "Routes and detours", "terrain_ford",
		"During Attack or Raid targeting, select a road junction before selecting the destination to preview a detour and its ETA. Select the junction again to clear it. Hover a road to inspect its march speed and battle terrain. Armies chart forest tracks for the minimap as they march.",
		related, "classic roads highway ford pass track bridge waypoint march")
	var icons: Dictionary = {"ford": "terrain_ford", "pass": "terrain_hill", "track": "terrain_forest", "bridge": "terrain_bridge"}
	var terrain_links: Dictionary = {"ford": "ford", "pass": "pass", "track": "forest", "bridge": "bridge"}
	for id: String in route_types:
		var route: Dictionary = TradeRoads.route_cfg(id)
		var terrain_id: String = terrain_links.get(id, "")
		var links: Array[String] = ["routes", "caravans"]
		if not terrain_id.is_empty():
			links.append("terrain_" + terrain_id)
		_add("route_" + id, Terrain.route_name(id), icons.get(id, "intercept"),
			"Army march speed: %s of normal\nCaravan speed: %s of base\nCaravan ambush risk multiplier: ×%s" % [
				_percent(Terrain.route_speed(id)), _percent(route["speed"]), _amount(route["risk"])], links)


func _combat() -> void:
	_section = "Combat"
	var stances: Array[String] = ["counters", "terrain", "morale"]
	for id: String in Combat.stance_ids():
		stances.append("stance_" + id)
	_add("stances", "Combat stances", "stance_defensive",
		"Choose a stance from the army panel before a battle. A stance changes how soldiers march, fight and retreat. Select the active stance again to return to Balanced. Forest terrain prevents Skirmish kiting.",
		stances)
	var descriptions: Dictionary = {
		"aggressive": "Charges and strikes first, dealing more damage and taking more in return.",
		"balanced": "The default stance.",
		"defensive": "Absorbs incoming fire at the cost of speed and damage. Does not pursue.",
		"skirmish": "Ranged troops kite away from melee where terrain allows. Armies retreat earlier.",
	}
	for id: String in Combat.stance_ids():
		var stance: Dictionary = Combat.stance(id)
		_add("stance_" + id, Combat.stance_name(id), "stance_defensive" if id == "balanced" else "stance_" + id,
			"%s\n\nDamage dealt: %s\nMelee damage taken: %s\nRanged damage taken: %s\nBattle speed: %s\nMarch speed: %s\nRanged attack interval: %s" % [
				descriptions.get(id, ""), _percent(stance["dealt"]), _percent(stance["taken_melee"]),
				_percent(stance["taken_ranged"]), _percent(stance["battle_speed"]),
				_percent(stance["march_speed"]), _percent(stance["ranged_interval"])],
			["stances", "terrain", "morale"], "defensive" if id == "defensive" else "")
	var counters: Dictionary = Combat.cfg()["counters"]
	var lines: PackedStringArray = ["Mix a melee screen with ranged troops. Ranged units can loose volleys before the enemy closes. The multipliers below apply to damage against each named target role. Unlisted matchups use the normal multiplier.", ""]
	for role: String in counters:
		var targets: Dictionary = counters[role]
		var matchups: PackedStringArray = []
		for target: String in targets:
			if float(targets[target]) != 1.0:
				matchups.append("%s ×%s" % [Combat.role_name(target), _amount(targets[target])])
		if not matchups.is_empty():
			lines.append("%s → %s" % [Combat.role_name(role), ", ".join(matchups)])
	_add("counters", "Unit counters", "spearman", "\n".join(lines),
		["unit_footman", "unit_spearman", "unit_bowman", "unit_crossbowman", "stances", "reports"])
	var types: Dictionary = Terrain.cfg()["types"]
	var terrain_articles: Array[String] = ["routes", "stances"]
	for id: String in types:
		terrain_articles.append("terrain_" + id)
	_add("terrain", "Battle terrain", "terrain_hill",
		"The terrain of the road or junction affects the battle fought there. Chokepoints compress the front, hills favour defenders, and forests penalize ranged troops. A siege at the walls uses its own rules.",
		terrain_articles, "ford bridge pass forest hill open field")
	for id: String in types:
		var terrain: Dictionary = types[id]
		var facts: PackedStringArray = []
		if terrain.has("front_half_width"):
			facts.append("Battle front width: %s m" % _amount(2.0 * float(terrain["front_half_width"])))
		if terrain.has("ranged_accuracy"):
			facts.append("Ranged accuracy: %s of normal" % _percent(terrain["ranged_accuracy"]))
		if bool(terrain.get("no_kite", false)):
			facts.append("Skirmish kiting is blocked.")
		if terrain.has("defender_dealt"):
			facts.append("Defender damage: %s of normal" % _percent(terrain["defender_dealt"]))
		if terrain.has("defender_ranged_range"):
			facts.append("Defender ranged reach: %s of normal" % _percent(terrain["defender_ranged_range"]))
		if terrain.has("attacker_dealt"):
			facts.append("Attacker damage: %s of normal" % _percent(terrain["attacker_dealt"]))
		var icon: String = "terrain_hill" if id == "pass" else "terrain_" + id
		_add("terrain_" + id, terrain["name"], icon if id != "open" else "attack",
			"\n".join(facts) if not facts.is_empty() else "The battle uses an open front with standard combat modifiers.",
			["terrain", "routes", "stances"])
	var morale: Dictionary = Defs.commanders["morale"]
	_add("morale", "Morale and commanders", "commander",
		"As a group takes losses it can rout, spreading shock to nearby allies. Commanders and Shield Wall can steady a line, and a fallen commander shocks the whole army. Surviving armies earn veterancy from fights.\n\nBase group rout threshold: %s alive\nCascade radius: %s m\nShock from a fallen commander: +%s" % [
			_percent(morale["group_rout_share"]), _amount(morale["cascade_radius"]), _percent(morale["commander_shock"])],
		["stance_defensive", "reports", "armies"], "rout veterancy shield wall retreats")
	_add("reports", "Battle reports", "log",
		"Select a live battle or its minimap marker for the battle panel. Use its orders to react as the fight unfolds. When the battle ends, open the report from its toast or from Military → Battle Reports. Reports record the outcome and help explain why an army won or lost.",
		["counters", "morale", "stances"])
	var siege: Dictionary = Defs.load_json("res://data/siege.json")
	var engines: Dictionary = siege["engines"]
	var siege_lines: PackedStringArray = [
		"Assault a weakened gate or invest the town to build engines and drain its food. Defenders can repair, sally out or bring a relief army. Select the camp or besieged town for its siege panel.", "",
		"On-site engine costs and build times",
	]
	for id: String in siege["engine_order"]:
		var engine: Dictionary = engines[id]
		siege_lines.append("%s · %s · %s" % [engine["name"], _cost(engine["cost"]), _time(engine["time_s"])])
	_add("sieges", "Sieges and camps", "siege_engine", "\n".join(siege_lines),
		["building_wall", "building_siege_workshop", "unit_catapult", "unit_siege_engine", "aid"], "invest assault engines sally")


func _diplomacy() -> void:
	_section = "Diplomacy"
	var treaty: Dictionary = Treaties.cfg()
	var durations: Dictionary = treaty["durations_s"]
	_add("diplomacy", "Treaties and alliances", "embassy",
		"Open Diplomacy from the top bar. An Embassy enables formal agreements. An alliance shares intel and lets you fight and defend together. Watch the lord feed for offers and their deadlines. Sending a gift can improve relations, and breaking an agreement damages trust.",
		["building_embassy", "pacts", "joint_attacks", "aid", "trade_pacts", "embargoes", "peace_terms"])
	_add("pacts", "Pacts and ceasefires", "alliance",
		"Use a non-aggression pact to secure peace with another lord for %s. A ceasefire stops hostilities for %s. An alliance lasts %s and adds shared sightings and military cooperation. Check each agreement’s timer in Diplomacy." % [
			_time(durations["pact"]), _time(durations["ceasefire"]), _time(durations["alliance"])],
		["diplomacy", "aid", "joint_attacks", "trade_pacts", "peace_terms"], "non-aggression alliance peace")
	var joint: Dictionary = treaty["joint_ops"]
	_add("joint_attacks", "Joint attacks and raids", "attack",
		"In Diplomacy, use Together to pick a target and launch time with an ally. Both armies stage outside the target and arrive together. The faster army waits for the slower one. The lead army’s lord takes any captured site. Accept or decline a request in the lord feed. Cancelling an agreed march damages the alliance.\n\nMinimum free army: %d units. Incoming offer deadline: %s." % [
			int(joint["min_units"]), _time(treaty["proposal_deadline_s"])],
		["diplomacy", "aid", "armies", "sieges"], "together alliance request synced")
	var aid: Dictionary = treaty["aid"]
	_add("aid", "Allied aid", "defend_walls",
		"When attacked, use Ask aid in Diplomacy. Allies can send a free army or supplies. Your allies can ask you for help in the lord feed. Accepting sends an available army, otherwise %d gold or %d grain if you have enough. Helping earns favour and can earn a temporary crown.\n\nReply window: %s. Time between requests to the same ally: %s." % [
			int(aid["gold"]), int(aid["grain"]), _time(aid["deadline_s"]), _time(aid["cooldown_s"])],
		["joint_attacks", "diplomacy", "winning"], "help defence request reinforcement")
	_add("peace_terms", "Peace terms and vassalage", "diplomacy",
		"War score gives you leverage when you offer peace. Negotiate reparations, territory, tribute or vassalage in Diplomacy. Marriage pacts build ties and can create inheritance claims. Hostages can guarantee peace and may be released or ransomed.",
		["pacts", "diplomacy"], "marriages hostage tribute inheritance war score")
	_add("trade_pacts", "Trade pacts", "trade",
		"Propose a Trade pact in Diplomacy to give both lords’ caravans safe passage for %s. When a partner’s caravan crosses your land you receive %s of the cargo’s price as a toll, once per caravan." % [
			_time(durations["trade_pact"]), _percent(TradeRoads.sub("pact", "toll_share"))],
		["diplomacy", "caravans", "embargoes", "pacts"])
	_add("embargoes", "Embargoes", "alert",
		"Use Embargo in another lord’s Diplomacy row. For %s, standing-ask trades between you stop and the target’s caravans must avoid your lands. A trade is skipped if it has no usable route. Allies and trade-pact partners cannot embargo each other." % _time(TradeRoads.sub("embargo", "duration_s")),
		["trade_pacts", "caravans", "diplomacy"], "embargo blockade")


func _trade_roads() -> void:
	_section = "Trade"
	var market: Dictionary = Defs.econ("market")
	var bank: Dictionary = market["bank"]
	_add("market", "Market, Bank and standing asks", "market",
		"Use the top-bar resource controls to set how much stock to keep and list your surplus. Buy with gold from the ask book or use the instant Bank fallback. Build a Market to post and take resource-for-resource offers on the trade board.\n\nThe Bank buys %s units for 1 gold. The fallback purchase price is %s gold per unit." % [
			_amount(bank["fallback_buy_ratio"]), _amount(bank["fallback_sell_gold_per_unit"])],
		["building_market", "resource_gold", "caravans", "trade_pacts"], "market bank trade barter reserve sell")
	_add("caravans", "Caravans and trade routes", "trader",
		"Gold changes hands when a standing ask fills. The resources travel from the seller to the buyer and reserve space in the buyer’s stores until they arrive. Use Trade on the minimap to see routes, and hover over a cart to inspect its cargo, escort and ETA. In Diplomacy → Trade, choose Safest or Fastest.\n\nBase speed: %s m/s. Each cart carries up to %d units, with up to %d carts per fill." % [
			_amount(TradeRoads.num("caravan_speed")), int(TradeRoads.num("units_per_caravan")), int(TradeRoads.num("max_caravans_per_fill"))],
		["caravan_ambushes", "market", "routes", "embargoes", "trade_pacts"], "caravan road cart shipping cargo")
	_add("caravan_ambushes", "Caravan ambushes and escorts", "intercept",
		"Hostile lords and bandits can ambush caravans. If the escort loses, the cargo is lost and the buyer’s gold stays spent. In Diplomacy → Trade, choose how many soldiers escort your purchases. Safest routes avoid risk where possible. A trade pact protects caravans on a partner’s land.\n\nEscort limit: %d soldiers in transit. Minimum cargo value for an escort: %s gold. Each escort reduces the ambush chance by %s." % [
			int(TradeRoads.sub("escort", "max_units")), _amount(TradeRoads.sub("escort", "min_cargo_gold")),
			_percent(TradeRoads.sub("ambush", "escort_deterrence_per_unit"))],
		["caravans", "routes", "trade_pacts", "embargoes"], "ambush raider stolen goods escort")


func _late_game() -> void:
	_section = "Late game"
	var cfg: Dictionary = LateGame.cfg()
	var wonder_rules: Dictionary = cfg["wonder_rules"]
	var wonder_defs: Dictionary = cfg["wonders"]
	var wonder_links: Array[String] = ["titles", "winning", "building_town_hall"]
	for id: String in wonder_defs:
		wonder_links.append("wonder_" + id)
	_add("wonders", "Wonders", "build",
		"Open Wonders & Titles from the crown strip to start or contribute to a wonder. The host town needs Town Hall %d. Every stage must be paid for before construction begins. Each wonder can be completed by only one lord. Raids can delay a stage or spoil contributions, and a captured town hands over its wonder or project." % int(wonder_rules["town_hall"]),
		wonder_links)
	var wonder_icons: Dictionary = {"cathedral": "build", "market_hall": "market", "citadel": "wall"}
	for id: String in wonder_defs:
		var wonder: Dictionary = wonder_defs[id]
		var effect: String = wonder["effect"]
		if wonder.has("gold_per_min"):
			effect = "+%s gold per minute in the town that holds it." % _amount(wonder["gold_per_min"])
		elif wonder.has("garrison_unit"):
			effect = "Adds a free %s to the town every %s, up to %d units at home." % [
				Defs.unit(wonder["garrison_unit"])["name"], _time(wonder["garrison_every_s"]), int(wonder["garrison_max"])]
		_add("wonder_" + id, wonder["name"], wonder_icons.get(id, "build"),
			"%d stages · %s construction per stage\nCost per stage: %s\nCrowns on completion: +%d\n\n%s" % [
				int(wonder["stages"]), _time(wonder["stage_time_s"]), _cost(wonder["stage_cost"]),
				int(wonder["crowns"]), effect],
			["wonders", "winning"])
	var title_rules: Dictionary = cfg["title_rules"]
	var title_defs: Dictionary = cfg["titles"]
	var title_links: Array[String] = ["title_contests", "wonders", "crises"]
	for id: String in title_defs:
		title_links.append("title_" + id)
	_add("titles", "Royal titles", "title_chancellor",
		"Claim a vacant title in Wonders & Titles after %s if you have at least %d crowns and are within %d of the leader. Each lord can hold one title at a time. Check its obligation before claiming it." % [
			_time(title_rules["min_clock_s"]), int(title_rules["min_crowns"]), int(title_rules["claim_margin"])],
		title_links, "marshal treasurer chancellor")
	_add("title_contests", "Title contests", "title_chancellor",
		"An eligible challenger can contest a title once its holder has kept it for %s. Open Wonders & Titles to vote if you are eligible. Voting stays open for %s. A battle won between the contestants adds %s vote to the winner. A tie favours the current holder." % [
			_time(title_rules["min_hold_s"]), _time(title_rules["contest_s"]), _amount(title_rules["battle_votes"])],
		["titles", "crises", "wonders"], "title contest vote voting challenge")
	for id: String in title_defs:
		var title: Dictionary = title_defs[id]
		var bonus: String = title["bonus"]
		var obligation: String = title["obligation"]
		match id:
			"treasurer":
				bonus = "+%s gold per minute at home." % _amount(title["gold_per_min"])
				obligation = "Pay a %s gold levy to the lord with the fewest crowns every %s to keep the title." % [
					_amount(title["levy_gold"]), _time(title["levy_every_s"])]
			"marshal":
				bonus = "+%d army cap in every town." % int(title["army_cap_bonus"])
			"chancellor":
				bonus = "Your vote has ×%s weight in title contests." % _amount(title["vote_weight"])
		_add("title_" + id, title["name"], "title_" + id,
			"Title crowns: +%d\n\n%s\n\n%s" % [int(title["crowns"]), bonus, obligation],
			["titles", "title_contests", "diplomacy"])
	var crises: Dictionary = cfg["crises"]
	var crisis_defs: Dictionary = crises["kinds"]
	var crisis_links: Array[String] = ["wonders", "titles", "winning"]
	for id: String in crisis_defs:
		crisis_links.append("crisis_" + id)
	_add("crises", "Endgame crises", "alert",
		"Crises can start after %s. Watch the crown strip and open Wonders & Titles to read the active crisis and see any response. Up to %d crises may occur in a match, one at a time." % [
			_time(crises["start_after_s"]), int(crises["max_per_match"])],
		crisis_links, "crisis famine revolt invasion succession")
	for id: String in crisis_defs:
		var crisis: Dictionary = crisis_defs[id]
		var description: String
		match id:
			"succession":
				description = "The crown leader loses %d crown and can face a title contest. Pay %s gold in Wonders & Titles to settle early." % [
					int(crisis["crowns_penalty"]), _amount(crisis["settle_gold"])]
			"revolt":
				description = "A rebel army raids a populous town. The Great Cathedral protects its lord’s towns from this crisis."
			"invasion":
				description = "A foreign host marches on the crown leader’s largest town. The invaded lord and lords who help defeat the host gain +%d crown." % int(crisis["crowns"])
			"famine":
				description = "Each town loses %s grain per citizen per minute. Stock up or arrange supplies before the granary runs dry." % _amount(crisis["grain_per_citizen_per_min"])
			_:
				description = "See Wonders & Titles for the latest details."
		_add("crisis_" + id, crisis["name"], "alert", "%s\n\nDuration: up to %s" % [
			description, _time(crisis["duration_s"])], ["crises", "titles", "wonders"])

class_name ActionCatalog
extends RefCounted
## Phase C (docs/PHASE_C_ADDENDUM.md C2): what each selection can do. Pure
## logic over the Game autoload, no nodes, so the selection -> button set
## mapping, the disabled reasons and the hotkeys are unit-testable.
##
## A selection is a Dictionary {"kind", "site", "target", "army"}:
##   none        nothing picked: the capital's summary
##   building    own built plot or the Wall ("target" = "plot:N" / "wall")
##   plot        own empty plot ("target" = "plot:N"): Build opens its grid
##   own_town    own town (Town Hall / town centre)
##   enemy_town  rival town (or an ally's)
##   fort        neutral or captured fort
##   exchange    the Lumbria Exchange
##   own_army    one of your armies ("army" = id)
##   enemy_army  anyone else's army
##
## run() does the sim part of an action and returns what the UI has to do
## next: "" (done), "target:<order>", "picker:<kind>", "modal:<tab>" or
## "form:<mode>".

## id -> [label, text fallback (ASCII, shown only if the SVG icon is missing),
## keycode, one-line description]
const ACTIONS := {
	"upgrade": ["Upgrade", "Up", KEY_U, "Queue the next level"],
	"info": ["Info", "i", KEY_I, "What it does and what the next level gives"],
	"repair": ["Repair", "Re", KEY_Z, "Repair the burned building: 50% of its last cost, then 40% of the next Town Hall's build time (output 0 until then)"],
	"demolish": ["Demolish", "Dm", KEY_BACKSPACE, "Free: refunds 50% of its wood and stone and frees the plot"],
	"build": ["Build", "Bu", KEY_Q, "Build mode: the camera frames your town and the free plots glow (gold inside the walls, green outside). Click one to build"],
	"train": ["Train", "Tr", KEY_E, "Train this building's units: they join your army wherever it is"],
	"build_population": ["Build Population", "Po", KEY_6, "Spend grain on a new citizen: a workforce that raises output and eats grain"],
	"research": ["Research", "Re", KEY_Y, "Blacksmith tiers, Military Intelligence (Military 2) and Watchtower intel (Spy Network, Royal Cartographers)"],
	"trade": ["Trade", "Tr", KEY_T, "Trade board, Market swaps, offers and the Exchange"],
	"bank": ["Bank", "Ba", KEY_4, "Buy or sell wood, stone, iron and grain at the town-centre Bank (needs Market L1)"],
	"place_trade": ["Place Trade", "Pl", KEY_K, "Post an offer on the trade board (needs a Market)"],
	"diplomacy": ["Diplomacy", "Di", KEY_D, "Relations, gifts and alliances"],
	"new_army": ["New Army", "Ne", KEY_N, "Form another army from the garrison (needs Military Intelligence)"],
	"defend_walls": ["Defend Walls", "De", KEY_W, "Man the walls (wall bonus)"],
	"raid": ["Raid", "Ra", KEY_R, "Loot and burn the outskirts; every raided tile is burned"],
	"capture": ["Capture", "Ca", KEY_C, "Siege the town and take it"],
	"alliance": ["Offer Alliance", "Of", KEY_L, "Propose an alliance (needs an Embassy slot and +30 relation)"],
	"gift": ["Send Gift", "Se", KEY_G, "Gift 10 of your most plentiful resource (+2 relation)"],
	"intel": ["View Intel", "Vi", KEY_V, "View the advisor report or intel on a spotted army"],
	"attack": ["Attack", "At", KEY_A, "March on a town to capture it"],
	"defend_outskirts": ["Defend Outskirts", "De", KEY_O, "Hold the field ring (no wall bonus)"],
	"halt": ["Halt", "Ha", KEY_H, "Stop and block the road here"],
	"return": ["Return", "Re", KEY_B, "March back home"],
	"recall": ["Recall", "Rc", KEY_0, "Stop raiding, head home and bank the captured gold"],
	"retreat": ["Retreat", "Re", KEY_X, "Fast run home (pulls out of a battle)"],
	"split": ["Split", "Sp", KEY_S, "Split some units into a new army (needs Military Intelligence)"],
	"merge": ["Merge", "Me", KEY_M, "Merge into an army standing here"],
	"fight_to_last": ["Fight to the Last", "Fi", KEY_5, "Toggle: never retreat on its own (normally at 25%)"],
	"stance_aggressive": ["Aggressive", "Ag", KEY_7, "Stance toggle: +15% damage dealt, +10% taken, faster to engage, retreats later. Off = Balanced"],
	"stance_defensive": ["Shield Wall", "Sh", KEY_8, "Stance toggle: -35% ranged and -15% melee damage taken, -10% dealt, slower, never pursues. Off = Balanced"],
	"stance_skirmish": ["Skirmish", "Sk", KEY_9, "Stance toggle: archers kite back from melee and loose 15% faster; retreats at 35%. Off = Balanced"],
	"disband": ["Disband", "Di", KEY_DELETE, "Send the units back into the garrison"],
	"intercept": ["Intercept", "In", KEY_J, "Pick one of your armies to halt on the road ahead of it"],
}

## Button set per selection kind, in grid order (5 x 3 = 15 max).
const SETS := {
	"none": ["build", "research", "trade", "place_trade", "diplomacy"],
	"own_town": ["build_population", "upgrade", "bank"],
	"plot": ["build", "info"],
	"enemy_town": ["raid", "capture", "alliance", "trade", "gift", "intel"],
	"fort": ["capture", "intel"],
	"exchange": ["trade", "info"],
	"own_army": ["attack", "raid", "defend_outskirts", "defend_walls", "halt", "recall", "return", "retreat",
		"split", "merge", "fight_to_last", "disband",
		"stance_aggressive", "stance_defensive", "stance_skirmish"],
	"enemy_army": ["intel", "intercept"],
}

## Extra buttons a building adds after Upgrade / Info. Military buildings
## train their own units and can organise the army (New Army once Military
## Intelligence is researched).
const BUILDING_SPECIALS := {
	"military": ["train", "research", "new_army"], "siege_workshop": ["train", "new_army"],
	"market": ["trade", "bank", "place_trade"], "embassy": ["diplomacy"], "watchtower": ["intel", "research"], "blacksmith": ["research"],
}

const ORDERS := {
	"attack": Army.Order.ATTACK, "raid": Army.Order.RAID, "defend_outskirts": Army.Order.DEFEND_OUTSKIRTS,
	"defend_walls": Army.Order.DEFEND_WALLS, "halt": Army.Order.HALT, "return": Army.Order.RETURN,
	"retreat": Army.Order.RETREAT,
}

const GIFT_AMOUNT := 10.0


# --- Selections ---------------------------------------------------------------

static func sel_none() -> Dictionary:
	return {"kind": "none", "site": Game.player_town_id(), "target": "", "army": -1}


static func sel_site(site_id: String) -> Dictionary:
	var s: Town = Game.site(site_id)
	if site_id == "" or (s == null and not Game.roads.nodes.has(site_id)):
		return sel_none()
	var kind: String = "exchange"
	if s != null:
		if s.is_fort:
			kind = "fort"
		elif s.owner == Game.PLAYER_TOWN:
			kind = "own_town"
		else:
			kind = "enemy_town"
	return {"kind": kind, "site": site_id, "target": "", "army": -1}


static func sel_building(town_id: String, target: String) -> Dictionary:
	var t: Town = Game.town(town_id)
	if t == null or t.owner != Game.PLAYER_TOWN or target == "":
		return sel_site(town_id)
	if target == "town_hall":
		return sel_site(town_id)
	var kind: String = "building"
	if Town.is_plot_target(target) and t.building_of(target) == "":
		kind = "plot"
	return {"kind": kind, "site": town_id, "target": target, "army": -1}


static func sel_army(army_id: int) -> Dictionary:
	var a: Army = Game.army(army_id)
	if a == null:
		return sel_none()
	var kind: String = "own_army" if a.owner == Game.PLAYER_TOWN else "enemy_army"
	return {"kind": kind, "site": a.origin, "target": "", "army": army_id}


## Action ids shown for a selection, in grid order.
static func actions_for(sel: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var kind: String = sel.get("kind", "none")
	if kind == "building":
		var target: String = sel["target"]
		out.append("upgrade")
		out.append("info")
		var t: Town = Game.town(sel["site"])
		var b: String = t.building_of(target) if t != null else target
		for extra: String in BUILDING_SPECIALS.get(b, []):
			if Game.campaign.allows(feature_for(extra)):
				out.append(extra)
		if t != null and t.is_burned(target):
			out.append("repair")
		if Town.is_plot_target(target):
			out.append("demolish")
		return out
	for id: String in SETS.get(kind, []):
		if Game.campaign.allows(feature_for(id)):
			out.append(id)
	return out


static func feature_for(action: String) -> String:
	if action.begins_with("stance_"):
		return "stances"
	match action:
		"bank", "trade", "place_trade":
			return "market"
		"alliance", "gift", "diplomacy":
			return "diplomacy"
		"research", "train", "new_army", "capture", "raid", "intel", "intercept":
			return "military"
	return "economy"


## Every keycode bound to an action, keycode -> action id.
static func keys() -> Dictionary:
	var out: Dictionary = {}
	for id: String in ACTIONS:
		out[key_code(id)] = id
	return out


static func action_for_key(sel: Dictionary, keycode: int) -> String:
	var id: String = String(keys().get(keycode, ""))
	return id if actions_for(sel).has(id) else ""


static func key_code(id: String) -> int:
	return Keybinds.code_for(id, int(ACTIONS[id][2]))


static func key_label(id: String) -> String:
	var k: int = key_code(id)
	if k == KEY_DELETE:
		return "Del"
	if k == KEY_BACKSPACE:
		return "Bksp"
	return OS.get_keycode_string(k)


static func label(id: String) -> String:
	return String(ACTIONS[id][0])


static func glyph(id: String) -> String:
	return String(ACTIONS[id][1])


# --- Context helpers ----------------------------------------------------------

## The military building a selection trains at ("military", ...), else "".
## Only a selected Military / Siege Workshop trains (#144, #158).
static func train_building(sel: Dictionary) -> String:
	if sel.get("kind", "") != "building":
		return ""
	var t: Town = Game.town(String(sel.get("site", "")))
	if t == null:
		return ""
	var b: String = t.building_of(String(sel.get("target", "")))
	return b if (Defs.mil("training_buildings") as Array).has(b) else ""


## The army Space / the Army button selects: early game the one formed army.
## With several (after Military Intelligence) it cycles: the army after
## `current_id` in age order, wrapping; the oldest when nothing is picked.
## Unnamed walkers / garrison sends are only used when no formed army exists.
static func primary_army(current_id: int = -1) -> Army:
	var formed: Array[Army] = []
	var loose: Array[Army] = []
	for a: Army in Game.armies_of(Game.PLAYER_TOWN):
		if a.name != "":
			formed.append(a)
		elif a.reinforce_target < 0:
			loose.append(a)
	var pool: Array[Army] = formed if not formed.is_empty() else loose
	if pool.is_empty():
		return null
	for i: int in pool.size():
		if pool[i].id == current_id:
			return pool[(i + 1) % pool.size()]
	return pool[0]

static func _town(sel: Dictionary) -> Town:
	var t: Town = Game.site(sel.get("site", ""))
	return t if t != null else Game.player_town()


static func _army(sel: Dictionary) -> Army:
	return Game.army(int(sel.get("army", -1)))


## Upgrade target of a selection ("town_hall" for a town).
static func upgrade_target(sel: Dictionary) -> String:
	if sel.get("kind", "") == "own_town":
		return "town_hall"
	return sel.get("target", "")


## "Short 40 iron" (the biggest gaps first, at most two), or "".
static func short_text(t: Town, cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for r: String in ["wood", "stone", "iron", "grain"]:
		var gap: float = float(cost.get(r, 0.0)) - float(t.stock.get(r, 0.0))
		if gap > 0.0:
			parts.append("%d %s" % [ceili(gap), r])
	var coin_gap: int = Treasury.cost_gold(cost) - Treasury.gold(t)
	if coin_gap > 0:
		parts.append(Currency.format(coin_gap))
	if parts.is_empty():
		# Issue #170: never an empty reason for a blocked action.
		return "Not enough resources"
	return "Short " + ", ".join(parts.slice(0, 2))


## Your armies that could take an order (not in a battle, not locked).
static func free_armies() -> Array[Army]:
	var out: Array[Army] = []
	for a: Army in Game.armies_of(Game.PLAYER_TOWN):
		if a.engagement_id < 0 and not a.order_locked():
			out.append(a)
	return out


static func _richest(t: Town) -> String:
	var best: String = "wood"
	for r: String in ["wood", "stone", "iron", "grain"]:
		if float(t.stock[r]) > float(t.stock[best]):
			best = r
	return best


## Toggle actions that are currently on (gold "active" style).
static func is_active(sel: Dictionary, id: String) -> bool:
	var a: Army = _army(sel)
	if a == null:
		return false
	match id:
		"fight_to_last":
			return a.fight_to_last
		"stance_aggressive", "stance_defensive", "stance_skirmish":
			return a.stance == id.trim_prefix("stance_")
	return false


static func co_located_army(a: Army) -> Army:
	for other: Army in Game.armies_of(Game.PLAYER_TOWN):
		if other != a and Game.co_located(a, other) and other.origin == a.origin:
			return other
	return null


# --- Disabled reasons -----------------------------------------------------------

## "" when the action can run, otherwise the red reason for its tooltip.
static func disabled_reason(sel: Dictionary, id: String) -> String:
	if not Game.campaign.allows(feature_for(id)):
		return "%s unlocks in a later mission" % label(id)
	var t: Town = _town(sel)
	var me: Town = Game.player_town()
	var a: Army = _army(sel)
	if sel.get("kind", "") == "enemy_army" and not Game.army_visible(a, Game.PLAYER_TOWN):
		return "Army out of sight"
	match id:
		"upgrade":
			var target: String = upgrade_target(sel)
			var ut: Town = Game.town(sel.get("site", ""))
			if ut == null or target == "":
				return "Nothing to upgrade"
			var r: String = ut.upgrade_block_reason(target)
			if r == "Not enough resources":
				return short_text(ut, ut.upgrade_cost(target))
			if r == "Burned":
				return "Burned: repair it first (Z)"
			return r
		"repair":
			var target: String = sel.get("target", "")
			if t == null or not t.is_burned(target):
				return "Not burned"
			var r: String = t.repair_block_reason(Town.plot_index(target))
			return short_text(t, t.repair_cost(Town.plot_index(target))) if r == "Not enough resources" else r
		"demolish":
			var target: String = sel.get("target", "")
			if t == null or not Town.is_plot_target(target):
				return "Nothing to demolish"
			return t.demolish_block_reason(Town.plot_index(target))
		"build":
			if sel.get("kind", "") == "plot" and t != null and t.plots_used() >= t.plot_cap():
				return "Plots %d/%d" % [t.plots_used(), t.plot_cap()]
		"research":
			if me == null or (me.level("blacksmith") < 1 and me.level("watchtower") < 2 and me.level("military") < 2):
				return "Needs Blacksmith 1, Watchtower 2 or Military 2"
		"train":
			if me == null:
				return "No town"
			var tb: String = train_building(sel)
			if tb == "":
				return "Train at the Military or Siege Workshop"
			if t == null or t.level(tb) < 1:
				return "Needs %s 1" % String(Defs.building(tb).get("name", tb))
		"build_population":
			var r: String = Game.population_block_reason(String(sel.get("site", "")))
			if r == "Not enough resources":
				return short_text(t, Game.population_cost())
			return r
		"trade":
			if me == null:
				return "No town"
		"bank":
			if me == null:
				return "No town"
			if me.level("market") < 1:
				return "Build a Market"
		"place_trade":
			if me == null:
				return "No town"
			if me.level("market") < 1:
				return "Build a Market"
			if Game.trade_offers.size() >= TradeBoard.board_cap():
				return "Trade board full (%d/%d)" % [Game.trade_offers.size(), TradeBoard.board_cap()]
			var cap_offers: int = Game.trade_offer_limit(Game.trader_level(Game.PLAYER_TOWN))
			if Game.trade_offers_of(Game.PLAYER_TOWN).size() >= cap_offers:
				return "You already have offers up (%d/%d)" % [Game.trade_offers_of(Game.PLAYER_TOWN).size(), cap_offers]
		"new_army":
			var cap_why: String = Game.army_cap_reason(Game.player_town_id())
			if cap_why == Game.NEEDS_MILITARY_INTEL:
				return cap_why
			if me == null or me.unit_count() == 0:
				return "No units in the garrison"
			if cap_why != "":
				return cap_why
		"raid", "capture":
			if a != null:
				return _order_reason(a, id)
			if t == null:
				return "No target"
			if t.owner == Game.PLAYER_TOWN:
				return "Already yours"
			if Game.diplomacy.allied(t.owner, Game.PLAYER_TOWN):
				return "Allied: break the alliance first"
			if free_armies().is_empty() and (me == null or me.unit_count() == 0):
				return "No army available"
		"alliance":
			if t == null or t.owner == "neutral" or t.owner == Game.PLAYER_TOWN:
				return "Only rival lords can ally"
			return Game.alliance_block_reason(Game.PLAYER_TOWN, t.owner)
		"gift":
			if t == null or t.owner == "neutral" or t.owner == Game.PLAYER_TOWN:
				return "Only rival lords take gifts"
			if me == null or float(me.stock[_richest(me)]) < GIFT_AMOUNT:
				return "Short %d %s" % [ceili(GIFT_AMOUNT - float(me.stock[_richest(me)])), _richest(me)]
		"intel":
			if sel.get("kind", "") == "building":
				return ""
			if Game.intel_level(Game.PLAYER_TOWN) < 1:
				return "Needs Watchtower 1"
		"defend_walls":
			if a != null:
				return _order_reason(a, id)
			if (me == null or me.unit_count() == 0) and _home_armies(sel.get("site", Game.player_town_id())).is_empty():
				return "No garrison or army at home"
		"recall":
			if a == null:
				return "No army selected"
			if a.owner != Game.PLAYER_TOWN:
				return "Not your army"
			if a.state != Army.State.RAIDING:
				return "Only while raiding"
			return ""
		"attack", "defend_outskirts", "halt", "return", "retreat":
			if a == null:
				return "No army selected"
			return _order_reason(a, id)
		"split":
			if a == null:
				return "No army selected"
			if a.engagement_id >= 0:
				return "In battle"
			if a.state == Army.State.MARCHING:
				return "Halt first (on the march)"
			if a.state == Army.State.RAIDING:
				return "Can't split while raiding"
			if not Game.multi_army_unlocked(a.origin):
				return Game.NEEDS_MILITARY_INTEL
			if a.size() < 2:
				return "Needs 2+ units"
			if Game.army_cap_reason(a.origin) != "":
				return Game.army_cap_reason(a.origin)
		"merge":
			if a == null:
				return "No army selected"
			if a.engagement_id >= 0:
				return "In battle"
			if co_located_army(a) == null:
				return "No army here to merge with"
		"disband":
			if a == null:
				return "No army selected"
			if a.engagement_id >= 0:
				return "In battle"
			if a.location() != a.origin:
				return "Only at home"
		"intercept":
			if a == null:
				return "No army selected"
			if free_armies().is_empty():
				return "No army available"
		"stance_aggressive", "stance_defensive", "stance_skirmish":
			if a == null:
				return "No army selected"
			if a.owner != Game.PLAYER_TOWN:
				return "Not your army"
	return ""


static func _home_armies(town_id: String) -> Array[Army]:
	var out: Array[Army] = []
	for a: Army in free_armies():
		if a.location() == town_id:
			out.append(a)
	return out


static func _order_reason(a: Army, id: String) -> String:
	var o: int = int(ORDERS.get(id, Army.Order.NONE))
	if id == "capture":
		o = Army.Order.ATTACK
	if a.owner != Game.PLAYER_TOWN:
		return "Not your army"
	if o == Army.Order.ATTACK or o == Army.Order.RAID:
		# The target comes from the next click; only state blocks it now.
		if a.order_locked() or a.engagement_id >= 0:
			return Game.order_block_reason(a.id, o, "")
		return ""
	return Game.order_block_reason(a.id, o)


# --- Tooltips -------------------------------------------------------------------

## Cost and time of an action, {} when it has none.
static func cost_of(sel: Dictionary, id: String) -> Dictionary:
	var t: Town = _town(sel)
	match id:
		"upgrade":
			var target: String = upgrade_target(sel)
			if t == null or target == "" or t.def_of(target).is_empty():
				return {}
			if t.target_level(target) >= int(t.def_of(target)["max_level"]):
				return {}
			return {"cost": t.upgrade_cost(target), "time": t.upgrade_time(target)}
		"build_population":
			return {"cost": Game.population_cost(), "time": 0.0}
		"repair":
			var target: String = sel.get("target", "")
			if Town.is_plot_target(target):
				return {"cost": t.repair_cost(Town.plot_index(target)), "time": t.repair_time(Town.plot_index(target))}
		"alliance":
			return {}
	return {}


static func title(sel: Dictionary, id: String) -> String:
	var name: String = label(id)
	if id == "upgrade":
		var t: Town = _town(sel)
		var target: String = upgrade_target(sel)
		if t != null and target != "" and not t.def_of(target).is_empty():
			var verb: String = "Build" if t.target_level(target) == 0 else "Upgrade"
			name = "%s %s → L%d" % [verb, t.def_of(target)["name"], t.planned_level(target) + 1]
	return "%s (%s)" % [name, key_label(id)]


## Action description for tooltips. Build Population takes its numbers from
## data/economy.json "population".
static func description(id: String) -> String:
	if id == "build_population":
		var p: Dictionary = Defs.econ("population")
		return "Spend grain on a new citizen for the workforce: +%d%% wood, stone, iron and grain output each, eats %.1f grain/min. Short of grain, the bonus drops and citizens slowly starve." % [
			roundi(float(p.get("bonus_per_pop", 0.0)) * 100.0), float(p.get("grain_upkeep_per_min", 0.0))]
	return String(ACTIONS[id][3])


## Plain tooltip: reason first (when disabled), title with hotkey, description, cost, time.
static func tooltip_text(sel: Dictionary, id: String) -> String:
	var lines: PackedStringArray = []
	var reason: String = disabled_reason(sel, id)
	if reason != "":
		lines.append(reason)
	lines.append(title(sel, id))
	lines.append(description(id))
	var c: Dictionary = cost_of(sel, id)
	if not c.is_empty():
		lines.append("Cost: " + cost_text(c["cost"]))
		if float(c["time"]) > 0.0:
			lines.append("Time: " + Game.format_clock(float(c["time"])))
	return "\n".join(lines)


## Rich tooltip (C4): red reason, bold title, description, coloured cost, time.
static func tooltip_bbcode(sel: Dictionary, id: String) -> String:
	var lines: PackedStringArray = []
	var reason: String = disabled_reason(sel, id)
	if reason != "":
		lines.append("[color=#ff6b5e]%s[/color]" % reason)
	var heading: String = title(sel, id)
	if id == "upgrade":
		var building: String = "town_hall" if sel.get("kind", "") == "own_town" else _upgrade_building_id(sel)
		if UiTheme.icon_path(building) != "":
			heading = UiTheme.icon_bb(building, 26) + " " + heading
	lines.append("[b]%s[/b]" % heading)
	lines.append(description(id))
	var c: Dictionary = cost_of(sel, id)
	var t: Town = Game.player_town()
	if not c.is_empty():
		var parts: PackedStringArray = []
		for r: String in ["wood", "stone", "iron", "grain"]:
			var n: float = float((c["cost"] as Dictionary).get(r, 0.0))
			if n <= 0.0:
				continue
			var ok: bool = t != null and float(t.stock.get(r, 0.0)) >= n
			parts.append("[color=%s]%s %d[/color]" % ["#7bd88f" if ok else "#ff6b5e", UiTheme.icon_bb(r), int(n)])
		var coin: int = Treasury.cost_gold(c["cost"] as Dictionary)
		if coin > 0:
			var coin_ok: bool = t != null and Treasury.can_pay(t, coin)
			parts.append("[color=%s]%s %s[/color]" % ["#7bd88f" if coin_ok else "#ff6b5e", UiTheme.icon_bb("gold"), Currency.format(coin)])
		lines.append("  ".join(parts))
		if float(c["time"]) > 0.0:
			lines.append(UiTheme.icon_bb("time") + " " + Game.format_clock(float(c["time"])))
	return "\n".join(lines)


static func _upgrade_building_id(sel: Dictionary) -> String:
	var town: Town = Game.town(String(sel.get("site", "")))
	return town.building_of(String(sel.get("target", ""))) if town != null else ""


static func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for r: String in ["wood", "stone", "iron", "grain"]:
		if float(cost.get(r, 0.0)) > 0.0:
			parts.append("%d %s" % [int(cost[r]), r])
	var coin: String = Treasury.format_cost(cost)
	if coin != "free":
		parts.append(coin)
	return ", ".join(parts)


# --- Running actions ------------------------------------------------------------

## Does the sim part of `id`; returns the follow-up for the UI (see header).
static func run(sel: Dictionary, id: String) -> String:
	if not actions_for(sel).has(id) or disabled_reason(sel, id) != "":
		return "blocked"
	var a: Army = _army(sel)
	var t: Town = _town(sel)
	match id:
		"upgrade":
			if not Game.request_upgrade(sel["site"], upgrade_target(sel)):
				return "blocked"
		"repair":
			if not Game.request_repair(sel["site"], Town.plot_index(sel["target"])):
				return "blocked"
		"demolish":
			Game.request_demolish(sel["site"], Town.plot_index(sel["target"]))
			return "deselect"
		"build":
			# Map-first building (issue #139): an empty plot opens its filtered
			# build grid; anywhere else Build enters build mode on the map.
			return "modal:build" if sel.get("kind", "") == "plot" else "build_mode"
		"build_population":
			if not Game.build_population(String(sel["site"])):
				return "blocked"
		"train", "research", "diplomacy", "bank", "info":
			return "modal:" + id
		"trade":
			return "modal:trade"
		"place_trade":
			return "panel:place_trade"
		"intel":
			if a != null:
				return "modal:info"
			# L4 Spy Network: clicking an enemy town / fort inspects it.
			if sel.get("kind", "") in ["enemy_town", "fort"] and not Game.inspect_town(String(sel.get("site", ""))).is_empty():
				return "modal:info"
			return "advisor"
		"new_army":
			return "form:new"
		"split":
			return "form:split"
		"raid", "capture":
			if a != null:
				return "target:" + id
			return "picker:" + id
		"attack":
			return "target:attack"
		"intercept":
			return "picker:intercept"
		"alliance":
			var ok: bool = Game.propose_alliance(Game.PLAYER_TOWN, t.owner)
			Game.log_event("%s %s your alliance" % [Game.owner_name(t.owner), "accepts" if ok else "declines"])
		"gift":
			var r: String = _richest(Game.player_town())
			if Game.gift(Game.PLAYER_TOWN, t.owner, r, GIFT_AMOUNT):
				Game.log_event("Gift of %d %s sent to %s" % [int(GIFT_AMOUNT), r, Game.owner_name(t.owner)])
		"defend_walls":
			if a != null:
				Game.issue_order(a.id, Army.Order.DEFEND_WALLS)
			else:
				defend_walls_all(sel.get("site", Game.player_town_id()))
		"recall":
			if not Game.recall_army(a.id):
				return "blocked"
		"defend_outskirts", "halt", "return", "retreat":
			Game.issue_order(a.id, int(ORDERS[id]))
		"merge":
			var other: Army = co_located_army(a)
			if other != null and Game.merge_armies(a.id, other.id):
				return "select_army:%d" % other.id
		"fight_to_last":
			Game.set_fight_to_last(a.id, not a.fight_to_last)
		"stance_aggressive", "stance_defensive", "stance_skirmish":
			toggle_stance(a, id.trim_prefix("stance_"))
		"disband":
			Game.disband_army(a.id)
			return "deselect"
	return ""


## Stance toggle: pressing the active stance drops back to Balanced.
static func toggle_stance(a: Army, stance_id: String) -> void:
	var next: String = Combat.BALANCED if a.stance == stance_id else stance_id
	if Game.set_army_stance(a.id, next) and a.owner == Game.PLAYER_TOWN:
		Game.log_event("%s: %s stance" % [a.name if a.name != "" else "Army", Combat.stance_name(next)])


## Own town "Defend Walls (all garrison)": every free army at home and the
## whole garrison (as a new army when the cap allows) man the walls.
static func defend_walls_all(town_id: String) -> int:
	var n: int = 0
	for a: Army in _home_armies(town_id):
		if Game.issue_order(a.id, Army.Order.DEFEND_WALLS, town_id):
			n += 1
	var t: Town = Game.town(town_id)
	if t != null and t.unit_count() > 0 and Game.create_block_reason(town_id, t.units) == "":
		var g: Army = Game.create_army(town_id, t.units.duplicate())
		if g != null and Game.issue_order(g.id, Army.Order.DEFEND_WALLS, town_id):
			n += 1
	if n == 0 and t != null and t.unit_count() > 0:
		# Army cap reached: the idle garrison already mans the walls.
		n = 1
	return n


# --- Army picker (Raid / Capture from a town, Intercept) --------------------------

## Fighting power estimate: HP x average damage per second, summed.
static func power(p_units: Dictionary, t: Town = null) -> float:
	var p: float = 0.0
	for u: String in p_units:
		var s: Dictionary = Military.combatant_stats(u, t)
		p += int(p_units[u]) * float(s["hp"]) * float(s["damage_avg"]) / maxf(float(s["attack_interval"]), 0.1)
	return p


## "Favourable" / "Even" / "Risky" against a site's garrison and walls.
static func outcome_band(p_units: Dictionary, target: String) -> String:
	var dest: Town = Game.site(target)
	if dest == null:
		return "Even"
	var mine: float = power(p_units, Game.player_town())
	var theirs: float = power(dest.units, dest) * (1.0 + Military.wall_defence_bonus(dest.level("wall")))
	for d: Army in Game.stationed_defenders(target, Game.PLAYER_TOWN, false):
		theirs += power(d.units, Game.town(d.origin))
	if theirs <= 0.0:
		return "Favourable"
	var ratio: float = mine / theirs
	if ratio >= 1.5:
		return "Favourable"
	if ratio >= 0.9:
		return "Even"
	return "Risky"


## Rows for the picker: {"army": id (-1 = garrison), "label", "eta", "band", "reason"}.
static func picker_options(kind: String, target: String, enemy_id: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var enemy: Army = Game.army(enemy_id) if kind == "intercept" else null
	if kind == "intercept" and not Game.army_visible(enemy, Game.PLAYER_TOWN):
		return out
	var order: int = Army.Order.RAID if kind == "raid" else Army.Order.ATTACK
	for a: Army in free_armies():
		var row: Dictionary = {"army": a.id, "label": "%s · %d units" % [a.name if a.name != "" else "Army", a.size()]}
		if kind == "intercept":
			var node: String = Game.best_intercept_node(enemy, a)
			row["node"] = node
			var pv: Dictionary = Game.preview_order(a.id, Army.Order.HALT, node)
			row["eta"] = float(pv.get("eta", 0.0))
			row["band"] = _band_vs(a.units, enemy.units)
			row["reason"] = Game.order_block_reason(a.id, Army.Order.HALT, node) if node != "" else "No road ahead"
			# Combat v3 (issue #161): intercept on the hill, not in the ford.
			row["terrain"] = String(pv.get("terrain", Terrain.OPEN))
			if node != "" and row["terrain"] != Terrain.OPEN:
				row["label"] = "%s · %s" % [row["label"], Terrain.display_name(row["terrain"])]
		else:
			var pv: Dictionary = Game.preview_order(a.id, order, target)
			row["eta"] = float(pv.get("eta", 0.0))
			row["band"] = outcome_band(a.units, target)
			row["reason"] = Game.order_block_reason(a.id, order, target)
		out.append(row)
	var home: Town = Game.player_town()
	if kind != "intercept" and home != null and home.unit_count() > 0:
		var path: Array[String] = Game.roads.shortest_path(Game.player_town_id(), target)
		var mode: Army.Mode = Army.Mode.RAID if kind == "raid" else Army.Mode.CAPTURE
		out.append({
			"army": -1, "label": "Garrison · %d units" % home.unit_count(),
			"eta": Army.eta_for(Game.roads.path_length(path), home.units),
			"band": outcome_band(home.units, target),
			"reason": Game.send_block_reason(home.id, target, home.units, mode),
		})
	return out


static func _band_vs(mine: Dictionary, theirs: Dictionary) -> String:
	var p: float = power(theirs)
	if p <= 0.0:
		return "Favourable"
	var ratio: float = power(mine) / p
	return "Favourable" if ratio >= 1.5 else ("Even" if ratio >= 0.9 else "Risky")


## Sends the picked row. Returns the army that got the order, or null.
static func send_picked(kind: String, target: String, row: Dictionary) -> Army:
	if String(row.get("reason", "")) != "":
		return null
	var id: int = int(row["army"])
	if kind == "intercept":
		return Game.army(id) if Game.issue_order(id, Army.Order.HALT, String(row.get("node", ""))) else null
	var order: int = Army.Order.RAID if kind == "raid" else Army.Order.ATTACK
	if id >= 0:
		return Game.army(id) if Game.issue_order(id, order, target) else null
	var home: Town = Game.player_town()
	var mode: Army.Mode = Army.Mode.RAID if kind == "raid" else Army.Mode.CAPTURE
	return Game.send_army(home.id, target, home.units.duplicate(), mode)

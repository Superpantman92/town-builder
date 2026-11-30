class_name AdvisorTips
extends RefCounted
## Issue #167: contextual advisor tips for the newer systems, as pure logic
## so tests can drive it without a scene. Each tip fires once per match
## ("seen"), at most one every `min_gap_s` of game time. The grain warning is
## separate: it is not a one-time tip but a live warning with time-to-empty
## and one-click fixes (buy grain, stop selling grain), shown whenever the
## granary will run dry within `grain_warn_s`.

## Minimum game seconds between two one-time tips.
var min_gap_s: float = 45.0
## Warn when the granary empties within this many seconds.
var grain_warn_s: float = 150.0
## Tip ids already shown this match.
var seen: Dictionary = {}
var last_shown_at: float = -INF

## Units of grain the one-click buy asks for.
const GRAIN_BUY := 100


func reset() -> void:
	seen.clear()
	last_shown_at = -INF


## Seconds until the town's grain stock hits 0 at the current net rate, or
## INF when grain is not falling.
static func grain_eta_s(t: Town) -> float:
	if t == null:
		return INF
	var net: float = float(Economy.net_rates(t).get("grain", 0.0))
	if net >= -0.0001:
		return INF
	return float(t.stock.get("grain", 0.0)) / (-net / 60.0)


## Live grain warning for the player's managed town, or {} when fine:
## {"title", "text", "eta_s", "can_buy", "selling"}.
func grain_warning(game: Node) -> Dictionary:
	var t: Town = game.player_town()
	if t == null or t.unit_count() + Town.count_units(t.away) <= 0:
		return {}
	var eta: float = grain_eta_s(t)
	if eta > grain_warn_s:
		return {}
	var net: float = float(Economy.net_rates(t).get("grain", 0.0))
	var ask: Dictionary = game.ask_of(t.id, "grain")
	var selling: bool = not ask.is_empty() and float(ask.get("available", 0.0)) > 0.0
	var when: String = "now" if eta <= 0.5 else "in %s" % game.format_clock(eta)
	var text: String = "%s: grain %.0f/min, granary empty %s. Then your soldiers desert one by one." % [t.display_name, net, when]
	return {"title": "Grain running out", "text": text, "eta_s": eta, "selling": selling,
		"can_buy": Treasury.gold(t) > 0}


## Suggested counter for an enemy force: the units of the role that counters
## the force's biggest role, e.g. "Spearmen (counter Cavalry)". "" if none.
static func counter_suggestion(units: Dictionary) -> String:
	var by_role: Dictionary = {}
	for u: String in units:
		var r: String = Combat.role_of(u)
		by_role[r] = int(by_role.get(r, 0)) + int(units[u])
	var top: String = ""
	for r: String in by_role:
		if top == "" or int(by_role[r]) > int(by_role[top]):
			top = r
	if top == "":
		return ""
	for counter_role: String in Combat.weak_vs(top):
		for u: String in Defs.unit_order:
			if Combat.role_of(u) == counter_role:
				return "%s (strong vs %s)" % [String(Defs.unit(u).get("name", u)), Combat.role_name(top)]
	return ""


## The next one-time tip due now, or {} (rate-limited). Marks it seen.
## Each tip: {"id", "title", "text"}.
func next_tip(game: Node) -> Dictionary:
	if game.clock - last_shown_at < min_gap_s:
		return {}
	for tip: Dictionary in candidates(game):
		var id: String = String(tip["id"])
		if seen.has(id):
			continue
		seen[id] = true
		last_shown_at = game.clock
		return tip
	return {}


## Every tip whose condition holds right now (seen or not), in priority order.
func candidates(game: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var me: String = game.PLAYER_TOWN
	var home: Town = game.player_town()
	for a: Army in game.armies:
		if a.owner == me or a.owner == "neutral" or game.diplomacy.allied(me, a.owner):
			continue
		if not game.army_visible(a, me):
			continue
		var counter: String = counter_suggestion(a.units)
		out.append({"id": "enemy_army", "title": "Enemy army spotted",
			"text": "%s has an army on the move. Combat roles matter: train %s to counter it, and set a stance before the fight (Shield wall holds, Charge hits hard)." % [
				game.owner_name(a.owner), counter if counter != "" else "a mix of units"]})
		break
	for a: Army in game.armies_of(me):
		if a.state != Army.State.MARCHING:
			continue
		for seg: Dictionary in Terrain.along(a.path, game.roads):
			if String(seg["terrain"]) == "hill":
				out.append({"id": "hill_ahead", "title": "Hills on the road",
					"text": "%s marches past hills. On a hill the defender gets +15%% damage and archers reach further: avoid attacking uphill, or meet the enemy there yourself." % a.name})
				break
		if not out.is_empty() and out[-1]["id"] == "hill_ahead":
			break
	if home != null and home.level("military") >= 1 and not game.armies_of_town(home.id).is_empty() \
			and not game.multi_army_unlocked(home.id):
		out.append({"id": "military_intel", "title": "One army for now",
			"text": "You field one army. Research Military Intelligence (Military level 2) to unlock a second army, Split and New Army (N)."})
	if home != null and grain_eta_s(home) < grain_warn_s * 2.0 and home.unit_count() + Town.count_units(home.away) > 0:
		out.append({"id": "grain_basics", "title": "Feed your army",
			"text": "Every soldier eats grain. Build or upgrade Farms before you train more, buy grain at the Market, or sell your surplus wood and stone for gold."})
	return out

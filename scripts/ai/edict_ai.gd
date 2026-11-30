class_name EdictAi
extends RefCounted
## Issue #209: how AI lords (and the human-like playtest bot, which plays the
## player town through Game.ai) choose edicts. Each edict gets a situational
## score (hunger, mood, war, gold, caravans) plus a personality preference
## from data/edicts.json ai.personality; the lord revokes edicts whose score
## fell below drop_at and proclaims the best one above enact_at (one change
## per think, through Game.toggle_edict like the player).


## Situation of `owner`: average / lowest mood, strikes, gold, grain reserves, war.
static func situation(game: Node, owner: String) -> Dictionary:
	var tl: TownMood = game.town_life
	var n: int = 0
	var total: float = 0.0
	var low: float = 100.0
	var strikes: int = 0
	var grain_eta_s: float = INF
	for id: String in game.town_order:
		var t: Town = game.towns[id]
		if t.owner != owner or t.is_fort:
			continue
		n += 1
		var m: float = tl.mood(id)
		total += m
		low = minf(low, m)
		if tl.striking(id):
			strikes += 1
		grain_eta_s = minf(grain_eta_s, AdvisorTips.grain_eta_s(t))
	var war: bool = false
	for o: String in game.lords():
		if o != owner and game.towns_held(o) > 0 and game.at_war(owner, o):
			war = true
	var home: Town = game._late_home(owner)
	var caravans: int = 0
	for c: Dictionary in game.trade_roads.caravans:
		if String(c.get("owner", "")) == owner:
			caravans += 1
	return {"towns": n, "avg": total / maxf(1.0, float(n)), "low": low if n > 0 else 60.0,
		"strikes": strikes, "grain_eta_s": grain_eta_s, "war": war, "caravans": caravans,
		"gold": float(home.stock.get("gold", 0)) if home != null else 0.0,
		"market": home.level("market") if home != null else 0,
		"rep": tl.rep(owner)}


## Situational score of `edict` (personality preference not included).
static func score(edict: String, s: Dictionary) -> float:
	var low: float = float(s["low"])
	var avg: float = float(s["avg"])
	var gold: float = float(s["gold"])
	match edict:
		"harvest_tithe":
			var low_grain: bool = float(s["grain_eta_s"]) <= TownMood.num("ai", "grain_reserve_s", 150.0)
			return (1.0 if low_grain else 0.2) + (0.3 if avg >= 60.0 else 0.0) \
				- (1.2 if low < 45.0 else 0.0)
		"conscription":
			return (1.0 if bool(s["war"]) else -0.3) - (1.0 if low < 40.0 else 0.0)
		"market_charter":
			return (0.5 if int(s["market"]) >= 1 else -1.0) + (0.3 if gold >= 25.0 else -0.4)
		"festival":
			var cost: float = float((TownMood.edict_def("festival").get("cost", {}) as Dictionary).get("gold", 15))
			if gold < cost + 5.0:
				return -2.0
			return 1.6 if low < 42.0 else (0.5 if avg < 55.0 else -0.6)
		"martial_law":
			if int(s["strikes"]) > 0 and low < 22.0:
				return 1.8
			return 0.4 if low < 30.0 else -1.2
		"open_roads":
			return (0.7 if int(s["caravans"]) > 0 else 0.1) - (0.5 if bool(s["war"]) else 0.0)
		"poor_relief":
			if gold < 8.0 * float(s["towns"]):
				return -1.5
			return (0.9 if avg < 50.0 else 0.1) + (0.5 if float(s["rep"]) < -20.0 else 0.0)
		"forced_labour":
			return (0.7 if avg >= 68.0 and low >= 60.0 else -1.0) - (0.6 if float(s["rep"]) < -25.0 else 0.0)
	return 0.0


## One edict decision for `owner`. Returns the edict toggled ("" for none).
static func think_if_due(game: Node, owner: String) -> String:
	var tl: TownMood = game.town_life
	if game.clock < float(tl.next_think.get(owner, TownMood.num("ai", "first_think_s", 60.0))):
		return ""
	tl.next_think[owner] = game.clock + TownMood.num("ai", "think_every_s", 45.0)
	return think(game, owner, owner if owner in ["baron", "warlord", "merchant"] else "player")


static func think(game: Node, owner: String, personality: String) -> String:
	var tl: TownMood = game.town_life
	var s: Dictionary = situation(game, owner)
	if int(s["towns"]) == 0:
		return ""
	var prefs: Dictionary = (TownMood.rule("ai", "personality", {}) as Dictionary).get(personality, {})
	var enact_at: float = TownMood.num("ai", "enact_at", 1.0)
	var drop_at: float = TownMood.num("ai", "drop_at", 0.2)
	# Revoke the worst active edict that no longer pays its way.
	var worst: String = ""
	var worst_v: float = INF
	for e: String in tl.active_of(owner):
		if TownMood.edict_def(e).has("duration_s"):
			continue
		var v: float = score(e, s) + float(prefs.get(e, 0.0))
		if v < drop_at and v < worst_v and game.edict_block_reason(owner, e) == "":
			worst = e
			worst_v = v
	if worst != "" and game.toggle_edict(owner, worst):
		return worst
	var best: String = ""
	var best_v: float = enact_at
	for e: String in TownMood.edict_ids():
		if tl.is_active(owner, e):
			continue
		var v: float = score(e, s) + float(prefs.get(e, 0.0))
		if v >= best_v and game.edict_block_reason(owner, e) == "":
			best = e
			best_v = v
	if best != "" and game.toggle_edict(owner, best):
		return best
	return ""

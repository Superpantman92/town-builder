class_name Accords
extends RefCounted
## Issue #219 Diplomacy 3: peace with terms, vassalage, marriages and
## hostages. Pure bookkeeping plus the static judgement maths; `Game` (the
## "Diplomacy 3" section of game_state.gd) applies the effects. Tuning lives
## in data/accords.json (read via `Accords.cfg()`), GDD section 48.
##
## Peace terms (a "peace" treaty's terms Dictionary, every key optional):
##   "gold_per_min" + "payer" / "payee"  tribute over the treaty's length
##   "cede" (site id) + "cede_from"       a town or fort changes hands
##   "lift_by"                            that lord lifts its embargo on the other
##   "hostage_from"                       that lord hands over a hostage

const PATH := "res://data/accords.json"

static var _cfg: Dictionary = {}

## vassal owner -> {"liege", "since", "acc"}
var vassals: Dictionary = {}
## owner -> times it swore fealty this match.
var kneels: Dictionary = {}
## {"id", "name", "giver", "holder", "treaty_id" (-1 = forfeit), "since"}
var hostages: Array[Dictionary] = []
## {"id", "a", "b", "names", "treaty_id", "since"}
var marriages: Array[Dictionary] = []
## Inheritance claims: {"claimant", "house", "site"}
var claims: Array[Dictionary] = []
## "peace_deals", "peace_terms" (kind -> n), "peace_breaks", "vassals",
## "rebellions", "rebellions_crushed", "independence", "marriages",
## "inheritances", "claims_won", "hostages", "executed", "released",
## "spared" (last towns kept by fealty), "peace_offers", "peace_refused"
var stats: Dictionary = {}
var rng := RandomNumberGenerator.new()
var _next_id: int = 1
var _name_i: int = 0
## owner -> clock of its next AI peace / marriage / rebellion check.
var next_peace: Dictionary = {}
var next_marriage: Dictionary = {}
var next_rebel: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f: FileAccess = FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_cfg = d
	return _cfg


static func sec(section: String, key: String, fallback: float = 0.0) -> float:
	return float((cfg().get(section, {}) as Dictionary).get(key, fallback))


## Personality trait of an owner ("peace", "marriage", "vassal_accept",
## "rebel", "execute", "demand"); unknown owners judge as a Baron.
static func trait_of(personality: String, key: String, fallback: float = 0.0) -> float:
	var all: Dictionary = cfg().get("personalities", {})
	var p: Dictionary = all.get(personality, all.get("baron", {}))
	return float(p.get(key, fallback))


func reset(seed_value: int) -> void:
	vassals.clear()
	kneels.clear()
	hostages.clear()
	marriages.clear()
	claims.clear()
	stats = {"peace_terms": {}}
	_next_id = 1
	_name_i = 0
	rng.seed = seed_value * 13 + 219
	next_peace.clear()
	next_marriage.clear()
	next_rebel.clear()


func bump(key: String, by: int = 1) -> void:
	stats[key] = int(stats.get(key, 0)) + by


# --- war score and peace judgement -------------------------------------------

## War score from one side, -1 (losing badly) .. 1 (winning). ctx keys:
## "ratio" (my power / theirs), "towns" (mine - theirs), "crowns" (mine -
## theirs), "grudge" (their grudge on me - mine on them: hurt dealt).
static func war_score(ctx: Dictionary) -> float:
	var ratio: float = float(ctx.get("ratio", 1.0))
	var power: float = clampf(ratio - 1.0, -1.0, 1.5) if ratio >= 1.0 else -clampf(1.0 / maxf(ratio, 0.05) - 1.0, 0.0, 1.5)
	var s: float = sec("war_score", "w_power", 0.45) * power \
		+ sec("war_score", "w_towns", 0.25) * clampf(float(ctx.get("towns", 0)), -2.0, 2.0) \
		+ sec("war_score", "w_crowns", 0.08) * clampf(float(ctx.get("crowns", 0)), -4.0, 4.0) \
		+ sec("war_score", "w_grudge", 0.05) * clampf(float(ctx.get("grudge", 0.0)), -6.0, 6.0)
	return clampf(s, -1.0, 1.0)


## Value of peace `terms` to `me` (judge points; > 0 means they favour me).
## `greed` scales gold. `cede_kind` is "town" or "fort" for the ceded site.
static func terms_value(terms: Dictionary, me: String, greed: float = 1.0, cede_kind: String = "fort") -> float:
	var v: float = 0.0
	var g: float = float(terms.get("gold_per_min", 0))
	if g > 0.0:
		var w: float = sec("peace", "w_gold", 0.18)
		if String(terms.get("payee", "")) == me:
			v += w * g * greed
		elif String(terms.get("payer", "")) == me:
			v -= w * g * (1.0 + greed) * 0.5
	if String(terms.get("cede", "")) != "":
		var c: float = sec("peace", "cede_town" if cede_kind == "town" else "cede_fort", 1.4)
		v += -c if String(terms.get("cede_from", "")) == me else c
	if String(terms.get("lift_by", "")) != "":
		var l: float = sec("peace", "lift_embargo", 0.6)
		v += -l * 0.5 if String(terms.get("lift_by", "")) == me else l
	if String(terms.get("hostage_from", "")) != "":
		var h: float = sec("peace", "hostage", 0.9)
		v += -h * 0.5 if String(terms.get("hostage_from", "")) == me else h
	return v


## Kinds of term present, for stats ("tribute", "cede", "embargo", "hostage").
static func term_kinds(terms: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if int(terms.get("gold_per_min", 0)) > 0:
		out.append("tribute")
	if String(terms.get("cede", "")) != "":
		out.append("cede")
	if String(terms.get("lift_by", "")) != "":
		out.append("embargo")
	if String(terms.get("hostage_from", "")) != "":
		out.append("hostage")
	return out


## How `me` judges a peace with `terms`. ctx keys: "me", "from" (the
## proposer), "personality", "greed", "war_score" (mine vs the proposer),
## "reputation" (the proposer's), "relation", "grudge" (mine on the
## proposer), "betrayed_me", "cede_kind". Returns {"accept", "score",
## "reason", "counter"} where counter holds terms with "from" / "to".
static func evaluate_peace(terms: Dictionary, ctx: Dictionary) -> Dictionary:
	var me: String = String(ctx.get("me", ""))
	var pers: String = String(ctx.get("personality", "baron"))
	var greed: float = float(ctx.get("greed", 1.0))
	var ws: float = float(ctx.get("war_score", 0.0))
	var parts: Dictionary = {
		"war": -sec("peace", "w_war_score", 2.2) * ws,
		"reputation": sec("peace", "w_reputation", 0.8) * float(ctx.get("reputation", 0.0)) / 100.0,
		"relation": sec("peace", "w_relation", 0.8) * float(ctx.get("relation", 0)) / 100.0,
		"grudge": -sec("peace", "w_grudge", 0.25) * minf(float(ctx.get("grudge", 0.0)), 8.0),
		"oathbreaker": -sec("peace", "w_betrayed_me", 2.0) * float(ctx.get("betrayed_me", 0)),
		"terms": terms_value(terms, me, greed, String(ctx.get("cede_kind", "fort"))),
	}
	var s: float = sec("peace", "base", -0.4) + trait_of(pers, "peace", 0.0)
	var best_k: String = ""
	var best_v: float = 0.0
	for k: String in parts:
		s += float(parts[k])
		if absf(float(parts[k])) > absf(best_v):
			best_k = k
			best_v = float(parts[k])
	var accept: bool = s >= 0.0
	var counter: Dictionary = {}
	if not accept and s >= -sec("peace", "counter_band", 3.0):
		var ct: Dictionary = _counter(terms, -s, greed, int(ctx.get("betrayed_me", 0)) > 0)
		if not ct.is_empty():
			counter = {"kind": "peace", "terms": ct}
	return {"accept": accept, "score": s, "reason": _reason(best_k, best_v, accept), "counter": counter}


## Terms that would close a gap of `gap` points: more tribute from the
## proposer (capped), a hostage from an oathbreaker.
static func _counter(terms: Dictionary, gap: float, greed: float, want_hostage: bool) -> Dictionary:
	var t: Dictionary = {}
	for k: String in ["cede", "cede_from", "lift_by"]:
		if terms.has(k):
			t[k] = terms[k]
	if want_hostage or terms.has("hostage_from"):
		t["hostage_from"] = "from"
		gap -= sec("peace", "hostage", 0.9) if not terms.has("hostage_from") else 0.0
	var per_gold: float = maxf(sec("peace", "w_gold", 0.18) * maxf(greed, 0.1), 0.01)
	var have: int = int(terms.get("gold_per_min", 0)) if String(terms.get("payer", "")) == "from" else 0
	var need: int = have + maxi(0, ceili(gap / per_gold))
	if need > 0:
		var cap: int = int(sec("peace", "tribute_max", 12))
		if need > cap:
			return {}
		t["gold_per_min"] = need
		t["payer"] = "from"
	return t


static func _reason(key: String, v: float, accept: bool) -> String:
	if accept:
		match key:
			"war": return "Tired of a losing war"
			"terms": return "The terms are generous"
			"reputation", "relation": return "Trusts your word"
		return "Agrees to peace"
	match key:
		"war": return "Is winning this war"
		"terms": return "The terms are too harsh"
		"grudge": return "Wants revenge first"
		"oathbreaker": return "You broke a peace before"
		"reputation": return "Distrusts a tyrant"
		"relation": return "Relations are too poor"
	return "Not ready for peace"


# --- marriage ------------------------------------------------------------------

## How a lord judges a marriage pact. ctx: "personality", "relation",
## "grudge", "ratio" (proposer power / mine), "reputation" (proposer's).
static func evaluate_marriage(ctx: Dictionary) -> Dictionary:
	var pers: String = String(ctx.get("personality", "baron"))
	var s: float = sec("marriage", "base", -0.5) + trait_of(pers, "marriage", 0.0) \
		+ sec("marriage", "w_relation", 2.0) * float(ctx.get("relation", 0)) / 100.0 \
		- sec("marriage", "w_grudge", 0.4) * minf(float(ctx.get("grudge", 0.0)), 6.0) \
		+ sec("marriage", "w_power", 0.5) * (clampf(float(ctx.get("ratio", 1.0)), 0.0, 2.0) - 0.7) \
		+ sec("marriage", "w_reputation", 0.6) * float(ctx.get("reputation", 0.0)) / 100.0
	var accept: bool = s >= 0.0
	var reason: String = "A fine match" if accept else ("Holds a grudge" if float(ctx.get("grudge", 0.0)) > 2.0 else "Not a worthy match")
	return {"accept": accept, "score": s, "reason": reason, "counter": {}}


# --- vassals ---------------------------------------------------------------------

func liege_of(o: String) -> String:
	return String((vassals.get(o, {}) as Dictionary).get("liege", ""))


func is_vassal(o: String) -> bool:
	return vassals.has(o)


func vassals_of(liege: String) -> Array[String]:
	var out: Array[String] = []
	for v: String in vassals:
		if String(vassals[v]["liege"]) == liege:
			out.append(v)
	out.sort()
	return out


func make_vassal(vassal: String, liege: String, clock: float) -> void:
	vassals[vassal] = {"liege": liege, "since": clock, "acc": 0.0}
	kneels[vassal] = int(kneels.get(vassal, 0)) + 1
	bump("vassals")


func free_vassal(vassal: String) -> String:
	var liege: String = liege_of(vassal)
	vassals.erase(vassal)
	return liege


## Crowns a liege earns from its vassals.
func vassal_crowns(liege: String) -> int:
	return mini(vassals_of(liege).size() * int(sec("vassal", "crowns_per_vassal", 1)), int(sec("vassal", "crowns_max", 2)))


## True when a vassal throws off its liege: the liege is weak next to it
## (power ratio vassal / liege >= rebel_ratio) or hated (reputation at or
## below rebel_rep), and the personality-scaled roll passes.
static func should_rebel(personality: String, ratio: float, liege_rep: float, roll: float) -> bool:
	if ratio < sec("vassal", "rebel_ratio", 0.9) and liege_rep > sec("vassal", "rebel_rep", -25.0):
		return false
	var chance: float = sec("vassal", "rebel_chance", 0.25) * trait_of(personality, "rebel", 1.0)
	if liege_rep <= sec("vassal", "rebel_rep", -25.0):
		chance *= 1.5
	return roll < chance


static func accepts_fealty(personality: String, roll: float) -> bool:
	return roll < trait_of(personality, "vassal_accept", 0.7)


static func should_execute(personality: String, roll: float) -> bool:
	return roll < trait_of(personality, "execute", 0.3)


# --- hostages --------------------------------------------------------------------

func _next_name(list_key: String) -> String:
	var names: Array = (cfg().get(list_key, {}) as Dictionary).get("names", ["a noble child"])
	var n: String = String(names[_name_i % names.size()])
	_name_i += 1
	return n


func add_hostage(giver: String, holder: String, treaty_id: int, clock: float) -> Dictionary:
	var h: Dictionary = {"id": _next_id, "name": _next_name("hostage"), "giver": giver, "holder": holder,
		"treaty_id": treaty_id, "since": clock}
	_next_id += 1
	hostages.append(h)
	bump("hostages")
	return h


func hostage(id: int) -> Dictionary:
	for h: Dictionary in hostages:
		if int(h["id"]) == id:
			return h
	return {}


func hostages_of_treaty(treaty_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h: Dictionary in hostages:
		if int(h["treaty_id"]) == treaty_id:
			out.append(h)
	return out


func held_by(holder: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h: Dictionary in hostages:
		if String(h["holder"]) == holder:
			out.append(h)
	return out


## True when `holder` keeps a hostage from `giver` under a live treaty.
func guarded(giver: String, holder: String) -> bool:
	for h: Dictionary in hostages:
		if String(h["giver"]) == giver and String(h["holder"]) == holder and int(h["treaty_id"]) >= 0:
			return true
	return false


# --- marriages and claims ----------------------------------------------------------

func add_marriage(a: String, b: String, treaty_id: int, clock: float) -> Dictionary:
	var m: Dictionary = {"id": _next_id, "a": a, "b": b, "names": [_next_name("marriage"), _next_name("marriage")],
		"treaty_id": treaty_id, "since": clock}
	_next_id += 1
	marriages.append(m)
	bump("marriages")
	return m


func marriage_of(o: String) -> Dictionary:
	for m: Dictionary in marriages:
		if String(m["a"]) == o or String(m["b"]) == o:
			return m
	return {}


func spouse_of(o: String) -> String:
	var m: Dictionary = marriage_of(o)
	if m.is_empty():
		return ""
	return String(m["b"]) if String(m["a"]) == o else String(m["a"])


func end_marriage(treaty_id: int) -> Dictionary:
	for m: Dictionary in marriages:
		if int(m["treaty_id"]) == treaty_id:
			marriages.erase(m)
			return m
	return {}


func add_claim(claimant: String, house: String, site_id: String) -> void:
	for c: Dictionary in claims:
		if String(c["claimant"]) == claimant and String(c["site"]) == site_id:
			return
	claims.append({"claimant": claimant, "house": house, "site": site_id})


func claims_of(claimant: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in claims:
		if String(c["claimant"]) == claimant:
			out.append(c)
	return out


## Removes and returns `claimant`'s claim on `site_id`, or {}.
func settle_claim(claimant: String, site_id: String) -> Dictionary:
	for c: Dictionary in claims:
		if String(c["claimant"]) == claimant and String(c["site"]) == site_id:
			claims.erase(c)
			return c
	return {}


## Text lines for the lord feed: accords.json "lines" -> personality -> kind.
static func line(personality: String, kind: String, roll: int) -> String:
	var pool: Array = ((cfg().get("lines", {}) as Dictionary).get(personality, {}) as Dictionary).get(kind, [])
	if pool.is_empty():
		return ""
	return String(pool[absi(roll) % pool.size()])

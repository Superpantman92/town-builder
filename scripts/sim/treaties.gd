class_name Treaties
extends RefCounted
## Issue #173 living diplomacy: active treaties between lords, proposals
## waiting for the player, betrayals and the stats the playtest prints.
## Pure logic; tuning in data/diplomacy_ai.json (read via `Treaties.cfg()`).
##
## A treaty is a Dictionary:
##   {"id", "kind", "a", "b", "from", "started", "until", "terms", "acc"}
## kinds: pact, alliance, tribute, trade_deal, joint_attack, ceasefire.
## Terms: tribute {"payer", "payee", "gold_per_min"}; trade_deal {"a_gives",
## "b_gives", "per_min"}; joint_attack {"target"}.

const KINDS: Array[String] = ["pact", "alliance", "tribute", "trade_deal", "joint_attack", "ceasefire", "trade_pact",
	"peace", "marriage"]
const NAMES: Dictionary = {"pact": "Non-aggression pact", "alliance": "Alliance", "tribute": "Tribute",
	"trade_deal": "Trade deal", "joint_attack": "Joint attack", "ceasefire": "Ceasefire", "trade_pact": "Trade pact",
	"peace": "Peace treaty", "marriage": "Marriage pact"}
## Kinds that mean "we do not attack each other".
const PEACE: Array[String] = ["pact", "alliance", "tribute", "ceasefire", "peace", "marriage"]
## Issue #219: peace kinds that count toward max_peace_partners (a peace
## treaty that ends a war and a marriage do not).
const CAPPED: Array[String] = ["pact", "alliance", "tribute", "ceasefire"]
const PATH := "res://data/diplomacy_ai.json"

static var _cfg: Dictionary = {}

var active: Array[Dictionary] = []
## Proposals waiting for an answer from the player:
## {"id", "kind", "from", "to", "terms", "expires", "text"}
var pending: Array[Dictionary] = []
## {"t", "by", "victim", "kind"}
var betrayals: Array[Dictionary] = []
## "pacts", "alliances", "tributes", "trade_deals", "joint_attacks", "ceasefires",
## "betrayals", "tribute_gold", "trade_units", "defence_joins", "proposals",
## "proposals_to_player", "player_accepted", "player_declined", "expired", "voided"
var stats: Dictionary = {}
var _next_id: int = 1
var rng := RandomNumberGenerator.new()
## owner -> clock of its next AI proposal / betrayal check.
var next_propose: Dictionary = {}
var next_betray_check: Dictionary = {}
## Clock of the next proposal any AI may send the player.
var next_player_proposal: float = 0.0
## "ally|victim" -> clock of the last join-defence march.
var join_cooldown: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f: FileAccess = FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_cfg = d
	return _cfg


static func num(key: String, fallback: float = 0.0) -> float:
	return float(cfg().get(key, fallback))


static func sub(section: String, key: String, fallback: float = 0.0) -> float:
	return float((cfg().get(section, {}) as Dictionary).get(key, fallback))


static func duration(kind: String) -> float:
	return float((cfg().get("durations_s", {}) as Dictionary).get(kind, 300.0))


static func kind_name(kind: String) -> String:
	return String(NAMES.get(kind, kind.capitalize()))


func reset(seed_value: int) -> void:
	active.clear()
	pending.clear()
	betrayals.clear()
	stats = {}
	_next_id = 1
	rng.seed = seed_value * 7 + 173
	next_propose.clear()
	next_betray_check.clear()
	next_player_proposal = num("first_proposal_s", 240.0)
	join_cooldown.clear()


func bump(key: String, by: int = 1) -> void:
	stats[key] = int(stats.get(key, 0)) + by


static func _stat_key(kind: String) -> String:
	return {"pact": "pacts", "alliance": "alliances", "tribute": "tributes", "trade_deal": "trade_deals",
		"joint_attack": "joint_attacks", "ceasefire": "ceasefires", "trade_pact": "trade_pacts",
		"peace": "peace_deals", "marriage": "marriages"}.get(kind, kind)


## Adds a treaty between `a` (proposer) and `b`. Returns it.
func make(kind: String, a: String, b: String, terms: Dictionary, clock: float) -> Dictionary:
	var t: Dictionary = {"id": _next_id, "kind": kind, "a": a, "b": b, "from": a, "started": clock,
		"until": clock + duration(kind), "terms": terms.duplicate(true), "acc": 0.0, "acc_b": 0.0}
	_next_id += 1
	active.append(t)
	bump(_stat_key(kind))
	return t


func treaty(id: int) -> Dictionary:
	for t: Dictionary in active:
		if int(t["id"]) == id:
			return t
	return {}


static func involves(t: Dictionary, o: String) -> bool:
	return String(t["a"]) == o or String(t["b"]) == o


static func partner(t: Dictionary, o: String) -> String:
	return String(t["b"]) if String(t["a"]) == o else String(t["a"])


func between(a: String, b: String, kind: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t: Dictionary in active:
		if involves(t, a) and involves(t, b) and a != b and (kind == "" or String(t["kind"]) == kind):
			out.append(t)
	return out


func has(a: String, b: String, kind: String) -> bool:
	return not between(a, b, kind).is_empty()


func of(o: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t: Dictionary in active:
		if involves(t, o):
			out.append(t)
	return out


## True when a pact, alliance, tribute or ceasefire keeps `a` and `b` apart.
func at_peace(a: String, b: String) -> bool:
	if a == b:
		return false
	for t: Dictionary in active:
		if PEACE.has(String(t["kind"])) and involves(t, a) and involves(t, b):
			return true
	return false


## Lords `o` is at peace with through treaties that count toward the cap.
func peace_partners(o: String) -> Array[String]:
	var out: Array[String] = []
	for t: Dictionary in active:
		if CAPPED.has(String(t["kind"])) and involves(t, o):
			var p: String = partner(t, o)
			if not out.has(p):
				out.append(p)
	return out


## Extra AI attack-score multiplier from joint attacks against `target`.
func joint_bias(owner: String, target: String) -> float:
	for t: Dictionary in active:
		if String(t["kind"]) == "joint_attack" and involves(t, owner) \
				and String((t["terms"] as Dictionary).get("target", "")) == target:
			return num("joint_attack_bias", 1.5)
	return 1.0


## Removes and returns treaties whose time ran out.
func expire(clock: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t: Dictionary in active.duplicate():
		if clock >= float(t["until"]):
			active.erase(t)
			out.append(t)
			bump("expired")
	return out


func remove(t: Dictionary) -> void:
	active.erase(t)


func record_betrayal(by: String, victim: String, kind: String, clock: float) -> void:
	betrayals.append({"t": clock, "by": by, "victim": victim, "kind": kind})
	bump("betrayals")


## Betrayals by `culprit` (against `victim` only when given).
func betrayals_by(culprit: String, victim: String = "") -> int:
	var n: int = 0
	for b: Dictionary in betrayals:
		if String(b["by"]) == culprit and (victim == "" or String(b["victim"]) == victim):
			n += 1
	return n


## "Oathbreaker" crowns `owner` loses now (betrayals within oathbreaker_s).
func oath_penalty(owner: String, clock: float) -> int:
	var per: int = int(sub("betrayal", "oathbreaker_crowns", 1))
	var window: float = sub("betrayal", "oathbreaker_s", 600)
	var n: int = 0
	for b: Dictionary in betrayals:
		if String(b["by"]) == owner and clock - float(b["t"]) < window:
			n += per
	return n


func add_proposal(kind: String, from: String, to: String, terms: Dictionary, clock: float, text: String) -> Dictionary:
	var p: Dictionary = {"id": _next_id, "kind": kind, "from": from, "to": to, "terms": terms.duplicate(true),
		"expires": clock + num("proposal_deadline_s", 60.0), "text": text}
	_next_id += 1
	pending.append(p)
	bump("proposals_to_player")
	return p


func proposal(id: int) -> Dictionary:
	for p: Dictionary in pending:
		if int(p["id"]) == id:
			return p
	return {}


## Removes and returns proposals past their deadline.
func expire_proposals(clock: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in pending.duplicate():
		if clock >= float(p["expires"]):
			pending.erase(p)
			out.append(p)
	return out


## Short text of a deal for messages and cards. `a` proposes to `b`;
## `name_of` maps an owner id to a display name.
static func describe(kind: String, terms: Dictionary, a: String, b: String, name_of: Callable) -> String:
	var mins: int = roundi(duration(kind) / 60.0)
	match kind:
		"pact":
			return "a non-aggression pact for %d min" % mins
		"alliance":
			return "an alliance for %d min (shared vision, joint defence)" % mins
		"ceasefire":
			return "a ceasefire for %d min" % mins
		"tribute":
			return "%s pays %s %d gold/min for %d min of peace" % [String(name_of.call(String(terms.get("payer", a)))),
				String(name_of.call(String(terms.get("payee", b)))), int(terms.get("gold_per_min", 0)), mins]
		"trade_deal":
			return "%d %s/min from %s for %d %s/min from %s (%d min)" % [int(terms.get("per_min", 0)),
				String(terms.get("a_gives", "")), String(name_of.call(a)), int(terms.get("per_min", 0)),
				String(terms.get("b_gives", "")), String(name_of.call(b)), mins]
		"joint_attack":
			return "a joint attack on %s for %d min" % [String(name_of.call(String(terms.get("target", "")))), mins]
		"trade_pact":
			return "a trade pact for %d min (safe passage for caravans, %d%% toll share)" % [mins,
				roundi(100.0 * TradeRoads.sub("pact", "toll_share", 0.05))]
		"peace":
			return "peace for %d min%s" % [mins, describe_terms(terms, name_of)]
		"marriage":
			return "a marriage pact for %d min (peace, +%d crown each, inheritance claims)" % [mins,
				int(Accords.sec("marriage", "crowns", 1))]
	return kind


## Issue #219: the terms of a peace treaty as text (", X pays ...").
static func describe_terms(terms: Dictionary, name_of: Callable) -> String:
	var parts: PackedStringArray = []
	if int(terms.get("gold_per_min", 0)) > 0:
		parts.append("%s pays %s %d gold/min" % [String(name_of.call(String(terms.get("payer", "")))),
			String(name_of.call(String(terms.get("payee", "")))), int(terms.get("gold_per_min", 0))])
	if String(terms.get("cede", "")) != "":
		parts.append("%s cedes %s" % [String(name_of.call(String(terms.get("cede_from", "")))), String(terms.get("cede_name", terms.get("cede", "")))])
	if String(terms.get("lift_by", "")) != "":
		parts.append("%s lifts the embargo" % String(name_of.call(String(terms.get("lift_by", "")))))
	if String(terms.get("hostage_from", "")) != "":
		parts.append("%s gives a hostage" % String(name_of.call(String(terms.get("hostage_from", "")))))
	return "" if parts.is_empty() else ": " + "; ".join(parts)

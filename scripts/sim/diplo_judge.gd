class_name DiploJudge
extends RefCounted
## Issue #173: how an AI lord judges a treaty proposal. Pure static logic on
## a context Dictionary that `Game.diplo_context` builds (so tests can feed
## any situation). Weights live in data/diplomacy_ai.json "judge".
##
## ctx keys (all optional): "personality", "ratio" (proposer power / mine),
## "relation" (-100..100), "goodwill", "grudge" (mine against the proposer),
## "betrayed_me" (times the proposer broke a treaty with me), "betrayals"
## (its total), "from_near_victory", "crowns_lead" (proposer crowns - mine),
## "at_war", "gold_in" (gold/min I receive, < 0 when I pay), "trade_gain"
## ((value in - value out) / value out), "target_grudge", "target_is_leader",
## "target_near_victory", "target_is_me", "target_is_from".


static func _w(key: String) -> float:
	return Treaties.sub("judge", key, 0.0)


static func personality(id: String) -> Dictionary:
	var all: Dictionary = Treaties.cfg().get("personalities", {})
	return all.get(id, all.get("baron", {}))


## {"accept": bool, "score": float, "reason": String, "counter": {"kind", "terms"} or {}}
static func evaluate(kind: String, terms: Dictionary, ctx: Dictionary) -> Dictionary:
	var pers: Dictionary = personality(String(ctx.get("personality", "baron")))
	var reasons: Array = []
	if bool(ctx.get("from_near_victory", false)) and not (kind == "tribute" and float(ctx.get("gold_in", 0.0)) > 0.0 \
			and String(ctx.get("personality", "")) == "merchant"):
		return {"accept": false, "score": -99.0, "reason": "You are too close to the crown", "counter": {}}
	if kind == "joint_attack" and (bool(ctx.get("target_is_me", false)) or bool(ctx.get("target_is_from", false))):
		return {"accept": false, "score": -99.0, "reason": "Absurd target", "counter": {}}
	var s: float = float((Treaties.cfg().get("judge", {}).get("kind_base", {}) as Dictionary).get(kind, 0.0))
	s += float((pers.get("kinds", {}) as Dictionary).get(kind, 0.0))
	var parts: Dictionary = {}
	parts["relation"] = _w("w_relation") * float(ctx.get("relation", 0)) / 100.0
	var goodwill: float = float(ctx.get("goodwill", 0.0))
	if kind == "joint_attack":
		goodwill = minf(goodwill, _w("joint_goodwill_cap"))
	parts["goodwill"] = _w("w_goodwill") * goodwill
	parts["grudge"] = -_w("w_grudge") * float(ctx.get("grudge", 0.0))
	parts["oathbreaker"] = -_w("w_betrayed_me") * float(ctx.get("betrayed_me", 0)) \
		- _w("w_betrayals") * float(ctx.get("betrayals", 0))
	# Issue #209: a just lord is trusted, a tyrant is not (baron cares most).
	var rep: float = float(ctx.get("reputation", 0.0))
	if rep != 0.0:
		parts["reputation"] = _w("w_reputation") * float(pers.get("justice", 1.0)) * rep / 100.0
	var ratio: float = float(ctx.get("ratio", 1.0))
	var fear: float = _w("w_fear") * clampf(ratio - 1.0, -1.0, 2.0) \
		+ _w("w_lead_fear") * clampf(float(ctx.get("crowns_lead", 0)), -3.0, 4.0)
	var greed: float = float(pers.get("greed", 1.0))
	match kind:
		"pact":
			parts["power"] = fear
		"ceasefire":
			parts["power"] = fear
			parts["war"] = _w("w_at_war") if bool(ctx.get("at_war", false)) else -2.0
		"alliance":
			parts["power"] = _w("w_ally_power") * (clampf(ratio, 0.0, 2.0) - 0.7)
		"tribute":
			var g: float = float(ctx.get("gold_in", 0.0))
			if g >= 0.0:
				parts["gold"] = _w("w_gold") * g * greed
			else:
				# Paying: only worth it against a much stronger lord.
				parts["gold"] = _w("w_gold") * g * (1.0 + greed)
				parts["power"] = fear * 2.0
		"trade_deal":
			parts["trade"] = _w("w_trade") * clampf(float(ctx.get("trade_gain", 0.0)), -1.0, 1.0) * greed
		"trade_pact":
			# Issue #202: safe caravans and a toll share please the greedy.
			parts["trade"] = _w("w_trade") * 0.5 * greed
		"joint_attack":
			var grudge: float = minf(float(ctx.get("target_grudge", 0.0)), _w("joint_grudge_cap"))
			parts["target"] = _w("w_joint_grudge") * grudge \
				+ (_w("w_joint_leader") if bool(ctx.get("target_is_leader", false)) else 0.0) \
				+ (_w("w_joint_near_victory") if bool(ctx.get("target_near_victory", false)) else 0.0)
	var best_k: String = ""
	var best_v: float = 0.0
	for k: String in parts:
		s += float(parts[k])
		if absf(float(parts[k])) > absf(best_v):
			best_k = k
			best_v = float(parts[k])
	var accept_at: float = _w("accept_at")
	var accept: bool = s >= accept_at
	var counter: Dictionary = {}
	if not accept and s >= accept_at - _w("counter_band"):
		counter = _counter(kind, terms, accept_at - s, greed, float(ctx.get("gold_in", 0.0)) < 0.0)
	return {"accept": accept, "score": s, "reason": _reason(best_k, best_v, accept), "counter": counter}


## Counter-offer that would close a score gap of `gap`: peace kinds ask for
## tribute ("payer": "from" = the proposer pays), tribute demands on me
## are cut, tribute offers to me are raised.
static func _counter(kind: String, terms: Dictionary, gap: float, greed: float, i_pay: bool) -> Dictionary:
	var per_gold: float = maxf(_w("w_gold") * maxf(greed, 0.1), 0.01)
	match kind:
		"pact", "ceasefire":
			return {"kind": "tribute", "terms": {"gold_per_min": maxi(1, ceili(gap / per_gold)), "payer": "from"}}
		"tribute":
			var t: Dictionary = terms.duplicate()
			var g: int = int(t.get("gold_per_min", 1))
			if not i_pay:
				t["gold_per_min"] = g + maxi(1, ceili(gap / per_gold))
			else:
				t["gold_per_min"] = maxi(1, g - maxi(1, ceili(gap / per_gold)))
			return {"kind": "tribute", "terms": t}
	return {}


static func _reason(key: String, v: float, accept: bool) -> String:
	if accept:
		match key:
			"power": return "Fears your strength" if v > 0.0 else "Sees a fair deal"
			"gold": return "Likes the gold"
			"relation", "goodwill": return "Values your friendship"
			"trade": return "Likes the trade"
			"target": return "Shares your enemy"
			"reputation": return "Respects a just ruler"
		return "Agrees"
	match key:
		"grudge": return "Holds a grudge against you"
		"oathbreaker": return "Does not trust an oathbreaker"
		"power": return "Does not fear you"
		"gold": return "Too costly"
		"relation": return "Relations are too poor"
		"trade": return "The trade is unfair"
		"target": return "Has no quarrel with that target"
		"reputation": return "Distrusts a tyrant"
		"war": return "You are not at war"
	return "Not interested"


## True when an AI breaks a peace treaty with a partner. A treacherous lord
## can reopen a front when it is `betray_ratio` stronger and the roll passes.
static func should_betray(personality_id: String, kind: String, my_ratio: float, roll: float) -> bool:
	if not Treaties.PEACE.has(kind):
		return false
	var p: Dictionary = personality(personality_id)
	var treachery: float = float(p.get("treachery", 0.0))
	if treachery <= 0.0:
		return false
	return my_ratio >= Treaties.sub("betrayal", "betray_ratio", 1.6) and roll < treachery

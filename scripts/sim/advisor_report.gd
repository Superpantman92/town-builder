class_name AdvisorReport
extends RefCounted
## Collects faction power at a point in game time and reveals it by intel level.

const BOARDS: Array[String] = ["economy", "military"]
const BANDS: Array[String] = ["Weak", "Moderate", "Strong", "Dominant"]


static func snapshot(at: float, owners: Array[String], towns: Array[Town], armies: Array[Army],
		engagements: Array[Engagement], diplomacy: Diplomacy) -> Dictionary:
	var economy: Dictionary = {}
	var military: Dictionary = {}
	var divisor: float = float(Intel.config()["stock_divisor"])
	for owner: String in owners:
		economy[owner] = 0.0
		military[owner] = 0.0
	var sites: Dictionary = {}
	for t: Town in towns:
		sites[t.id] = t
		if not economy.has(t.owner):
			continue
		if not t.is_fort:
			# Scores stay in gold-equivalent: the silver treasury and silver
			# gold rates are divided by 10 so a Sawmill still adds 1, not 10.
			var per_gold: float = float(Currency.silver_per_gold())
			var output: float = Economy.taxes(t) / per_gold
			var prod: Dictionary = Economy.production(t)
			for r: String in prod:
				output += float(prod[r]) / per_gold if r == "gold" else float(prod[r])
			economy[t.owner] += output + _value(t.stock) / divisor
		military[t.owner] += _unit_value(t.units)
	var battles: Dictionary = {}
	for e: Engagement in engagements:
		battles[e.id] = e
		if e.siege and sites.has(e.site_id):
			var owner: String = (sites[e.site_id] as Town).owner
			if military.has(owner):
				military[owner] += _unit_value(e.survivors_of(Engagement.GARRISON_KEY))
	# Add field armies directly. The away ledger also tracks garrisons in
	# sieges and is cleared on capture even if the old owner's armies survive.
	for a: Army in armies:
		if military.has(a.owner):
			var e: Engagement = battles.get(a.engagement_id)
			military[a.owner] += _unit_value(e.survivors(a) if e != null else a.units)
	var alliances: Array = diplomacy.alliances.keys()
	alliances.sort()
	return {"at": at, "economy": economy, "military": military, "alliances": alliances}


static func _value(amounts: Dictionary) -> float:
	var total: float = 0.0
	var per_gold: float = float(Currency.silver_per_gold())
	for resource: String in Defs.RESOURCE_IDS:
		var amount: float = float(amounts.get(resource, 0.0))
		if resource == "gold":
			total += amount / per_gold
		else:
			total += amount * float(Defs.resources[resource]["exchange_base"])
	return total


static func _unit_value(units: Dictionary) -> float:
	var total: float = 0.0
	for id: String in units:
		total += int(units[id]) * _value(Defs.unit(id).get("cost", {}))
	return total


## Store this filtered view when the report arrives so the Log preserves what
## the advisor actually delivered, including its level and data timestamp.
static func reveal(current: Dictionary, previous: Dictionary, viewer: String, level: int,
		delivered_at: float) -> Dictionary:
	var out: Dictionary = {"at": delivered_at, "sample_at": current["at"], "level": level}
	for board: String in BOARDS:
		var scores: Dictionary = current[board]
		var old_scores: Dictionary = previous[board]
		var ranked: Array = scores.keys()
		ranked.sort_custom(func(a: String, b: String) -> bool:
			if scores[a] == scores[b]:
				return a < b
			return float(scores[a]) > float(scores[b]))
		var rows: Array[Dictionary] = []
		var rank: int = 0
		for i: int in ranked.size():
			var owner: String = ranked[i]
			var score: float = scores[owner]
			if i == 0 or not is_equal_approx(score, float(scores[ranked[i - 1]])):
				rank = i + 1
			if level == 0 and owner != viewer:
				continue
			var row: Dictionary = {"rank": rank}
			if level >= 1:
				row["owner"] = owner
			if level == 2:
				row["band"] = _band(score, Intel.config()[board + "_bands"])
			if level >= 3:
				var old: float = old_scores.get(owner, 0.0)
				row["score"] = score
				row["trend"] = 0 if is_equal_approx(score, old) else int(signf(score - old))
			rows.append(row)
		out[board] = {"total": ranked.size(), "rows": rows}
	if level >= 2:
		out["alliances"] = current["alliances"].duplicate()
	return out


static func _band(score: float, thresholds: Array) -> String:
	for i: int in thresholds.size():
		if score < float(thresholds[i]):
			return BANDS[i]
	return BANDS.back()

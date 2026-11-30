class_name MatchSummary
extends RefCounted
## Issue #164 end-of-match summary, built from a finished match: verdict,
## crowns-over-time series, key battles (largest battle reports), the best
## commander, units trained / lost, gold earned, events and rivalry stats.


## `game` is the Game autoload (or anything with the same fields).
static func build(game: Node) -> Dictionary:
	var winner: String = String(game.match_winner)
	var won: bool = winner == game.PLAYER_TOWN
	var series: Dictionary = {}
	var lords: Array[String] = game.lords()
	for o: String in lords:
		series[o] = [] as Array
	var crowns: Crowns = game.crowns
	for h: Dictionary in crowns.history:
		for o: String in lords:
			(series[o] as Array).append(Vector2(float(h["t"]), float((h["crowns"] as Dictionary).get(o, 0))))
	var stats: Dictionary = game.stats
	var arc: Dictionary = game.arc_stats
	return {
		"won": won,
		"winner": winner,
		"difficulty": String(game.difficulty),
		"ai_count": int(game.ai_count),
		"winner_name": String(game.owner_name(winner)) if winner != "" else "",
		"reason": String(game.match_reason),
		"time": float(game.clock),
		"crowns": crowns.current.duplicate(),
		"series": series,
		"key_battles": key_battles(game.battle_reports),
		"best_commander": best_commander(game.commanders, game.PLAYER_TOWN),
		"units_trained": int(stats.get("units_trained", 0)),
		"units_lost": int(stats.get("units_lost", 0)),
		"battles_won": int(stats.get("battles_won", 0)),
		"battles_lost": int(stats.get("battles_lost", 0)),
		"gold_earned": int(arc.get("gold_earned", 0)),
		"events": (game.world_events as WorldEvents).counts(),
		"coalitions": int(arc.get("coalitions", 0)),
		"oaths": int(arc.get("oaths", 0)),
		# Issue #195: wonders, titles and crises.
		"late_game": game.late_game_summary_lines() if game.has_method("late_game_summary_lines") else PackedStringArray(),
		"milestones": crowns.milestones.duplicate(),
	}


## Up to `n` biggest battles (by units involved): [{"title", "time", "verdict", "size"}].
static func key_battles(reports: Array[Dictionary], n: int = 3) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for r: Dictionary in reports:
		var size: int = 0
		for sd: Dictionary in (r.get("sides", []) as Array):
			size += int(sd.get("before_total", 0))
		rows.append({"title": String(r.get("title", "Battle")), "time": float(r.get("time", 0.0)),
			"verdict": String(r.get("verdict", "")), "size": size, "won": int(r.get("won", -1))})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["size"]) > int(b["size"]))
	return rows.slice(0, n)


## The owner's commander with the most XP (alive or fallen), or {}.
static func best_commander(list: Array[Commander], owner: String) -> Dictionary:
	var best: Commander = null
	for c: Commander in list:
		if c.owner == owner and (best == null or c.xp > best.xp):
			best = c
	if best == null:
		return {}
	return {"name": best.name, "level": best.level, "victories": best.victories, "kills": best.kills,
		"battles": best.battles, "fallen": not best.is_alive()}


static func reason_text(reason: String) -> String:
	match reason:
		"crowns":
			return "reached the crown target"
		"last_lord":
			return "last lord standing"
		"time":
			return "most crowns when time ran out"
		"towns":
			return "held 3 of the 4 towns"
		"defeat":
			return "your last town fell"
	return ""

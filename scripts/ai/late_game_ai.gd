class_name LateGameAi
extends RefCounted
## Issue #195: how an AI lord (and the human-like playtest bot) uses the late
## game. Personality picks the favourite wonder and title (merchant -> Grand
## Market Hall / Treasurer, warlord -> Royal Citadel / Marshal, baron -> Great
## Cathedral / Chancellor). Called from AiController.think and
## HumanLikePlayer.think through the same Game API as the player.

const PERSONALITIES: Array[String] = ["baron", "warlord", "merchant"]
## Share of the stock above AI_KEEP an AI gives its wonder per think.
const AI_SHARE := 0.8
const AI_KEEP := {"wood": 20.0, "stone": 20.0, "iron": 15.0, "grain": 60.0, "gold": 4.0}


## Personality id that drives the late-game choices for `c`.
static func personality_of(c: AiController) -> String:
	if c.owner in PERSONALITIES:
		return c.owner
	# The player town (AI-vs-AI or human-like bot) picks one from its seed.
	return PERSONALITIES[absi(hash(c.town_id) + Game.match_seed) % PERSONALITIES.size()]


## One late-game decision. Returns what it did ("" for nothing).
static func act(c: AiController, t: Town) -> String:
	if not Game.arc_enabled or t == null:
		return ""
	var pid: String = personality_of(c)
	var did: String = titles(c, pid)
	if did != "":
		return did
	return wonders(c, t, pid)


static func titles(c: AiController, pid: String) -> String:
	var o: String = c.owner
	if Game.title_of(o) != "":
		return ""
	var fav: String = LateGame.favourite_title(pid)
	var order: Array[String] = [fav]
	for tid: String in LateGame.title_ids():
		if tid != fav:
			order.append(tid)
	var home: Town = c.home()
	for tid: String in order:
		# The Treasurer pays a levy: a lord short of gold leaves it alone.
		if tid == "treasurer" and (home == null or Treasury.gold(home) < int(LateGame.title_def(tid).get("levy_gold", 6)) * 2):
			continue
		if Game.claim_title(o, tid):
			return "claim:" + tid
	# Contest the favourite title when the votes look winnable, or when its
	# holder is the lord this AI already wants to hurt.
	var key: String = "ai_contest|" + o
	if Game.clock < float(Game.late_game.acc.get(key, 0.0)):
		return ""
	Game.late_game.acc[key] = Game.clock + LateGame.rule("title_rules", "ai_contest_every_s", 90.0)
	var h: String = Game.late_game.holder(fav)
	if h == "" or Game.title_contest_reason(o, fav) != "":
		return ""
	var hated: bool = String(Game.rivalry.targets.get(o, "")) == h
	if hated or expected_votes(o, h) >= 0.0:
		if Game.contest_title(o, fav):
			return "contest:" + fav
	return ""


## Expected vote margin of `me` over `holder` among the other lords.
static func expected_votes(me: String, holder: String) -> float:
	var margin: float = 0.0
	for v: String in Game.lords():
		if v == me or v == holder or Game.towns_held(v) == 0:
			continue
		var w: float = Game.title_vote_weight(v)
		margin += w if Game.title_vote_score(v, me) > Game.title_vote_score(v, holder) else -w
	return margin


static func wonders(c: AiController, t: Town, pid: String) -> String:
	var o: String = c.owner
	var p: Dictionary = Game.late_game.project_of(o)
	if p.is_empty():
		var w: String = pick_wonder(o, pid)
		if w == "" or not ready_for_wonder(t):
			return ""
		var host: Town = Game.town(c.town_id) if Game.town(c.town_id) != null and Game.town(c.town_id).owner == o else t
		if Game.start_wonder(host.id, w):
			return "wonder:" + w
		return ""
	var site: Town = Game.town(String(p["town"]))
	if site == null or site.owner != o:
		return ""
	# Give part of what lies above a working reserve (more when a rival
	# races for the same wonder).
	var share: float = AI_SHARE
	if _rival_lead(String(p["wonder"]), o) >= int(p["stages"]):
		share = minf(share * 1.5, 1.0)
	if Game.contribute_wonder(o, share, AI_KEEP) > 0.0:
		return "give:" + String(p["wonder"])
	return ""


## Military 2 (the late army) comes first.
static func ready_for_wonder(t: Town) -> bool:
	return t.level("town_hall") >= int(LateGame.rule("wonder_rules", "town_hall", 3)) \
		and t.level("military") >= 2


## Favourite wonder unless built or a rival is far ahead on it; else the open
## wonder with the least competition.
static func pick_wonder(o: String, pid: String) -> String:
	var fav: String = LateGame.favourite_wonder(pid)
	if not Game.late_game.built.has(fav) and _rival_lead(fav, o) < 2:
		return fav
	var best: String = ""
	var best_n: int = 99
	for w: String in LateGame.wonder_ids():
		if Game.late_game.built.has(w):
			continue
		var n: int = _rival_lead(w, o)
		if n < best_n:
			best = w
			best_n = n
	return best if best_n < 2 else ""


static func _rival_lead(wonder: String, me: String) -> int:
	var most: int = 0
	for p: Dictionary in Game.late_game.projects_of_wonder(wonder):
		if String(p["owner"]) != me:
			most = maxi(most, int(p["stages"]))
	return most


## True while the AI should hold discretionary builds back to fund its
## wonder's next stage (only the Town Hall and late Military go first).
static func saving(c: AiController, t: Town) -> bool:
	if not Game.arc_enabled:
		return false
	var p: Dictionary = Game.late_game.project_of(c.owner)
	if p.is_empty() or String(p["town"]) != t.id or Game.late_game.stage_block_reason(p) != "":
		return false
	return true

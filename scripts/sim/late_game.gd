class_name LateGame
extends RefCounted
## Issue #195 late game: wonders, royal titles and endgame crises.
##
## Pure bookkeeping with its own seeded RNG (the match RNG stays untouched).
## `Game` pays costs, applies effects, spawns armies and talks to the UI; this
## class decides who holds what. Tuning: data/late_game.json, GDD section 40.

const PATH := "res://data/late_game.json"

static var _cfg: Dictionary = {}

var rng := RandomNumberGenerator.new()
## Wonder projects under way: [{"wonder", "owner", "town", "stages", "paid" (toward the
## next stage), "working_until", "started"}]. Resources trickle in; a fully paid
## stage then takes stage_time_s to raise.
var projects: Array[Dictionary] = []
## Finished wonders: wonder id -> town id that holds it (crowns follow the town).
var built: Dictionary = {}
## wonder id -> {"owner", "t"} of the lord who finished it.
var built_by: Dictionary = {}
## title id -> {"owner", "since"}.
var titles: Dictionary = {}
## Open title contests: [{"title", "challenger", "holder", "until", "votes": {voter: candidate}, "battles": {owner: n}}].
var contests: Array[Dictionary] = []
## title id -> clock when it can be contested again.
var contest_ready: Dictionary = {}
## owner -> crowns earned answering foreign invasions.
var defender_crowns: Dictionary = {}
## Active crisis or {}: {"kind", "name", "target" (owner), "town", "started", "until", ...}.
var crisis: Dictionary = {}
## Every crisis that fired: [{"t", "kind", "name", "target", "town"}].
var crises_fired: Array[Dictionary] = []
var next_crisis_check: float = 0.0
var last_crisis_at: float = -INF
## Fractional gold / garrison accumulators: key -> float.
var acc: Dictionary = {}
## Treasurer levy timer: clock of the next levy.
var next_levy: float = 0.0
## Counters for the end screen and the playtest harness.
var stats: Dictionary = {}
## owner -> clock until which a lord stripped of a title cannot claim one.
var barred_until: Dictionary = {}
## Lines for the end screen: [{"t", "text"}].
var chronicle: Array[Dictionary] = []


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Defs.load_json(PATH)
	return _cfg


static func wonder_ids() -> Array[String]:
	var out: Array[String] = []
	for k: String in (cfg().get("wonders", {}) as Dictionary):
		out.append(k)
	return out


static func wonder_def(id: String) -> Dictionary:
	return (cfg().get("wonders", {}) as Dictionary).get(id, {}) as Dictionary


static func title_ids() -> Array[String]:
	var out: Array[String] = []
	for k: String in (cfg().get("titles", {}) as Dictionary):
		out.append(k)
	return out


static func title_def(id: String) -> Dictionary:
	return (cfg().get("titles", {}) as Dictionary).get(id, {}) as Dictionary


static func crisis_def(kind: String) -> Dictionary:
	return ((cfg().get("crises", {}) as Dictionary).get("kinds", {}) as Dictionary).get(kind, {}) as Dictionary


static func rule(section: String, key: String, fallback: float) -> float:
	return float((cfg().get(section, {}) as Dictionary).get(key, fallback))


static func stage_cost(wonder: String) -> Dictionary:
	return (wonder_def(wonder).get("stage_cost", {}) as Dictionary).duplicate()


static func stages_needed(wonder: String) -> int:
	return int(wonder_def(wonder).get("stages", 4))


## The wonder and title a personality favours ("baron" -> cathedral / chancellor).
static func favourite_wonder(personality: String) -> String:
	for w: String in wonder_ids():
		if String(wonder_def(w).get("personality", "")) == personality:
			return w
	return wonder_ids()[0]


static func favourite_title(personality: String) -> String:
	for t: String in title_ids():
		if String(title_def(t).get("personality", "")) == personality:
			return t
	return title_ids()[0]


func reset(seed_value: int) -> void:
	rng.seed = seed_value * 104729 + 195
	projects.clear()
	built.clear()
	built_by.clear()
	titles.clear()
	contests.clear()
	contest_ready.clear()
	defender_crowns.clear()
	crisis = {}
	crises_fired.clear()
	barred_until.clear()
	acc.clear()
	chronicle.clear()
	next_crisis_check = rule("crises", "start_after_s", 1800.0)
	last_crisis_at = -INF
	next_levy = 0.0
	stats = {"wonders_started": 0, "wonder_stages": 0, "wonders_built": 0, "stages_lost": 0,
		"titles_claimed": 0, "contests": 0, "titles_won_by_contest": 0, "titles_stripped": 0,
		"crises": 0, "invasions_beaten": 0, "defender_crowns": 0, "succession_settled": 0,
		"wonder_coalitions": 0}


func note(clock: float, text: String) -> void:
	chronicle.append({"t": clock, "text": text})


func bump(key: String, n: int = 1) -> void:
	stats[key] = int(stats.get(key, 0)) + n


# --- Wonders -----------------------------------------------------------------

func project_of(owner: String) -> Dictionary:
	for p: Dictionary in projects:
		if String(p["owner"]) == owner:
			return p
	return {}


func projects_of_wonder(wonder: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in projects:
		if String(p["wonder"]) == wonder:
			out.append(p)
	return out


## Stage progress 0..1 of a project, counting the stage under way.
static func progress(p: Dictionary, clock: float) -> float:
	if p.is_empty():
		return 0.0
	var n: int = stages_needed(String(p["wonder"]))
	var done: float = float(p["stages"])
	var until: float = float(p.get("working_until", 0.0))
	if until > 0.0:
		var span: float = maxf(float(wonder_def(String(p["wonder"])).get("stage_time_s", 60)), 0.01)
		done += 0.5 + 0.5 * clampf(1.0 - (until - clock) / span, 0.0, 1.0)
	else:
		done += 0.5 * paid_share(p)
	return clampf(done / float(maxi(n, 1)), 0.0, 1.0)


## Why `owner` cannot start `wonder` at `site` ("" when it can).
func start_block_reason(owner: String, wonder: String, site: Town) -> String:
	if wonder_def(wonder).is_empty():
		return "Unknown wonder"
	if built.has(wonder):
		return "Already built"
	if site == null or site.is_fort or site.owner != owner:
		return "Needs one of your towns"
	if site.level("town_hall") < int(rule("wonder_rules", "town_hall", 3)):
		return "Needs Town Hall %d" % int(rule("wonder_rules", "town_hall", 3))
	if not project_of(owner).is_empty():
		return "Already building a wonder"
	for w: String in built:
		if String(built[w]) == site.id:
			return "This town already holds a wonder"
	for p: Dictionary in projects:
		if String(p["town"]) == site.id:
			return "This town already builds a wonder"
	return ""


## Share 0..1 of the next stage's cost already paid.
static func paid_share(p: Dictionary) -> float:
	var cost: Dictionary = stage_cost(String(p["wonder"]))
	var need: float = 0.0
	var have: float = 0.0
	var paid: Dictionary = p.get("paid", {})
	for r: String in cost:
		need += float(cost[r])
		have += minf(float(paid.get(r, 0.0)), float(cost[r]))
	return have / need if need > 0.0 else 1.0


## What is still owed for the next stage: resource -> amount.
static func owed(p: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var cost: Dictionary = stage_cost(String(p["wonder"]))
	var paid: Dictionary = p.get("paid", {})
	for r: String in cost:
		var left: float = float(cost[r]) - float(paid.get(r, 0.0))
		if left > 0.0:
			out[r] = left
	return out


## Adds `amounts` to the project's stage purse; starts the stage when it is
## fully paid. Returns true when the stage began.
func pay_in(p: Dictionary, amounts: Dictionary, clock: float) -> bool:
	var paid: Dictionary = p.get("paid", {})
	for r: String in amounts:
		paid[r] = float(paid.get(r, 0.0)) + float(amounts[r])
	p["paid"] = paid
	if owed(p).is_empty() and float(p.get("working_until", 0.0)) <= 0.0:
		p["paid"] = {}
		begin_stage(p, clock)
		return true
	return false


func start(owner: String, wonder: String, town_id: String, clock: float) -> Dictionary:
	var p: Dictionary = {"wonder": wonder, "owner": owner, "town": town_id, "stages": 0,
		"paid": {}, "working_until": 0.0, "started": clock}
	projects.append(p)
	bump("wonders_started")
	return p


## Why the next stage of `p` cannot begin ("" when it can; costs are checked by Game).
func stage_block_reason(p: Dictionary) -> String:
	if p.is_empty():
		return "No wonder under way"
	if built.has(String(p["wonder"])):
		return "Already built"
	if float(p.get("working_until", 0.0)) > 0.0:
		return "A stage is under way"
	return ""


func begin_stage(p: Dictionary, clock: float) -> void:
	p["working_until"] = clock + float(wonder_def(String(p["wonder"])).get("stage_time_s", 60))


## Finishes stages whose timer ran out. Returns [{"kind": "stage"|"built"|"lost", "project", "wonder", "owner"}].
func step_wonders(clock: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in projects.duplicate():
		var until: float = float(p.get("working_until", 0.0))
		if until <= 0.0 or clock < until or not projects.has(p):
			continue
		p["working_until"] = 0.0
		p["stages"] = int(p["stages"]) + 1
		bump("wonder_stages")
		var w: String = String(p["wonder"])
		if int(p["stages"]) < stages_needed(w):
			out.append({"kind": "stage", "project": p, "wonder": w, "owner": String(p["owner"])})
			continue
		built[w] = String(p["town"])
		built_by[w] = {"owner": String(p["owner"]), "t": clock}
		bump("wonders_built")
		out.append({"kind": "built", "project": p, "wonder": w, "owner": String(p["owner"])})
		for other: Dictionary in projects_of_wonder(w):
			projects.erase(other)
			if other != p:
				out.append({"kind": "lost", "project": other, "wonder": w, "owner": String(other["owner"])})
	return out


## A raid on `town_id` sets the stage under way back by raid_delay_s (or
## spills a share of the stage purse). Returns the project or {}.
func raided(town_id: String, clock: float) -> Dictionary:
	for p: Dictionary in projects:
		if String(p["town"]) != town_id:
			continue
		var until: float = float(p.get("working_until", 0.0))
		if until > 0.0:
			var span: float = float(wonder_def(String(p["wonder"])).get("stage_time_s", 60))
			p["working_until"] = minf(until + rule("wonder_rules", "raid_delay_s", 20.0), clock + span * 1.5)
			bump("stages_lost")
			return p
		var paid: Dictionary = p.get("paid", {})
		if paid.is_empty():
			return {}
		for r: String in paid:
			paid[r] = float(paid[r]) * (1.0 - rule("wonder_rules", "raid_spill", 0.2))
		return p
	return {}


## The town changed hands: its project passes to the new owner (unless they
## already build one elsewhere, then it is abandoned). Returns the project or {}.
func captured(town_id: String, new_owner: String) -> Dictionary:
	for p: Dictionary in projects:
		if String(p["town"]) != town_id:
			continue
		var theirs: Dictionary = project_of(new_owner)
		if not theirs.is_empty() and theirs != p:
			projects.erase(p)
		else:
			p["owner"] = new_owner
			p["working_until"] = 0.0
		return p
	return {}


## Wonders held now by `owner`, given town id -> owner.
func wonders_of(owner: String, town_owner: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for w: String in built:
		if String(town_owner.get(String(built[w]), "")) == owner:
			out.append(w)
	return out


## Lord whose wonder project is the most advanced at or past the alarm stage ("" when none).
func alarming_builder(clock: float) -> String:
	var best: String = ""
	var best_p: float = -1.0
	var alarm: int = int(rule("wonder_rules", "alarm_stage", 2))
	for p: Dictionary in projects:
		if int(p["stages"]) >= alarm and progress(p, clock) > best_p:
			best_p = progress(p, clock)
			best = String(p["owner"])
	return best


# --- Titles --------------------------------------------------------------------

func holder(title: String) -> String:
	return String((titles.get(title, {}) as Dictionary).get("owner", ""))


func title_of(owner: String) -> String:
	for t: String in titles:
		if holder(t) == owner:
			return t
	return ""


func has_title(owner: String, title: String) -> bool:
	return owner != "" and holder(title) == owner


## Why `owner` cannot claim `title` ("" when it can). `crowns`: owner -> crowns.
func claim_block_reason(owner: String, title: String, crowns: Dictionary, clock: float) -> String:
	if title_def(title).is_empty():
		return "Unknown title"
	if holder(title) != "":
		return "Held by another lord"
	if title_of(owner) != "":
		return "You already hold a title"
	if clock < float(barred_until.get(owner, 0.0)):
		return "Stripped of a title: wait %ds" % ceili(float(barred_until[owner]) - clock)
	if clock < rule("title_rules", "min_clock_s", 900.0):
		return "Titles open at %d:00" % int(rule("title_rules", "min_clock_s", 900.0) / 60.0)
	var mine: int = int(crowns.get(owner, 0))
	if mine < int(rule("title_rules", "min_crowns", 6)):
		return "Needs %d crowns" % int(rule("title_rules", "min_crowns", 6))
	var best: int = 0
	for o: String in crowns:
		best = maxi(best, int(crowns[o]))
	if mine < best - int(rule("title_rules", "claim_margin", 1)):
		return "Only the crown leader (or within %d) may claim" % int(rule("title_rules", "claim_margin", 1))
	return ""


func claim(title: String, owner: String, clock: float) -> void:
	titles[title] = {"owner": owner, "since": clock}
	contest_ready[title] = clock + rule("title_rules", "min_hold_s", 180.0)
	bump("titles_claimed")


## Takes `title` from its holder (an obligation failed); they are barred from
## claiming for strip_bar_s.
func strip(title: String, clock: float = 0.0) -> String:
	var o: String = holder(title)
	titles.erase(title)
	if o != "":
		barred_until[o] = clock + rule("title_rules", "strip_bar_s", 360.0)
		bump("titles_stripped")
	for c: Dictionary in contests.duplicate():
		if String(c["title"]) == title:
			contests.erase(c)
	return o


func contest_of(title: String) -> Dictionary:
	for c: Dictionary in contests:
		if String(c["title"]) == title:
			return c
	return {}


## Why `challenger` cannot contest `title` ("" when it can).
func contest_block_reason(challenger: String, title: String, crowns: Dictionary, clock: float) -> String:
	var h: String = holder(title)
	if h == "":
		return "Nobody holds it: claim it instead"
	if h == challenger:
		return "You hold it"
	if not contest_of(title).is_empty():
		return "Already contested"
	if title_of(challenger) != "":
		return "You already hold a title"
	if clock < float(contest_ready.get(title, 0.0)):
		return "Contest again in %ds" % ceili(float(contest_ready[title]) - clock)
	if int(crowns.get(challenger, 0)) < int(crowns.get(h, 0)) - int(rule("title_rules", "claim_margin", 1)):
		return "Needs at least %d crowns" % (int(crowns.get(h, 0)) - int(rule("title_rules", "claim_margin", 1)))
	return ""


func open_contest(title: String, challenger: String, clock: float) -> Dictionary:
	var c: Dictionary = {"title": title, "challenger": challenger, "holder": holder(title),
		"until": clock + rule("title_rules", "contest_s", 120.0), "votes": {}, "battles": {}}
	contests.append(c)
	bump("contests")
	return c


func vote(title: String, voter: String, candidate: String) -> bool:
	var c: Dictionary = contest_of(title)
	if c.is_empty() or voter == String(c["challenger"]) or voter == String(c["holder"]):
		return false
	if candidate != String(c["challenger"]) and candidate != String(c["holder"]):
		return false
	(c["votes"] as Dictionary)[voter] = candidate
	return true


## A battle between two contestants counts as a challenge win.
func note_battle(winner: String, loser: String) -> void:
	for c: Dictionary in contests:
		var pair: Array = [String(c["challenger"]), String(c["holder"])]
		if pair.has(winner) and pair.has(loser):
			var b: Dictionary = c["battles"]
			b[winner] = int(b.get(winner, 0)) + 1


## Vote tally {candidate: weight}. `weight_of(voter) -> float` (Chancellor,
## Cathedral double), battle wins add `battle_votes` each.
static func tally(c: Dictionary, weight_of: Callable) -> Dictionary:
	var out: Dictionary = {String(c["challenger"]): 0.0, String(c["holder"]): 0.0}
	var votes: Dictionary = c["votes"]
	for v: String in votes:
		out[String(votes[v])] = float(out.get(String(votes[v]), 0.0)) + float(weight_of.call(v))
	var b: Dictionary = c["battles"]
	for o: String in b:
		if out.has(o):
			out[o] = float(out[o]) + float(b[o]) * rule("title_rules", "battle_votes", 1.0)
	return out


## Closes contests whose time ran out. Returns [{"title", "winner", "loser", "tally"}];
## the challenger must beat the holder (ties keep the holder).
func resolve_contests(clock: float, weight_of: Callable) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in contests.duplicate():
		if clock < float(c["until"]):
			continue
		contests.erase(c)
		var t: Dictionary = tally(c, weight_of)
		var ch: String = String(c["challenger"])
		var h: String = String(c["holder"])
		var title: String = String(c["title"])
		contest_ready[title] = clock + rule("title_rules", "contest_cooldown_s", 300.0)
		if holder(title) != h:
			continue
		# A challenger who took another title meanwhile cannot hold two.
		var won: bool = float(t.get(ch, 0.0)) > float(t.get(h, 0.0)) and title_of(ch) == ""
		if won:
			titles[title] = {"owner": ch, "since": clock}
			bump("titles_won_by_contest")
		out.append({"title": title, "winner": ch if won else h, "loser": h if won else ch, "tally": t, "holder": h})
	return out


# --- Crowns ------------------------------------------------------------------

## Late-game crowns of `owner`: finished wonders it holds, its title, crowns
## from invasions, minus an open succession dispute.
func bonus_crowns(owner: String, town_owner: Dictionary) -> int:
	var n: int = 0
	for w: String in wonders_of(owner, town_owner):
		n += int(wonder_def(w).get("crowns", 2))
	var t: String = title_of(owner)
	if t != "":
		n += int(title_def(t).get("crowns", 1))
	n += int(defender_crowns.get(owner, 0))
	if String(crisis.get("kind", "")) == "succession" and String(crisis.get("target", "")) == owner:
		n -= int(crisis_def("succession").get("crowns_penalty", 1))
	return n


# --- Crises --------------------------------------------------------------------

## Rolls for a crisis on its timer. `decided`: the leader is far ahead.
## Returns the kind to fire or "".
func roll_crisis(clock: float, decided: bool) -> String:
	if clock < next_crisis_check or not crisis.is_empty():
		return ""
	next_crisis_check = clock + rule("crises", "check_every_s", 60.0)
	if crises_fired.size() >= int(rule("crises", "max_per_match", 2)):
		return ""
	if clock - last_crisis_at < rule("crises", "cooldown_s", 420.0):
		return ""
	var chance: float = rule("crises", "decided_chance", 0.45) if decided else rule("crises", "chance", 0.18)
	if rng.randf() >= chance:
		return ""
	return pick_crisis()


func pick_crisis() -> String:
	var kinds: Dictionary = (cfg().get("crises", {}) as Dictionary).get("kinds", {})
	var pool: Array[String] = []
	var total: float = 0.0
	for k: String in kinds:
		var done: bool = false
		for f: Dictionary in crises_fired:
			done = done or String(f["kind"]) == k
		if done:
			continue
		pool.append(k)
		total += float((kinds[k] as Dictionary).get("weight", 1))
	if pool.is_empty():
		return ""
	var roll: float = rng.randf() * total
	for k: String in pool:
		roll -= float((kinds[k] as Dictionary).get("weight", 1))
		if roll <= 0.0:
			return k
	return pool.back()


func start_crisis(kind: String, clock: float, target: String, town_id: String) -> Dictionary:
	var d: Dictionary = crisis_def(kind)
	crisis = {"kind": kind, "name": String(d.get("name", kind)), "target": target, "town": town_id,
		"started": clock, "until": clock + float(d.get("duration_s", 240)), "participants": {}}
	crises_fired.append({"t": clock, "kind": kind, "name": crisis["name"], "target": target, "town": town_id})
	last_crisis_at = clock
	bump("crises")
	return crisis


func end_crisis() -> Dictionary:
	var c: Dictionary = crisis
	crisis = {}
	return c

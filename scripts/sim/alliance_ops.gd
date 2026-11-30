class_name AllianceOps
extends RefCounted
## Issue #191: allies that fight together. Synced joint attacks (two allied
## lords' armies routed to arrive at one target together) and aid requests
## (an attacked lord asks its allies for an army or gold / grain).
## Pure data + rules; `Game` (game_state.gd) issues the orders. Tuning lives
## in data/diplomacy_ai.json "joint_ops" / "aid" (read via `AllianceOps.c()`).
##
## A joint op is a Dictionary:
##   {"id", "a" (proposer), "b" (ally), "target" (site id), "target_owner",
##    "launch_at", "arrive_at", "state", "created", "won", "legs"}
## legs: owner -> {"army", "stage", "travel", "stage_travel", "depart",
##    "staged", "departed", "arrived_at"}
## states: planned (legs heading for staging / waiting), marching (at least
## one leg launched), done, broken, failed.

const OPEN_STATES: Array[String] = ["planned", "marching"]

var ops: Array[Dictionary] = []
## Pending aid requests to the human player:
## {"id", "from", "to", "town", "attacker", "expires"}
var aid_requests: Array[Dictionary] = []
## Aid history: {"t", "by", "to", "answer"} (answer: army, gold, refuse, ignore).
var aid_log: Array[Dictionary] = []
## Playtest counters (see `STAT_KEYS`).
var stats: Dictionary = {}
var _next_id: int = 1
## owner -> clock of its next joint-attack proposal (AI).
var next_joint: Dictionary = {}
## "from|to" -> clock of the last aid request (cooldown).
var aid_cooldown: Dictionary = {}

const STAT_KEYS: Array[String] = ["joint_proposed", "joint_accepted", "joint_refused", "joint_executed",
	"joint_broken", "joint_failed", "joint_won", "joint_spread_sum", "joint_spread_max",
	"joint_player_proposed", "joint_player_accepted", "joint_to_player", "joint_player_joined",
	"aid_requests", "aid_army", "aid_gold", "aid_refused", "aid_ignored",
	"aid_player_requested", "aid_to_player", "aid_player_answered", "ally_attack_alerts"]


static func c(section: String, key: String, fallback: float = 0.0) -> float:
	return Treaties.sub(section, key, fallback)


func reset() -> void:
	ops.clear()
	aid_requests.clear()
	aid_log.clear()
	stats = {}
	for k: String in STAT_KEYS:
		stats[k] = 0
	_next_id = 1
	next_joint.clear()
	aid_cooldown.clear()
	finished.clear()


func bump(key: String, by: int = 1) -> void:
	stats[key] = int(stats.get(key, 0)) + by


func next_id() -> int:
	_next_id += 1
	return _next_id - 1


func op(id: int) -> Dictionary:
	for o: Dictionary in ops:
		if int(o["id"]) == id:
			return o
	return {}


static func is_open(o: Dictionary) -> bool:
	return OPEN_STATES.has(String(o.get("state", "")))


func open_ops() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o: Dictionary in ops:
		if is_open(o):
			out.append(o)
	return out


## Open ops `owner` takes part in.
func open_ops_of(owner: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o: Dictionary in ops:
		if is_open(o) and (String(o["a"]) == owner or String(o["b"]) == owner):
			out.append(o)
	return out


func has_open_between(a: String, b: String) -> bool:
	for o: Dictionary in open_ops_of(a):
		if String(o["a"]) == b or String(o["b"]) == b:
			return true
	return false


## The open op army `army_id` belongs to, or {}.
func op_of_army(army_id: int) -> Dictionary:
	for o: Dictionary in open_ops():
		for k: String in o["legs"]:
			if int((o["legs"][k] as Dictionary)["army"]) == army_id:
				return o
	return {}


## Arrival schedule. `legs` maps owner -> {"travel": full route seconds,
## "stage_travel": staging-node-to-target seconds}. Everyone arrives at
## launch_at + the slowest full route; each leg leaves its staging node at
## arrive_at - stage_travel. Returns {"arrive_at", "depart": {owner: t}}.
static func schedule(legs: Dictionary, launch_at: float) -> Dictionary:
	var slowest: float = 0.0
	for k: String in legs:
		slowest = maxf(slowest, float((legs[k] as Dictionary)["travel"]))
	var arrive: float = launch_at + slowest
	var depart: Dictionary = {}
	for k: String in legs:
		depart[k] = arrive - float((legs[k] as Dictionary)["stage_travel"])
	return {"arrive_at": arrive, "depart": depart}


## Spread in seconds between the first and last leg to arrive (-1 if a leg
## never arrived).
static func spread(o: Dictionary) -> float:
	var lo: float = INF
	var hi: float = -INF
	for k: String in o["legs"]:
		var t: float = float((o["legs"][k] as Dictionary).get("arrived_at", -1.0))
		if t < 0.0:
			return -1.0
		lo = minf(lo, t)
		hi = maxf(hi, t)
	return hi - lo


## Round 8: a launched leg is done once its army is gone (the caller checks
## that), heading home out of combat, or standing still out of combat (it
## took the site, or holds / guards after the fight).
static func leg_done(returning: bool, fighting: bool, standing: bool) -> bool:
	return not fighting and (returning or standing)


## Round 8: the op counts as won when the target changed hands to one of
## the allies or when their combined siege beat the defenders (walls and
## garrison broken) even if too few were left to hold the town.
## Round 9: a joint raid is won once its legs burned `raid_win_fields` fields.
static func op_won(o: Dictionary, site_owner: String) -> bool:
	if String(o.get("mode", "attack")) == "raid" \
			and int(o.get("raided", 0)) >= int(c("joint_ops", "raid_win_fields", 2.0)):
		return true
	return site_owner == String(o["a"]) or site_owner == String(o["b"]) or bool(o.get("siege_won", false))


## Should `me` join a joint attack? ctx: relation (-100..100), grudge (my
## grudge on the target owner), target_is_leader, target_near_victory,
## ratio (my spare army power / target defence power, 0 = no army),
## betrayed_me, threatened (an attack is marching on me), trust_bonus.
## Returns {"accept", "reason", "score"}.
static func judge_joint(ctx: Dictionary) -> Dictionary:
	if bool(ctx.get("threatened", false)):
		return {"accept": false, "reason": "My own walls are under threat", "score": -9.0}
	if float(ctx.get("ratio", 0.0)) <= 0.0:
		return {"accept": false, "reason": "I have no army to spare", "score": -9.0}
	if int(ctx.get("betrayed_me", 0)) > 0:
		return {"accept": false, "reason": "You broke your word before", "score": -9.0}
	var s: float = c("joint_ops", "base", -0.2)
	s += float(ctx.get("relation", 0)) / 100.0 * c("joint_ops", "w_relation", 1.5)
	s += minf(float(ctx.get("grudge", 0.0)), 4.0) * c("joint_ops", "w_grudge", 0.3)
	if bool(ctx.get("target_is_leader", false)):
		s += c("joint_ops", "w_leader", 0.6)
	if bool(ctx.get("target_near_victory", false)):
		s += c("joint_ops", "w_near_victory", 1.5)
	var ratio: float = float(ctx.get("ratio", 0.0))
	s += clampf(ratio - c("joint_ops", "ratio_ok", 0.5), -1.0, 1.0) * c("joint_ops", "w_strength", 0.8)
	s += float(ctx.get("trust_bonus", 0.0))
	if s >= 0.0:
		var why: String = "Together we break them"
		if bool(ctx.get("target_near_victory", false)):
			why = "They must not take the crown"
		elif float(ctx.get("grudge", 0.0)) >= 2.0:
			why = "I owe them a beating"
		return {"accept": true, "reason": why, "score": s}
	var no: String = "We have no quarrel with them"
	if float(ctx.get("relation", 0)) < 10.0:
		no = "I don't trust you enough yet"
	elif ratio < c("joint_ops", "ratio_ok", 0.5):
		no = "My army is too weak for that"
	return {"accept": false, "reason": no, "score": s}


## How `me` answers an ally's aid request. ctx: relation, threatened (an
## attack marches on me too), ratio (my home power / attacker power), gold,
## grain, betrayed_me, roll (0..1).
## Returns {"answer": "army" | "gold" | "refuse", "reason"}.
static func judge_aid(ctx: Dictionary) -> Dictionary:
	if int(ctx.get("betrayed_me", 0)) > 0:
		return {"answer": "refuse", "reason": "You broke your word before"}
	if bool(ctx.get("threatened", false)):
		return {"answer": "refuse", "reason": "I need every spear at home"}
	var rel: float = float(ctx.get("relation", 0)) / 100.0
	var s: float = c("aid", "base", 0.1) + rel * c("aid", "w_relation", 1.2) + (float(ctx.get("roll", 0.5)) - 0.5) * c("aid", "w_roll", 1.0)
	var ratio: float = float(ctx.get("ratio", 0.0))
	if s >= c("aid", "army_at", 0.3) and ratio >= c("aid", "army_ratio", 0.6):
		return {"answer": "army", "reason": "My soldiers march to your side"}
	if s >= c("aid", "gold_at", 0.0) and float(ctx.get("gold", 0)) >= c("aid", "gold", 40.0) * 2.0:
		return {"answer": "gold", "reason": "I can't spare soldiers, take this gold"}
	if s >= c("aid", "gold_at", 0.0) and float(ctx.get("grain", 0)) >= c("aid", "grain", 60.0) * 2.0:
		return {"answer": "grain", "reason": "I can't spare soldiers, take this grain"}
	if ratio < c("aid", "army_ratio", 0.6) and s >= c("aid", "army_at", 0.3):
		return {"answer": "refuse", "reason": "My army is too small to help"}
	return {"answer": "refuse", "reason": "This is not my fight"}


## Telemetry: one line per finished joint op (kept for the playtest harness).
var finished: Array[Dictionary] = []


func note_finished(o: Dictionary) -> void:
	var legs: Array = []
	for k: String in o["legs"]:
		var leg: Dictionary = o["legs"][k]
		legs.append({"owner": k, "size": int(leg.get("size", 0)), "power": float(leg.get("power", 0.0)),
			"arrived_at": float(leg.get("arrived_at", -1.0))})
	finished.append({"target": o["target"], "target_owner": o["target_owner"], "wall": int(o.get("wall", 0)),
		"def_power": float(o.get("def_power", 0.0)), "won": bool(o.get("won", false)), "siege_won": bool(o.get("siege_won", false)),
		"captured": bool(o.get("captured", false)), "sieges": int(o.get("sieges", 0)), "legs_together": int(o.get("legs_together", 0)),
		"spread": float(o.get("spread", -1.0)), "legs": legs, "mode": String(o.get("mode", "attack")),
		"raided": int(o.get("raided", 0))})


func note_aid(by: String, to: String, answer: String, clock: float) -> void:
	aid_log.append({"t": clock, "by": by, "to": to, "answer": answer})
	if aid_log.size() > 200:
		aid_log.pop_front()


## Crown honour for `owner`: +1 when it answered an ally's request inside the
## window, -1 when it ignored / refused one (net, -1..+1).
func honour(owner: String, clock: float) -> int:
	var window: float = c("aid", "honour_s", 600.0)
	var good: int = 0
	var bad: int = 0
	for e: Dictionary in aid_log:
		if String(e["by"]) != owner or clock - float(e["t"]) >= window:
			continue
		if String(e["answer"]) in ["army", "gold", "grain"]:
			good = 1
		elif String(e["answer"]) == "ignore":
			bad = 1
	return good - bad


func add_aid_request(from: String, to: String, town_id: String, attacker: int, clock: float) -> Dictionary:
	var r: Dictionary = {"id": next_id(), "from": from, "to": to, "town": town_id, "attacker": attacker,
		"expires": clock + c("aid", "deadline_s", 45.0)}
	aid_requests.append(r)
	return r


func aid_request(id: int) -> Dictionary:
	for r: Dictionary in aid_requests:
		if int(r["id"]) == id:
			return r
	return {}


func expire_aid(clock: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in aid_requests.duplicate():
		if clock >= float(r["expires"]):
			aid_requests.erase(r)
			out.append(r)
	return out

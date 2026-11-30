class_name Rivalry
extends RefCounted
## Issue #164 AI rivalry: grudges (who hurt whom), goodwill (who traded with
## whom), declared targets and temporary coalitions against the crown leader.
## Pure logic; tuning in data/events.json "rivalry".

## grudges[victim][culprit] -> float
var grudges: Dictionary = {}
## goodwill[a][b] -> float (symmetric)
var goodwill: Dictionary = {}
## owner -> declared target owner
var targets: Dictionary = {}
## Active coalition: {"against": owner, "members": Array[String], "until": float}
var coalition: Dictionary = {}
var _coalition_ready_at: float = 0.0
var _next_declare: float = 0.0
## Vengeance oaths already sworn: "victim>culprit" -> true (re-armed by decay).
var _sworn: Dictionary = {}


static func cfg() -> Dictionary:
	return WorldEvents.cfg().get("rivalry", {}) as Dictionary


static func _real(o: String) -> bool:
	return o != "" and o != "neutral" and o != "bandits"


func grudge(victim: String, culprit: String) -> float:
	return float((grudges.get(victim, {}) as Dictionary).get(culprit, 0.0))


func goodwill_of(a: String, b: String) -> float:
	return float((goodwill.get(a, {}) as Dictionary).get(b, 0.0))


## Adds a grudge of kind ("raid", "tile", "battle", "capture"). Returns a
## vengeance line when the grudge crosses the oath threshold, else "".
func hurt(victim: String, culprit: String, kind: String, place: String = "") -> String:
	if not _real(victim) or not _real(culprit) or victim == culprit:
		return ""
	var add: float = float((cfg().get("grudge", {}) as Dictionary).get(kind, 1.0))
	var row: Dictionary = grudges.get(victim, {})
	var before: float = float(row.get(culprit, 0.0))
	row[culprit] = before + add
	grudges[victim] = row
	var key: String = "%s>%s" % [victim, culprit]
	if before + add >= float(cfg().get("vengeance_at", 4.0)) and not _sworn.has(key):
		_sworn[key] = true
		return "swear"
	return ""


## Issue #173: adds a grudge of `amount` (betrayals, defaulted tribute).
func hurt_by(victim: String, culprit: String, amount: float) -> void:
	if not _real(victim) or not _real(culprit) or victim == culprit:
		return
	var row: Dictionary = grudges.get(victim, {})
	row[culprit] = float(row.get(culprit, 0.0)) + amount
	grudges[victim] = row


func traded(a: String, b: String) -> void:
	if not _real(a) or not _real(b) or a == b:
		return
	var add: float = float(cfg().get("goodwill_per_trade", 0.5))
	for pair: Array in [[a, b], [b, a]]:
		var row: Dictionary = goodwill.get(pair[0], {})
		row[pair[1]] = float(row.get(pair[1], 0.0)) + add
		goodwill[pair[0]] = row


func decay(dt: float) -> void:
	var d: float = float(cfg().get("decay_per_min", 0.05)) * dt / 60.0
	for v: String in grudges:
		var row: Dictionary = grudges[v]
		for c: String in row:
			row[c] = maxf(float(row[c]) - d, 0.0)
			if float(row[c]) < float(cfg().get("vengeance_at", 4.0)) * 0.5:
				_sworn.erase("%s>%s" % [v, c])


## Who `owner` most wants to hit among `rivals` ("" when nobody stands out).
## The coalition target wins for members.
func pick_target(owner: String, rivals: Array[String]) -> String:
	if is_member(owner):
		return String(coalition["against"])
	var best: String = ""
	var best_v: float = 0.5
	for r: String in rivals:
		if r == owner:
			continue
		var v: float = grudge(owner, r) - goodwill_of(owner, r) * 0.5
		if v > best_v:
			best = r
			best_v = v
	return best


func is_member(owner: String) -> bool:
	return not coalition.is_empty() and (coalition.get("members", []) as Array).has(owner)


## Multiplier an AI applies to a target's attack score (>= 1 for its
## declared target or the coalition target, < 1 for good trade partners).
func target_bias(owner: String, target_owner: String) -> float:
	var m: float = 1.0
	if String(targets.get(owner, "")) == target_owner:
		m += float(cfg().get("target_bias", 0.6))
	if is_member(owner) and String(coalition.get("against", "")) == target_owner:
		m += float(cfg().get("coalition_bias", 1.0))
	if is_member(owner) and is_member(target_owner):
		m *= 0.3
	m /= 1.0 + goodwill_of(owner, target_owner) * 0.2
	return m


## Coalition step: forms one against `leader` when they reach `danger`
## crowns, ends it when it times out or the leader drops back. Returns
## "formed" / "ended" / "".
func update_coalition(clock: float, leader: String, leader_crowns: int, danger: int, ai_owners: Array[String]) -> String:
	if not coalition.is_empty():
		# Issue #195: a coalition against a wonder builder lasts its full term.
		if String(coalition.get("reason", "")) == "wonder":
			if clock < float(coalition["until"]):
				return ""
			coalition = {}
			_coalition_ready_at = clock + float(cfg().get("coalition_cooldown_s", 300))
			return "ended"
		if clock >= float(coalition["until"]) or String(coalition["against"]) != leader or leader_crowns < danger - 1:
			coalition = {}
			_coalition_ready_at = clock + float(cfg().get("coalition_cooldown_s", 300))
			return "ended"
		return ""
	if leader == "" or leader_crowns < danger or clock < _coalition_ready_at:
		return ""
	var members: Array[String] = []
	for o: String in ai_owners:
		if o != leader:
			members.append(o)
	if members.size() < 1:
		return ""
	coalition = {"against": leader, "members": members, "until": clock + float(cfg().get("coalition_s", 240))}
	return "formed"


## Re-declares every AI's target on its timer. Returns [{"owner", "target"}]
## for new declarations.
func declare(clock: float, ai_owners: Array[String], rivals: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if clock < _next_declare:
		return out
	_next_declare = clock + float(cfg().get("declare_every_s", 120))
	for o: String in ai_owners:
		var t: String = pick_target(o, rivals)
		if t != "" and String(targets.get(o, "")) != t:
			out.append({"owner": o, "target": t})
		if t == "":
			targets.erase(o)
		else:
			targets[o] = t
	return out

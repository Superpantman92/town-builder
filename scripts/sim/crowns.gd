class_name Crowns
extends RefCounted
## Issue #164 Crown victory. Crowns are scored from what a lord holds now
## (towns, forts, Town Hall levels), from battle wins and from one-time
## "wonders-lite" milestones (first lord to reach one keeps its crown).
## Tuning: data/victory.json. Pure logic: Game feeds it towns and counts.

const PATH := "res://data/victory.json"

static var _cfg: Dictionary = {}

## Battle wins per owner this match.
var battle_wins: Dictionary = {}
## Raids launched into enemy outskirts per owner this match.
var raid_wins: Dictionary = {}
## milestone id -> owner who claimed it first.
var milestones: Dictionary = {}
## Last scored crowns per owner.
var current: Dictionary = {}
## [{"t": float, "crowns": {owner: int}}] samples for the end screen chart.
var history: Array[Dictionary] = []
## Issue #173: owner -> crowns lost to "Oathbreaker" betrayals (set by Game).
var penalties: Dictionary = {}
## Issue #195: owner -> late-game crowns (wonders, titles, invasions, succession), set by Game.
var late: Dictionary = {}
var _next_sample: float = 0.0
## Round 9: owner -> step at which it reached its current count. Ties go to
## whoever got there first (the fixed lord order handed the Warlord's ties
## to the player and the Baron).
var reached: Dictionary = {}
var _step: int = 0


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Defs.load_json(PATH)
	return _cfg


static func target() -> int:
	return int(cfg().get("crown_target", 12))


static func danger_at() -> int:
	return target() - int(cfg().get("danger_margin", 2))


## Time limit choices in minutes (0 = unlimited).
static func time_limits() -> Array[int]:
	var out: Array[int] = []
	for v: Variant in (cfg().get("time_limits_min", [30, 45, 60, 0]) as Array):
		out.append(int(v))
	return out


func note_battle(winner: String) -> void:
	if winner == "" or winner == "neutral" or winner == "bandits":
		return
	battle_wins[winner] = int(battle_wins.get(winner, 0)) + 1


func note_raid(raider: String) -> void:
	if raider == "" or raider == "neutral" or raider == "bandits":
		return
	raid_wins[raider] = int(raid_wins.get(raider, 0)) + 1


## Crowns for `owner` from `sites` (towns and forts), battle and raid wins
## and the milestones it claimed.
func score(owner: String, sites: Array[Town]) -> int:
	var src: Dictionary = cfg().get("sources", {})
	var n: int = 0
	for s: Town in sites:
		if s.owner != owner:
			continue
		if s.is_fort:
			n += int(src.get("fort", 1))
			continue
		n += int(src.get("town", 2))
		for lv: Variant in (src.get("town_hall_levels", []) as Array):
			if s.level("town_hall") >= int(lv):
				n += 1
	var per: int = maxi(int(src.get("battles_per_crown", 4)), 1)
	n += mini(int(battle_wins.get(owner, 0)) / per, int(src.get("battle_crowns_max", 3)))
	var rper: int = maxi(int(src.get("raids_per_crown", 3)), 1)
	n += mini(int(raid_wins.get(owner, 0)) / rper, int(src.get("raid_crowns_max", 2)))
	for m: Dictionary in (cfg().get("milestones", []) as Array):
		if String(milestones.get(String(m["id"]), "")) == owner:
			n += int(m.get("crowns", 1))
	n += int(late.get(owner, 0))
	return maxi(n - int(penalties.get(owner, 0)), 0)


## Claims milestones nobody holds yet. Returns [{"owner", "id", "name"}] for
## the ones claimed now. `units_of` maps owner -> total unit count.
func claim_milestones(owners: Array[String], sites: Array[Town], units_of: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in (cfg().get("milestones", []) as Array):
		var id: String = String(m["id"])
		if milestones.has(id):
			continue
		for o: String in owners:
			if _meets(m, o, sites, units_of):
				milestones[id] = o
				out.append({"owner": o, "id": id, "name": String(m.get("name", id))})
				break
	return out


static func _meets(m: Dictionary, owner: String, sites: Array[Town], units_of: Dictionary) -> bool:
	match String(m.get("kind", "")):
		"building":
			for s: Town in sites:
				if s.owner == owner and not s.is_fort and s.level(String(m["building"])) >= int(m["level"]):
					return true
		"gold":
			var g: int = 0
			for s: Town in sites:
				if s.owner == owner and not s.is_fort:
					g += Treasury.gold(s)
			return g >= int(m["amount"])
		"army":
			return int(units_of.get(owner, 0)) >= int(m["units"])
	return false


## Rescores every owner. Returns [{"owner", "from", "to"}] for changes.
func rescore(owners: Array[String], sites: Array[Town]) -> Array[Dictionary]:
	var changes: Array[Dictionary] = []
	for o: String in owners:
		var now: int = score(o, sites)
		var before: int = int(current.get(o, now))
		if current.has(o) and now != before:
			changes.append({"owner": o, "from": before, "to": now})
			_step += 1
			reached[o] = _step
		current[o] = now
	return changes


func sample(clock: float, force: bool = false) -> void:
	if not force and clock < _next_sample:
		return
	history.append({"t": clock, "crowns": current.duplicate()})
	_next_sample = clock + float(cfg().get("sample_every_s", 30))


## Owner with the most crowns ("" when nobody); ties go to whoever reached
## that count first, then by `order`.
func leader(order: Array[String]) -> String:
	var best: String = ""
	var best_n: int = -1
	for o: String in order:
		var n: int = int(current.get(o, 0))
		if n > best_n or (n == best_n and int(reached.get(o, 0)) < int(reached.get(best, 0))):
			best = o
			best_n = n
	return best


## Winner when someone has reached the crown target, else "".
func target_winner(order: Array[String]) -> String:
	var lead: String = leader(order)
	return lead if lead != "" and int(current.get(lead, 0)) >= target() else ""

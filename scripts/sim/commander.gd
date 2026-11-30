class_name Commander
extends RefCounted
## Combat v3 (issue #161): a named army commander with 1-3 traits, XP and a
## level (max 5). Pure logic; tuning in data/commanders.json (Defs.commanders).
## `Game.commanders` holds every commander (alive, wounded or fallen); an army
## points at its commander through `Army.commander`.

enum Status { READY, WOUNDED, DEAD }
const STATUS_NAMES: Array[String] = ["Ready", "Wounded", "Fallen"]

var id: int = 0
var owner: String = ""
## Home town (hired / freed there).
var town_id: String = ""
var name: String = ""
var traits: Array[String] = []
var level: int = 1
var xp: float = 0.0
var status: Status = Status.READY
## Seconds of game time left before a wounded commander is fit again.
var wounded_left: float = 0.0
## Army led now (-1 when in reserve).
var army_id: int = -1
var battles: int = 0
var victories: int = 0
var kills: int = 0
## Where and how this commander fell ("" while alive).
var fate: String = ""
## Issue #214: epithet earned from deeds ("the Unbroken"), "" until named.
var epithet: String = ""
## A trait pick is owed (reached trait_level; the AI / auto pick resolves it).
var trait_pick_pending: bool = false


static func cfg() -> Dictionary:
	return Defs.commanders


static func trait_def(trait_id: String) -> Dictionary:
	return cfg().get("traits", {}).get(trait_id, {})


static func trait_name(trait_id: String) -> String:
	return String(trait_def(trait_id).get("name", trait_id.capitalize()))


static func valid_trait(trait_id: String) -> bool:
	return cfg().get("traits", {}).has(trait_id)


## Generates a commander with a name and 1-2 starting traits from `rng`.
static func generate(p_id: int, p_owner: String, p_town: String, rng: RandomNumberGenerator, taken_names: Dictionary = {}) -> Commander:
	var c := Commander.new()
	c.id = p_id
	c.owner = p_owner
	c.town_id = p_town
	c.name = random_name(rng, taken_names)
	var pool: Array = cfg().get("starting_traits", []).duplicate()
	if pool.is_empty():
		pool = (cfg().get("traits", {}) as Dictionary).keys()
	var first: String = String(pool[rng.randi() % pool.size()])
	c.traits.append(first)
	if rng.randf() < float(cfg().get("second_trait_chance", 0.35)):
		pool.erase(first)
		# Reckless and Shieldbearer pull opposite ways; never both from the start.
		if first == "reckless":
			pool.erase("shieldbearer")
		elif first == "shieldbearer":
			pool.erase("reckless")
		if not pool.is_empty():
			c.traits.append(String(pool[rng.randi() % pool.size()]))
	return c


## "Sir Aldric" or "Dame Isolde" (titles match the name set), with an
## epithet ("the Bold") when the plain name is taken.
static func random_name(rng: RandomNumberGenerator, taken: Dictionary = {}) -> String:
	var n: Dictionary = cfg().get("names", {})
	var sets: Array = n.get("sets", [{"titles": ["Sir"], "first": ["Aldric"]}])
	var any_titles: Array = n.get("any_titles", [])
	var epithets: Array = n.get("epithets", [])
	var last: String = "Sir Aldric"
	for attempt: int in 12:
		var ns: Dictionary = sets[rng.randi() % sets.size()]
		var titles: Array = (ns.get("titles", ["Sir"]) as Array) + any_titles
		var firsts: Array = ns.get("first", ["Aldric"])
		var nm: String = "%s %s" % [titles[rng.randi() % titles.size()], firsts[rng.randi() % firsts.size()]]
		if attempt >= 4 and not epithets.is_empty():
			nm += " " + String(epithets[rng.randi() % epithets.size()])
		if not taken.has(nm):
			return nm
		last = nm
	return "%s %d" % [last, rng.randi() % 100]


func has_trait(trait_id: String) -> bool:
	return traits.has(trait_id)


func is_ready() -> bool:
	return status == Status.READY


func is_alive() -> bool:
	return status != Status.DEAD


## Product (x keys) or sum (morale_threshold) of a trait effect over all traits.
func effect(key: String, fallback: float = 1.0) -> float:
	var additive: bool = key == "morale_threshold" or key == "cascade_resist"
	var v: float = 0.0 if additive else 1.0
	var found: bool = false
	for t: String in traits:
		var d: Dictionary = trait_def(t)
		if d.has(key):
			found = true
			v = v + float(d[key]) if additive else v * float(d[key])
	if not found:
		return fallback
	return v


## Damage x from the commander's level (+level_dealt per level above 1).
func level_dealt() -> float:
	return 1.0 + float(cfg().get("level_dealt", 0.02)) * float(level - 1)


## Everything the BattleSim needs: {"traits", "level", "dealt", ...}.
func battle_mods() -> Dictionary:
	return {
		"traits": traits.duplicate(), "level": level, "name": name,
		"dealt": effect("dealt") * level_dealt(), "hp": effect("hp"),
		"shield_wall_taken": effect("shield_wall_taken"),
		"ranged_range": effect("ranged_range"), "ranged_accuracy": effect("ranged_accuracy"),
		"volley_damage": effect("volley_damage"), "structure_damage": effect("structure_damage"),
		"aggressive_dealt": effect("aggressive_dealt"), "aggressive_taken": effect("aggressive_taken"),
		"cascade_resist": clampf(effect("cascade_resist", 0.0), 0.0, 0.9),
		"morale_threshold": effect("morale_threshold", 0.0),
	}


static func xp_for_level(lv: int) -> float:
	var table: Array = cfg().get("xp_levels", [0])
	return float(table[clampi(lv - 1, 0, table.size() - 1)])


static func max_level() -> int:
	return int(cfg().get("max_level", 5))


## XP for one battle: base, a win bonus and kills (capped), x Drillmaster.
func battle_xp(won: bool, enemy_killed: int) -> float:
	var c: Dictionary = cfg()
	var gain: float = float(c.get("xp_battle", 20))
	if won:
		gain += float(c.get("xp_win", 25))
	gain += minf(float(enemy_killed) * float(c.get("xp_per_kill", 1.5)), float(c.get("xp_kill_cap", 40)))
	return gain * effect("xp_mult")


## Adds XP and levels up; returns the levels gained. Reaching trait_level
## owes a trait pick (`trait_pick_pending`).
func add_xp(amount: float) -> int:
	if not is_alive():
		return 0
	xp += maxf(amount, 0.0)
	var gained: int = 0
	while level < max_level() and xp >= xp_for_level(level + 1):
		level += 1
		gained += 1
		if level == int(cfg().get("trait_level", 3)):
			trait_pick_pending = true
	return gained


## Traits a commander may still learn (offered at the trait level).
func trait_options() -> Array[String]:
	var out: Array[String] = []
	for t: String in (cfg().get("traits", {}) as Dictionary):
		if traits.has(t):
			continue
		if (t == "reckless" and traits.has("shieldbearer")) or (t == "shieldbearer" and traits.has("reckless")):
			continue
		out.append(t)
	return out


## Learns the owed trait. False when no pick is owed or the trait is not on offer.
func pick_trait(trait_id: String) -> bool:
	if not trait_pick_pending or not trait_options().has(trait_id):
		return false
	traits.append(trait_id)
	trait_pick_pending = false
	return true


## Resolves an owed pick with the first offered trait in data order that suits
## the army (AI and auto-pick). Returns the trait or "".
func auto_pick(rng: RandomNumberGenerator = null) -> String:
	var opts: Array[String] = trait_options()
	if not trait_pick_pending or opts.is_empty():
		return ""
	var t: String = opts[rng.randi() % opts.size()] if rng != null else opts[0]
	pick_trait(t)
	return t


func wound(seconds: float = -1.0) -> void:
	if not is_alive():
		return
	status = Status.WOUNDED
	wounded_left = seconds if seconds >= 0.0 else float(cfg().get("wound_time", 180.0))


func kill(where: String) -> void:
	status = Status.DEAD
	wounded_left = 0.0
	fate = "%s fell at %s" % [hero_name(), where]


## Issue #214: "Edric the Unbroken" once named, else "Edric".
func hero_name() -> String:
	return "%s %s" % [name, epithet] if epithet != "" else name


## Ticks the wound timer. True on the step the commander is fit again.
func heal(dt: float) -> bool:
	if status != Status.WOUNDED:
		return false
	wounded_left -= dt
	if wounded_left <= 0.0:
		wounded_left = 0.0
		status = Status.READY
		return true
	return false


func traits_text() -> String:
	var names: PackedStringArray = []
	for t: String in traits:
		names.append(trait_name(t))
	return ", ".join(names)


## "Sir Aldric · L2 · Iron Will, Hawkeye" (+ "wounded 1:20" / "fallen").
func summary() -> String:
	var s: String = "%s · L%d · %s" % [hero_name(), level, traits_text()]
	match status:
		Status.WOUNDED:
			s += " · wounded"
		Status.DEAD:
			s += " · fallen"
	return s


## Initials for the portrait badge ("SA" for Sir Aldric).
func initials() -> String:
	var parts: PackedStringArray = name.split(" ", false)
	if parts.size() >= 2:
		return (parts[0].substr(0, 1) + parts[1].substr(0, 1)).to_upper()
	return name.substr(0, 2).to_upper()


# --- Veterancy (per army) ------------------------------------------------

static func vet_cfg() -> Dictionary:
	return cfg().get("veterancy", {})


## Rank index 0..3 (Green, Seasoned, Veteran, Elite) for veterancy points.
static func vet_rank(points: float) -> int:
	var th: Array = vet_cfg().get("thresholds", [0.0])
	var r: int = 0
	for i: int in th.size():
		if points >= float(th[i]):
			r = i
	return r


static func vet_rank_name(points: float) -> String:
	var ranks: Array = vet_cfg().get("ranks", ["Green"])
	return String(ranks[clampi(vet_rank(points), 0, ranks.size() - 1)])


## Damage and hp bonus share for veterancy points (0.05 = +5%).
static func vet_bonus(points: float) -> float:
	var b: Array = vet_cfg().get("bonus", [0.0])
	return float(b[clampi(vet_rank(points), 0, b.size() - 1)])


## Headcount-weighted veterancy of two groups (merges, recruits joining).
static func vet_merge(points_a: float, n_a: int, points_b: float, n_b: int) -> float:
	var n: int = maxi(n_a, 0) + maxi(n_b, 0)
	if n <= 0:
		return 0.0
	return (points_a * float(maxi(n_a, 0)) + points_b * float(maxi(n_b, 0))) / float(n)


## Veterancy points after a battle (won or survived), capped at "max".
static func vet_after_battle(points: float, won: bool, killed: int, xp_mult: float = 1.0) -> float:
	var v: Dictionary = vet_cfg()
	if killed < int(v.get("min_kills", 1)):
		return points
	var gain: float = float(v.get("win" if won else "loss", 0.0)) * xp_mult
	return minf(points + gain, float(v.get("max", 6.0)))


## Chevron marks for the rank: "" (Green) to "^^^" (Elite); the bundled
## fonts carry no chevron glyph.
static func chevrons(points: float) -> String:
	return "^".repeat(vet_rank(points))


# --- Morale config ---------------------------------------------------------

static func morale(key: String, fallback: float = 0.0) -> float:
	return float(cfg().get("morale", {}).get(key, fallback))


static func morale_enabled() -> bool:
	return bool(cfg().get("morale", {}).get("enabled", true))

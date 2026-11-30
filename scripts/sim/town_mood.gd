class_name TownMood
extends RefCounted
## Issue #209: town mood, edicts and realm reputation (pure bookkeeping).
##
## Each town has a mood (0-100) that drifts toward a target built from food,
## taxes, crowding, recent defeats, burned fields, plague / famine, edicts and
## its lord's reputation. High mood lifts production and recruit speed; low
## mood slows them, then the town strikes and finally revolts.
##
## Edicts are realm-wide policies of a lord (at most rules.max_active at once)
## with costs, trade-offs and cooldowns. Reputation is a realm-wide
## Just (+100) <-> Tyrant (-100) axis per lord, moved by edicts and deeds.
##
## Game (scripts/sim/game_state.gd, "Issue #209" section) feeds the per-town
## context, pays costs and applies the effects. Tuning: data/edicts.json,
## GDD section 41.

const PATH := "res://data/edicts.json"

static var _cfg: Dictionary = {}

## town id -> mood 0..100.
var moods: Dictionary = {}
## town id -> [{"key", "label", "value"}] factors of the last target, biggest first.
var factors: Dictionary = {}
## town id -> {"state": "" / "strike", "low_s": seconds below strike_at, "revolt_s"}.
var unrest: Dictionary = {}
## owner -> {edict id: clock enacted}.
var active: Dictionary = {}
## "owner|edict" -> clock when the edict may be toggled again.
var cooldowns: Dictionary = {}
## owner -> reputation -100..100.
var reputation: Dictionary = {}
## owner -> [clock of each recent defeat].
var defeats: Dictionary = {}
## owner -> clock of the next AI edict think.
var next_think: Dictionary = {}
## Harness counters: strikes, revolts, enacted (owner -> n), by_edict (id -> n),
## mood_buckets ("0-25" / "25-50" / "50-75" / "75-100" -> samples).
var stats: Dictionary = {}
var _sample_acc: float = 0.0


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Defs.load_json(PATH)
	return _cfg


static func rule(section: String, key: String, fallback: Variant = 0.0) -> Variant:
	return (cfg().get(section, {}) as Dictionary).get(key, fallback)


static func num(section: String, key: String, fallback: float = 0.0) -> float:
	return float(rule(section, key, fallback))


static func edict_ids() -> Array[String]:
	var out: Array[String] = []
	for k: String in (cfg().get("edicts", {}) as Dictionary):
		out.append(k)
	return out


static func edict_def(id: String) -> Dictionary:
	return (cfg().get("edicts", {}) as Dictionary).get(id, {})


func reset(_seed_value: int = 0) -> void:
	moods.clear()
	factors.clear()
	unrest.clear()
	active.clear()
	cooldowns.clear()
	reputation.clear()
	defeats.clear()
	next_think.clear()
	stats = {"strikes": 0, "revolts": 0, "enacted": {}, "by_edict": {},
		"mood_buckets": {"0-25": 0, "25-50": 0, "50-75": 0, "75-100": 0}}
	_sample_acc = 0.0


# --- Mood -------------------------------------------------------------------

func mood(town_id: String) -> float:
	return float(moods.get(town_id, num("mood", "start", 60.0)))


func set_mood(town_id: String, v: float) -> void:
	moods[town_id] = clampf(v, 0.0, 100.0)


## "content" (>= high_at), "uneasy" (< low_at), "strike" or "" (steady).
func band(town_id: String) -> String:
	if String((unrest.get(town_id, {}) as Dictionary).get("state", "")) == "strike":
		return "strike"
	var m: float = mood(town_id)
	if m >= num("mood", "high_at", 70.0):
		return "content"
	if m < num("mood", "low_at", 35.0):
		return "uneasy"
	return ""


func striking(town_id: String) -> bool:
	return band(town_id) == "strike"


## The 3 factors that weigh most on the town's mood, biggest first.
func top_reasons(town_id: String, n: int = 3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f: Dictionary in (factors.get(town_id, []) as Array):
		if out.size() >= n:
			break
		out.append(f)
	return out


## Mood target from the town context. `ctx` keys (all optional):
## fed (bool), hungry (bool), market (int level), taxes (gold/min),
## crowd (population share of max), burned (int), plague, famine,
## crisis_home (bools). Returns [target, factors sorted by |value|].
func target(owner: String, ctx: Dictionary, clock: float) -> Array:
	var m: Dictionary = cfg().get("mood", {})
	var fs: Array[Dictionary] = []
	if bool(ctx.get("hungry", false)):
		fs.append(_f("food", "Hunger", float(m.get("hungry", -25.0))))
	elif bool(ctx.get("fed", true)):
		fs.append(_f("food", "Well fed", float(m.get("fed", 6.0))))
	if int(ctx.get("market", 0)) >= int(m.get("market_fare_level", 1)) and not bool(ctx.get("hungry", false)):
		fs.append(_f("variety", "Market fare", float(m.get("market_fare", 8.0))))
	var tax: float = float(ctx.get("taxes", 0.0))
	if tax > 0.0:
		fs.append(_f("taxes", "Taxes", float(m.get("tax_per_gold", -4.0)) * tax))
	if float(ctx.get("crowd", 0.0)) >= float(m.get("crowded_share", 0.8)):
		fs.append(_f("crowded", "Crowded housing", float(m.get("crowded", -10.0))))
	var d: int = recent_defeats(owner, clock)
	if d > 0:
		fs.append(_f("defeats", "War losses", maxf(float(m.get("defeat", -6.0)) * d, float(m.get("defeat_max", -24.0)))))
	var burned: int = int(ctx.get("burned", 0))
	if burned > 0:
		fs.append(_f("burned", "Burned fields", maxf(float(m.get("burned_plot", -3.0)) * burned, float(m.get("burned_max", -15.0)))))
	if bool(ctx.get("plague", false)):
		fs.append(_f("plague", "Plague", float(m.get("plague", -15.0))))
	if bool(ctx.get("famine", false)):
		fs.append(_f("famine", "Famine", float(m.get("famine", -12.0))))
	if bool(ctx.get("crisis_home", false)):
		fs.append(_f("crisis", "Crisis", float(m.get("crisis_home", -10.0))))
	match standing(owner):
		"just":
			fs.append(_f("reputation", "Just ruler", float(m.get("just", 6.0))))
		"tyrant":
			fs.append(_f("reputation", "Tyrant", float(m.get("tyrant", -6.0))))
	for e: String in active_of(owner):
		var em: float = float(edict_def(e).get("mood", 0.0))
		if em != 0.0:
			fs.append(_f("edict:" + e, String(edict_def(e).get("name", e)), em))
	var tgt: float = float(m.get("base", 55.0))
	for f: Dictionary in fs:
		tgt += float(f["value"])
	fs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(float(a["value"])) > absf(float(b["value"])))
	return [clampf(tgt, 0.0, 100.0), fs]


static func _f(key: String, label: String, value: float) -> Dictionary:
	return {"key": key, "label": label, "value": value}


## Moves the town's mood toward its target and runs unrest. Returns "" or an
## event: "strike", "calm" or "revolt".
func step_town(town_id: String, owner: String, ctx: Dictionary, dt: float, clock: float) -> String:
	var tf: Array = target(owner, ctx, clock)
	var tgt: float = float(tf[0])
	factors[town_id] = tf[1]
	var rate: float = num("mood", "drift_per_min", 6.0) * dt / 60.0
	if has_flag(owner, "no_unrest"):
		rate *= edict_value(owner, "drift_mult", 1.0, true)
	var cur: float = mood(town_id)
	if cur < tgt:
		cur = minf(tgt, cur + rate)
	else:
		cur = maxf(tgt, cur - rate)
	moods[town_id] = cur
	return _step_unrest(town_id, owner, dt)


func _step_unrest(town_id: String, owner: String, dt: float) -> String:
	var u: Dictionary = unrest.get(town_id, {"state": "", "low_s": 0.0, "revolt_s": 0.0})
	unrest[town_id] = u
	var cur: float = mood(town_id)
	if has_flag(owner, "no_unrest"):
		var was: bool = String(u["state"]) == "strike"
		u["state"] = ""
		u["low_s"] = 0.0
		u["revolt_s"] = 0.0
		return "calm" if was else ""
	if String(u["state"]) == "strike":
		if cur >= num("unrest", "calm_at", 35.0):
			u["state"] = ""
			u["low_s"] = 0.0
			u["revolt_s"] = 0.0
			return "calm"
		if cur < num("unrest", "revolt_at", 15.0):
			u["revolt_s"] = float(u["revolt_s"]) + dt
			if float(u["revolt_s"]) >= num("unrest", "revolt_after_s", 120.0):
				u["state"] = ""
				u["low_s"] = 0.0
				u["revolt_s"] = 0.0
				moods[town_id] = num("unrest", "after_revolt_mood", 45.0)
				stats["revolts"] = int(stats.get("revolts", 0)) + 1
				return "revolt"
		else:
			u["revolt_s"] = maxf(0.0, float(u["revolt_s"]) - dt)
		return ""
	if cur < num("unrest", "strike_at", 25.0):
		u["low_s"] = float(u["low_s"]) + dt
		if float(u["low_s"]) >= num("unrest", "strike_after_s", 60.0):
			u["state"] = "strike"
			u["revolt_s"] = 0.0
			stats["strikes"] = int(stats.get("strikes", 0)) + 1
			return "strike"
	else:
		u["low_s"] = 0.0
	return ""


## Production multiplier for resource `res` in a town: mood band, strikes and
## the owner's edicts.
func production_mult(town_id: String, owner: String, res: String) -> float:
	var m: float = 1.0
	match band(town_id):
		"content":
			m += num("mood", "high_production", 0.1)
		"uneasy":
			m += num("mood", "low_production", -0.1)
		"strike":
			m *= num("unrest", "strike_production", 0.6)
	var add: float = 0.0
	for e: String in active_of(owner):
		var mult: Dictionary = edict_def(e).get("mult", {})
		add += float(mult.get("all", 0.0)) + float(mult.get(res, 0.0))
	return maxf(0.0, m * (1.0 + add))


## Recruit speed multiplier (1.0 = normal).
func train_mult(town_id: String, owner: String) -> float:
	var m: float = 1.0
	match band(town_id):
		"content":
			m += num("mood", "high_train", 0.15)
		"uneasy", "strike":
			m += num("mood", "low_train", -0.1)
	return maxf(0.1, m * (1.0 + edict_value(owner, "train")))


func forget_town(town_id: String) -> void:
	unrest.erase(town_id)


## Mood histogram sample (harness); called every `every_s`.
func sample(town_ids: Array[String], dt: float, every_s: float = 30.0) -> void:
	_sample_acc += dt
	if _sample_acc < every_s:
		return
	_sample_acc = 0.0
	var b: Dictionary = stats.get("mood_buckets", {})
	for id: String in town_ids:
		var m: float = mood(id)
		var key: String = "0-25" if m < 25.0 else ("25-50" if m < 50.0 else ("50-75" if m < 75.0 else "75-100"))
		b[key] = int(b.get(key, 0)) + 1
	stats["mood_buckets"] = b


# --- Defeats ----------------------------------------------------------------

func note_defeat(owner: String, clock: float) -> void:
	var a: Array = defeats.get(owner, [])
	a.append(clock)
	defeats[owner] = a


func recent_defeats(owner: String, clock: float) -> int:
	var a: Array = defeats.get(owner, [])
	var keep: float = num("mood", "defeat_decay_s", 240.0)
	var out: Array = []
	for t: Variant in a:
		if clock - float(t) < keep:
			out.append(t)
	if out.size() != a.size():
		defeats[owner] = out
	return out.size()


# --- Edicts -----------------------------------------------------------------

func active_of(owner: String) -> Array[String]:
	var out: Array[String] = []
	for e: String in (active.get(owner, {}) as Dictionary):
		out.append(e)
	return out


func is_active(owner: String, edict: String) -> bool:
	return (active.get(owner, {}) as Dictionary).has(edict)


## Sum of the numeric `key` over the owner's active edicts (or the product
## when `product` is set, for multipliers like drift_mult).
func edict_value(owner: String, key: String, fallback: float = 0.0, product: bool = false) -> float:
	var v: float = 1.0 if product else 0.0
	var any: bool = false
	for e: String in active_of(owner):
		var d: Dictionary = edict_def(e)
		if not d.has(key):
			continue
		any = true
		if product:
			v *= float(d[key])
		else:
			v += float(d[key])
	return v if any else fallback


func has_flag(owner: String, key: String) -> bool:
	for e: String in active_of(owner):
		if bool(edict_def(e).get(key, false)):
			return true
	return false


func cooldown_left(owner: String, edict: String, clock: float) -> float:
	return maxf(0.0, float(cooldowns.get(owner + "|" + edict, 0.0)) - clock)


## "" when `owner` may toggle `edict` now. `afford` is the reason the cost
## cannot be paid ("" when it can).
func block_reason(owner: String, edict: String, clock: float, afford: String = "") -> String:
	var d: Dictionary = edict_def(edict)
	if d.is_empty():
		return "Unknown edict"
	if is_active(owner, edict):
		var since: float = float((active[owner] as Dictionary)[edict])
		var min_s: float = num("rules", "min_active_s", 60.0)
		if d.has("duration_s"):
			return "Runs until it ends"
		if clock - since < min_s:
			return "In force: revoke in %ds" % ceili(min_s - (clock - since))
		return ""
	var cd: float = cooldown_left(owner, edict, clock)
	if cd > 0.0:
		return "Cooldown %ds" % ceili(cd)
	if active_of(owner).size() >= int(num("rules", "max_active", 3)):
		return "At most %d edicts at once" % int(num("rules", "max_active", 3))
	return afford


func enact(owner: String, edict: String, clock: float) -> void:
	var a: Dictionary = active.get(owner, {})
	a[edict] = clock
	active[owner] = a
	var d: Dictionary = edict_def(edict)
	cooldowns[owner + "|" + edict] = clock + float(d.get("cooldown_s", 180.0))
	add_rep(owner, float(d.get("rep_once", 0.0)))
	var en: Dictionary = stats.get("enacted", {})
	en[owner] = int(en.get(owner, 0)) + 1
	stats["enacted"] = en
	var be: Dictionary = stats.get("by_edict", {})
	be[edict] = int(be.get(edict, 0)) + 1
	stats["by_edict"] = be


func revoke(owner: String, edict: String, clock: float) -> void:
	var a: Dictionary = active.get(owner, {})
	a.erase(edict)
	active[owner] = a
	var d: Dictionary = edict_def(edict)
	cooldowns[owner + "|" + edict] = maxf(float(cooldowns.get(owner + "|" + edict, 0.0)),
		clock + float(d.get("cooldown_s", 180.0)) * 0.5)


## Ends timed edicts (Festival). Returns [[owner, edict]] that ended.
func expire(clock: float) -> Array:
	var out: Array = []
	for o: String in active:
		for e: String in (active[o] as Dictionary).keys():
			var d: Dictionary = edict_def(e)
			if d.has("duration_s") and clock - float(active[o][e]) >= float(d["duration_s"]):
				(active[o] as Dictionary).erase(e)
				out.append([o, e])
	return out


# --- Reputation -------------------------------------------------------------

func rep(owner: String) -> float:
	return float(reputation.get(owner, num("reputation", "start", 0.0)))


func add_rep(owner: String, delta: float) -> void:
	if delta == 0.0 or owner == "" or owner == "neutral" or owner == "bandits":
		return
	reputation[owner] = clampf(rep(owner) + delta, -100.0, 100.0)


## "just", "tyrant" or "".
func standing(owner: String) -> String:
	var r: float = rep(owner)
	if r >= num("reputation", "just_at", 40.0):
		return "just"
	if r <= num("reputation", "tyrant_at", -40.0):
		return "tyrant"
	return ""


static func standing_name(r: float) -> String:
	if r >= num("reputation", "just_at", 40.0):
		return "Just"
	if r <= num("reputation", "tyrant_at", -40.0):
		return "Tyrant"
	if r >= 10.0:
		return "Fair"
	if r <= -10.0:
		return "Harsh"
	return "Unknown"


## Per-minute reputation drift from edicts plus a slow pull toward 0.
func step_rep(owners: Array[String], dt: float) -> void:
	for o: String in owners:
		var per_min: float = edict_value(o, "rep_per_min")
		var r: float = rep(o)
		var pull: float = num("reputation", "drift_to_zero_per_min", 0.5)
		if per_min == 0.0 and absf(r) > 0.0:
			per_min = -signf(r) * minf(pull, absf(r) * 60.0 / maxf(dt, 0.001))
		add_rep(o, per_min * dt / 60.0)


## Crowns from reputation and edicts (Just +1, Tyrant -1, Martial Law -1).
func crowns_of(owner: String) -> int:
	var n: int = 0
	match standing(owner):
		"just":
			n += int(num("reputation", "just_crowns", 1))
		"tyrant":
			n += int(num("reputation", "tyrant_crowns", -1))
	n += int(edict_value(owner, "crowns"))
	return n

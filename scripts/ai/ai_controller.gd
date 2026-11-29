class_name AiController
extends RefCounted
## One AI rival town (GDD section 8). Every `loop_interval` seconds of game
## time it: 1) fixes its biggest economic deficit and keeps grain positive,
## 2) spends on its personality's weighted build / train lists, 3) picks a
## target by power ratio and raids or captures, 4) answers warnings (meet on
## road if strong enough, else hold at town), 5) does trade and diplomacy.
## Uses the same Game calls and costs as the player.

const FIELD_FOR := {"wood": "woodcutter", "stone": "quarry", "iron": "iron_mine", "grain": "farm"}
const SIEGE := ["catapult", "siege_engine"]

var town_id: String = ""
var owner: String = ""
var personality: Dictionary = {}
var timer: float = 0.0
var rng := RandomNumberGenerator.new()
## Warned army ids already answered.
var _answered: Dictionary = {}
## Last decision, for tests and debugging: {"fix", "build", "train", "attack", "defend"}.
var last: Dictionary = {}


func _init(p_town_id: String, p_owner: String) -> void:
	town_id = p_town_id
	owner = p_owner
	personality = Defs.ai["personalities"].get(p_owner, Defs.ai["personalities"]["baron"])
	rng.seed = hash(p_town_id) + Game.rng.seed


func update(dt: float) -> void:
	timer += dt
	var interval: float = float(Defs.ai["loop_interval"])
	while timer >= interval:
		timer -= interval
		think()


## The town this AI plays from: its home town, or any town it still holds.
func home() -> Town:
	var t: Town = Game.town(town_id)
	if t != null and t.owner == owner:
		return t
	for id: String in Game.town_order:
		if (Game.towns[id] as Town).owner == owner:
			return Game.towns[id]
	return null


func think() -> void:
	var t: Town = home()
	if t == null:
		return
	last = {}
	recall_idle()
	last["defend"] = defend(t)
	last["fix"] = fix_deficit(t)
	last["build"] = spend_build(t)
	last["train"] = spend_train(t)
	last["attack"] = attack(t)
	diplomacy(t)


# --- 1) Economy -----------------------------------------------------------

## Upgrades the lowest field of the most-needed resource (grain first when
## its net rate is not positive). Returns the target queued or "".
func fix_deficit(t: Town) -> String:
	var res: String = "grain" if float(Economy.net_rates(t)["grain"]) <= 1.0 else Trade.deficit(t)
	if res == "":
		return ""
	var plots: Array[int] = t.plots_of(FIELD_FOR[res])
	plots.sort_custom(func(a: int, b: int) -> bool: return int(t.fields[a]["level"]) < int(t.fields[b]["level"]))
	for i: int in plots:
		var target: String = Town.field_target(i)
		if t.can_upgrade(target) and Game.request_upgrade(t.id, target):
			return target
	var ws: String = Economy.workshop_for(res)
	if t.can_upgrade(ws) and Game.request_upgrade(t.id, ws):
		return ws
	return ""


# --- 2) Personality spending ---------------------------------------------

func _weighted_pick(weights: Dictionary, ok: Callable) -> String:
	var total: float = 0.0
	var pool: Array[String] = []
	for k: String in weights:
		if float(weights[k]) > 0.0 and ok.call(k):
			pool.append(k)
			total += float(weights[k])
	if pool.is_empty():
		return ""
	var roll: float = rng.randf() * total
	for k: String in pool:
		roll -= float(weights[k])
		if roll <= 0.0:
			return k
	return pool[pool.size() - 1]


func spend_build(t: Town) -> String:
	var pick: String = _weighted_pick(personality["build"], func(b: String) -> bool: return t.can_upgrade(b))
	if pick != "" and Game.request_upgrade(t.id, pick):
		return pick
	return ""


## Trains a batch while grain stays net positive afterwards.
func spend_train(t: Town) -> String:
	var grain_net: float = float(Economy.net_rates(t)["grain"])
	if grain_net < 3.0:
		return ""
	var count: int = clampi(int(grain_net / 2.0), 1, 5)
	var pick: String = _weighted_pick(personality["train"], func(u: String) -> bool:
		return Defs.units.has(u) and Military.train_block_reason(t, u, count) == "")
	if pick != "" and Game.request_training(t.id, pick, count):
		return pick
	return ""


# --- 3) Attacks ----------------------------------------------------------

static func power(p_units: Dictionary) -> float:
	var p: float = 0.0
	for u: String in p_units:
		var d: Dictionary = Defs.unit(u)
		p += int(p_units[u]) * float(d.get("hp", 100)) * (float(d.get("damage_min", 10)) + float(d.get("damage_max", 10))) / 2.0
	return p


## Estimated defence of a site: garrison power x wall bonus.
static func defence(site: Town) -> float:
	return power(site.units) * (1.0 + float(Defs.mil("wall_defence_bonus_per_level")) * site.level("wall"))


## Forms an army from the garrison and gives it an order through the same
## Game.create_army / Game.issue_order API the player uses. AI armies
## disband into the garrison when they get home. Returns null on failure.
func order_army(t: Town, p_units: Dictionary, order: Army.Order, target: String) -> Army:
	var a: Army = Game.create_army(t.id, p_units)
	if a == null:
		return null
	a.disband_on_return = true
	if not Game.issue_order(a.id, order, target):
		Game.disband_army(a.id)
		return null
	return a


## Sends idle or halted armies home once no warned attacker is left.
func recall_idle() -> void:
	var threatened: bool = not Game.warnings_for(owner).is_empty()
	for a: Army in Game.armies_of(owner):
		if a.name == "":
			continue
		if a.state == Army.State.IDLE and a.location() == a.origin:
			Game.disband_army(a.id)
		elif not threatened and (a.state == Army.State.HALTED or a.state == Army.State.DEPLOYED):
			Game.issue_order(a.id, Army.Order.RETURN)


func _has_army_out() -> bool:
	for a: Army in Game.armies:
		if a.owner == owner and a.mode != Army.Mode.RETURN:
			return true
	return false


## Units it would send: army_share of the garrison.
func strike_force(t: Town) -> Dictionary:
	var out: Dictionary = {}
	var share: float = float(personality.get("army_share", 0.5))
	for u: String in t.units:
		var n: int = int(floor(int(t.units[u]) * share))
		if n > 0:
			out[u] = n
	return out


## Candidate targets with their power ratio, best first.
func rank_targets(t: Town, force: Dictionary) -> Array[Dictionary]:
	var own: float = power(force)
	var out: Array[Dictionary] = []
	var ids: Array[String] = Game.town_order.duplicate()
	for f: String in Game.forts:
		ids.append(f)
	for id: String in ids:
		var s: Town = Game.site(id)
		if s == null or s.owner == owner or Game.diplomacy.allied(owner, s.owner):
			continue
		if s.owner == Game.PLAYER_TOWN and Game.clock < float(Defs.ai["player_grace_period"]):
			continue
		if s.is_fort and not bool(personality.get("prefers_forts", false)) and own < defence(s) * 2.5:
			continue
		var def: float = defence(s)
		var ratio: float = own / maxf(def, 1.0) if def > 0.0 else 99.0
		out.append({"id": id, "ratio": ratio, "defence": def, "fort": s.is_fort})
	if bool(personality.get("target_weakest", false)):
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["defence"]) < float(b["defence"]))
	else:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["ratio"]) > float(b["ratio"]))
	return out


## Mode for a target at `ratio`, or -1 for no attack.
func choose_mode(ratio: float, has_siege: bool, target_empty: bool, is_fort: bool) -> int:
	var need: float = maxf(float(personality.get("attack_ratio", 1.2)), float(Defs.ai["raid_ratio"]))
	if ratio > float(Defs.ai["capture_ratio"]) and ratio > need and (has_siege or is_fort):
		return Army.Mode.CAPTURE
	if is_fort:
		return -1
	if ratio > need or (target_empty and ratio > 0.0):
		return Army.Mode.RAID
	return -1


func attack(t: Town) -> String:
	if _has_army_out():
		return ""
	var force: Dictionary = strike_force(t)
	if Town.count_units(force) < int(Defs.ai["min_army"]):
		return ""
	var has_siege: bool = false
	for u: String in SIEGE:
		if int(force.get(u, 0)) > 0:
			has_siege = true
	for c: Dictionary in rank_targets(t, force):
		var s: Town = Game.site(c["id"])
		var mode: int = choose_mode(float(c["ratio"]), has_siege, s.unit_count() == 0, bool(c["fort"]))
		if mode < 0:
			continue
		var a: Army = order_army(t, force, Army.Order.ATTACK if mode == Army.Mode.CAPTURE else Army.Order.RAID, c["id"])
		if a != null:
			a.burn_fields = mode == Army.Mode.RAID and bool(personality.get("burn", false))
			return "%s:%s" % [Army.MODE_NAMES[mode], c["id"]]
	return ""


# --- 4) Warnings ---------------------------------------------------------

## Meets warned attackers on the road when its garrison is at least the
## attacker estimate, else holds at town. Returns "meet", "hold" or "".
func defend(t: Town) -> String:
	var answer: String = ""
	for a: Army in Game.warnings_for(owner):
		if _answered.has(a.id):
			continue
		_answered[a.id] = true
		var r: Dictionary = Game.intel_report(a.id, owner)
		var mine: Town = Game.town(String(r.get("town", t.id)))
		if mine == null or mine.owner != owner:
			continue
		var estimate: float = power(r["units"]) if r.has("units") else a.size() * power({"footman": 1})
		var ahead: Array[String] = a.nodes_ahead()
		if power(mine.units) >= estimate and not ahead.is_empty() and mine.unit_count() > 0:
			var meet: Army = order_army(mine, mine.units.duplicate(), Army.Order.HALT, ahead[ahead.size() - 1])
			if meet != null:
				meet.intercept_army = a.id
				answer = "meet"
				continue
		answer = "hold"
	return answer


# --- 5) Trade and diplomacy ----------------------------------------------

func diplomacy(t: Town) -> void:
	var bias: int = int(personality.get("ally_bias", 0))
	for other: String in ["baron", "warlord", "merchant"]:
		if other == owner or Game.towns_held(other) == 0:
			continue
		var other_bias: int = int(Defs.ai["personalities"][other].get("ally_bias", 0))
		Game.diplomacy.change(owner, other, signi(bias + other_bias))
		if bias > 0 and other_bias > 0 and not Game.diplomacy.allied(owner, other) and Game.diplomacy.would_accept(owner, other):
			Game.diplomacy.make_alliance(owner, other)
			Game.log_event("%s and %s formed an alliance" % [Game.owner_name(owner), Game.owner_name(other)])
			Game.diplomacy_changed.emit()
	# Offer a trade to the player now and then.
	var p: Town = Game.player_town()
	if p != null and p.owner == Game.PLAYER_TOWN and Game.diplomacy.relation(owner, Game.PLAYER_TOWN) >= 0:
		if rng.randf() < 0.08 * float(personality.get("trade_bias", 1.0)):
			var want: String = Trade.deficit(t)
			var give: String = _surplus(t, want)
			if want != "" and give != "" and float(p.stock[want]) > 200.0:
				Game.trade_offered.emit({"from": t.id, "give": give, "give_amount": 150.0, "want": want, "want_amount": 120.0})


func _surplus(t: Town, not_this: String) -> String:
	var best: String = ""
	var best_v: float = 250.0
	for r: String in Economy.PRODUCED:
		if r != not_this and float(t.stock[r]) > best_v:
			best_v = float(t.stock[r])
			best = r
	return best

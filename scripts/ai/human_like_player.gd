class_name HumanLikePlayer
extends AiController
## Issue #182: a scripted "reasonable human" for the playtest harness
## (`./tools/playtest.sh --player human_like`). It plays the player town on
## the same Game API as everyone else, but like a person on Normal:
##
## - a limited action budget (data/ai.json human_like_player.apm, 20 APM,
##   banked up to `action_bank`), so no superhuman micro;
## - it glances at the screen every second and reacts to attack warnings and
##   the grain warning only after a 5-15 s delay;
## - it follows the guided-match goals (producer, Town Hall, Military, mixed
##   army, commander) through the AI economy plus its own mixed train list;
## - it trains counters to what its intel shows, picks stances, raids weak
##   neighbours, sells surplus with the Bank slider, signs a pact or two and
##   recruits commanders;
## - issue #219: sues for peace when losing, demands fealty from a beaten
##   lord, frees itself from vassalage, releases hostages, marries once.
## Never used in a real match: only the harness and tests create it.

var cfg: Dictionary = {}
## Action budget: tokens accrue at apm / 60 per second up to `action_bank`.
var tokens: float = 0.0
var actions: int = 0
var actions_by_kind: Dictionary = {}
## Warned army id -> game time the bot reacts.
var _react_at: Dictionary = {}
var _grain_react_at: float = -1.0
var _glance: float = 0.0
var _think_timer: float = 0.0
var _next_pact_try: float = 0.0
var _next_sell: float = 0.0
var _next_list: float = 0.0
var _base_train: Dictionary = {}
## Last enemy composition its intel showed (unit -> count).
var _seen_enemy: Dictionary = {}
## Telemetry the harness reports.
var stats: Dictionary = {
	"reaction_delays": [], "warnings": 0, "grain_warnings": 0, "grain_fixes": 0,
	"commanders_hired": 0, "pacts_signed": 0, "pact_tries": 0, "market_sales": 0,
	"market_sold_units": 0, "raids_sent": 0, "captures_sent": 0, "defences": 0,
	"counter_trains": 0, "stances": {}, "goals": {},
}
## Game times of meaningful things the bot itself did (for boring stretches).
var events: Array[float] = []


func _init(p_town_id: String, p_owner: String) -> void:
	super(p_town_id, p_owner)
	# The human-like bot has its own scripted think(); never run a planner.
	_planner = null
	planner_mode = "legacy"
	human_stand_in = true
	cfg = Defs.ai.get("human_like_player", {})
	if cfg.has("personality"):
		personality = (cfg["personality"] as Dictionary).duplicate(true)
	_base_train = (personality.get("train", {}) as Dictionary).duplicate(true)
	tokens = _num("action_bank", 6.0)
	_next_pact_try = _num("pact_from_s", 300.0)
	rng.seed = hash("human_like:" + p_town_id) + Game.rng.seed


func _num(key: String, fallback: float) -> float:
	return float(cfg.get(key, fallback))


func update(dt: float) -> void:
	tokens = minf(_num("action_bank", 6.0), tokens + dt * _num("apm", 20.0) / 60.0)
	_glance += dt
	var glance_every: float = _num("glance_interval_s", 1.0)
	while _glance >= glance_every:
		_glance -= glance_every
		_look()
	_think_timer += dt
	var interval: float = _num("think_interval_s", 12.0)
	while _think_timer >= interval:
		_think_timer -= interval
		think()


## Spends one action if the budget allows. Returns false when out of actions.
func _act(kind: String) -> bool:
	if tokens < 1.0:
		return false
	tokens -= 1.0
	actions += 1
	actions_by_kind[kind] = int(actions_by_kind.get(kind, 0)) + 1
	return true


## Refunds an action that turned out to do nothing.
func _refund(kind: String) -> void:
	tokens += 1.0
	actions -= 1
	actions_by_kind[kind] = int(actions_by_kind.get(kind, 0)) - 1


func _mark_event() -> void:
	events.append(float(Game.clock))


# --- Glance: warnings and the grain warning, with a human delay ------------

func _delay() -> float:
	return rng.randf_range(_num("react_min_s", 5.0), _num("react_max_s", 15.0))


func _look() -> void:
	var t: Town = home()
	if t == null:
		return
	var now: float = float(Game.clock)
	for a: Army in Game.warnings_for(owner):
		if not _react_at.has(a.id) and not _answered.has(a.id):
			var d: float = _delay()
			_react_at[a.id] = now + d
			(stats["reaction_delays"] as Array).append(snappedf(d, 0.1))
			stats["warnings"] = int(stats["warnings"]) + 1
			_remember_enemy(a)
	var due: bool = false
	for id: int in _react_at:
		if not _answered.has(id) and float(_react_at[id]) <= now:
			due = true
	if due and _act("defend"):
		if defend(t) == "":
			_refund("defend")
		else:
			stats["defences"] = int(stats["defences"]) + 1
			_mark_event()
	_grain_check(t, now)


## Notes the enemy composition the warning shows (exact units at L4 intel).
func _remember_enemy(a: Army) -> void:
	var r: Dictionary = Game.intel_report(a.id, owner)
	if r.has("units") and not (r["units"] as Dictionary).is_empty():
		_seen_enemy = (r["units"] as Dictionary).duplicate()


## Only warnings whose reaction time has come are answered.
func defend(t: Town) -> String:
	var now: float = float(Game.clock)
	var held: Array[int] = []
	for a: Army in Game.warnings_for(owner):
		if _answered.has(a.id):
			continue
		if not _react_at.has(a.id) or float(_react_at[a.id]) > now:
			_answered[a.id] = true
			held.append(a.id)
	var answer: String = super(t)
	for id: int in held:
		_answered.erase(id)
	return answer


## The grain warning (AdvisorTips.grain_warning): after a delay the bot stops
## selling grain, buys grain and queues a farm / mill.
func _grain_check(t: Town, now: float) -> void:
	var eta: float = AdvisorTips.grain_eta_s(t)
	var warned: bool = eta <= _num("grain_warn_s", 150.0) and t.unit_count() + Town.count_units(t.away) > 0
	if not warned:
		_grain_react_at = -1.0
		return
	if _grain_react_at < 0.0:
		_grain_react_at = now + _delay()
		stats["grain_warnings"] = int(stats["grain_warnings"]) + 1
		return
	if now < _grain_react_at:
		return
	var fixed: bool = false
	var ask: Dictionary = Game.ask_of(t.id, "grain")
	if not ask.is_empty() and float(ask.get("available", 0.0)) > 0.0 and _act("grain"):
		Game.set_ask(t.id, "grain", 0, int(t.stock.get("grain", 0.0)) + 1)
		fixed = true
	if Treasury.gold(t) > 0 and _act("grain"):
		var got: Dictionary = Game.market_buy(t.id, "grain", float(_num("grain_buy", 100.0)))
		if int(got.get("bought", 0)) > 0:
			fixed = true
		else:
			_refund("grain")
	if _act("grain"):
		var built: String = _grain_build(t)
		if built == "":
			_refund("grain")
		else:
			fixed = true
	# Still starving and nothing helped: send a unit home (disband a few).
	if eta <= 30.0 and not fixed and t.unit_count() > 0 and _act("grain"):
		var u: String = _cheapest_unit(t)
		if u != "":
			t.units[u] = int(t.units[u]) - 1
			if int(t.units[u]) <= 0:
				t.units.erase(u)
			fixed = true
	if fixed:
		stats["grain_fixes"] = int(stats["grain_fixes"]) + 1
	# Look again after another human delay.
	_grain_react_at = now + _delay()


func _grain_build(t: Town) -> String:
	if t.plots_used() < t.plot_cap():
		var plot: int = t.free_plot_for("farm")
		if plot >= 0 and t.can_build(plot, "farm") and Game.request_build(t.id, plot, "farm"):
			return Town.plot_target(plot)
	for b: String in ["farm", "mill"]:
		for i: int in t.plots_of(b):
			var target: String = Town.plot_target(i)
			if t.can_upgrade(target) and Game.request_upgrade(t.id, target):
				return target
	return ""


static func _cheapest_unit(t: Town) -> String:
	var best: String = ""
	var best_cost: int = 1 << 30
	for u: String in t.units:
		if int(t.units[u]) <= 0 or SIEGE.has(u):
			continue
		var c: int = Treasury.cost_gold(Military.batch_cost(u, 1))
		if c < best_cost:
			best = u
			best_cost = c
	return best


# --- Think: the slower loop, each step costs an action ---------------------

func think() -> void:
	var t: Town = home()
	if t == null:
		return
	last = {}
	recall_idle()
	_goals(t)
	_step("edict", func() -> String: return EdictAi.think_if_due(Game, owner))
	_step("repair", func() -> String: return repair_burned(t))
	_step("list", func() -> String: return _list_surplus(t))
	# A market visit: buy what is short and post a trade-board offer. It does
	# not chase other lords' lots (that drained the gold it trains with).
	_step("buy", func() -> String: return "buy" if Game.ai_buy_needs(t.id) else "")
	_step("trade", func() -> String: return "" if Game.ai_post_trade(t.id).is_empty() else "trade")
	_step("fix", func() -> String: return fix_deficit(t))
	_step("build", func() -> String:
		var b: String = spend_build(t)
		if b in ["town_hall", "military", "siege_workshop", "wall"]:
			_mark_event()
		return b)
	_step("milestone", func() -> String: return _milestones(t))
	# Issue #195: wonders and royal titles, like a player reading the Realm panel.
	_step("late", func() -> String:
		var out: String = LateGameAi.act(self, t)
		if out != "":
			_mark_event()
		return out)
	_counter_weights()
	_step("train", func() -> String: return spend_train(t))
	_step("commander", func() -> String: return _commanders(t))
	_step("attack", func() -> String: return _attack(t))
	_step("sell", func() -> String: return _sell_slider(t))
	_step("diplomacy", func() -> String: return _pact())
	_step("allies", func() -> String: return _allies())
	_step("accords", func() -> String: return _accords())


func _step(kind: String, fn: Callable) -> void:
	if not _act(kind):
		return
	var out: String = String(fn.call())
	last[kind] = out
	if out == "":
		_refund(kind)


## Guided-match goals (scripts/ui/tutorial.gd): records when each is met.
func _goals(t: Town) -> void:
	var g: Dictionary = stats["goals"]
	var now: float = snappedf(float(Game.clock), 1.0)
	if not g.has("producer") and (t.count_of("farm") > 0 or t.count_of("woodcutter") > 0):
		g["producer"] = now
	if not g.has("town_hall") and t.level("town_hall") >= 2:
		g["town_hall"] = now
	if not g.has("military") and t.count_of("military") > 0:
		g["military"] = now
	if not g.has("mixed_army"):
		var kinds: int = 0
		for u: String in _all_units(t):
			kinds += 1
		if kinds >= 2:
			g["mixed_army"] = now
	if not g.has("commander") and Game.commanders_of(owner).size() >= 2:
		g["commander"] = now


static func _all_units(t: Town) -> Dictionary:
	var out: Dictionary = {}
	for src: Dictionary in [t.units, t.away]:
		for u: String in src:
			if int(src[u]) > 0:
				out[u] = true
	return out


## Crown milestones a human reads off the crown panel (data/victory.json):
## Great Walls (Wall 2) and Grand Market (Market 2), once Town Hall 2 stands.
func _milestones(t: Town) -> String:
	if t.level("town_hall") < 2:
		return ""
	if t.level("wall") < 2 and t.can_upgrade("wall") and Game.request_upgrade(t.id, "wall"):
		_mark_event()
		return "wall"
	for i: int in t.plots_of("market"):
		var target: String = Town.plot_target(i)
		if int(t.plots[i]["level"]) < 2 and t.can_upgrade(target) and Game.request_upgrade(t.id, target):
			_mark_event()
			return "market"
	return ""


## Trains counters to what intel showed: units of a role strong against the
## enemy's biggest role get `counter_boost` x their weight.
func _counter_weights() -> void:
	var w: Dictionary = _base_train.duplicate(true)
	if not _seen_enemy.is_empty():
		var by_role: Dictionary = {}
		for u: String in _seen_enemy:
			var r: String = Combat.role_of(u)
			by_role[r] = int(by_role.get(r, 0)) + int(_seen_enemy[u])
		var top: String = ""
		for r: String in by_role:
			if top == "" or int(by_role[r]) > int(by_role[top]):
				top = r
		var counters: Array[String] = Combat.weak_vs(top)
		for u: String in w:
			if counters.has(Combat.role_of(u)):
				w[u] = float(w[u]) * _num("counter_boost", 2.5)
				stats["counter_trains"] = int(stats["counter_trains"]) + 1
	personality["train"] = w


## Hires commanders up to `commander_max` and gives each idle one an army.
func _commanders(t: Town) -> String:
	var mine: Array[Commander] = Game.commanders_of(owner)
	if mine.size() < int(_num("commander_max", 3)) and Game.commander_hire_block_reason(t.id) == "":
		var free_one: bool = Game.commander_hire_cost(t.id) <= 0
		if free_one or float(Treasury.gold(t) - Game.commander_hire_cost(t.id)) >= _gold_reserve(t):
			if Game.hire_commander(t.id) != null:
				stats["commanders_hired"] = int(stats["commanders_hired"]) + 1
				_mark_event()
				return "hire"
	return ""


## Raids or captures like the AI, then picks a stance from intel.
func _attack(t: Town) -> String:
	if _has_army_out():
		return ""
	var force: Dictionary = strike_force(t)
	for plan: Dictionary in attack_plans(t, force):
		var mode: int = int(plan["mode"])
		var a: Army = order_army(t, force, Army.Order.ATTACK if mode == Army.Mode.CAPTURE else Army.Order.RAID, plan["target"])
		if a == null:
			continue
		var stance: String = Combat.choose_stance(force, float(plan.get("ratio", 1.0)))
		Game.set_army_stance(a.id, stance)
		stats["stances"][stance] = int(stats["stances"].get(stance, 0)) + 1
		for c: Commander in Game.commanders_of(owner):
			if c.army_id < 0 and Game.assign_block_reason(c.id, a.id) == "":
				Game.assign_commander(c.id, a.id)
				break
		if mode == Army.Mode.CAPTURE:
			stats["captures_sent"] = int(stats["captures_sent"]) + 1
		else:
			stats["raids_sent"] = int(stats["raids_sent"]) + 1
		_mark_event()
		return "%s:%s" % [Army.MODE_NAMES[mode], plan["target"]]
	return ""


## The Bank sell slider: sells `sell_slider` of each surplus every so often,
## but never while saving for the Town Hall or under a grain warning.
func _sell_slider(t: Town) -> String:
	if float(Game.clock) < _next_sell or _saving_for_town_hall(t):
		return ""
	_next_sell = float(Game.clock) + _num("sell_every_s", 90.0)
	var sold: int = 0
	for r: String in Bank.RESOURCES:
		if r == "grain" and AdvisorTips.grain_eta_s(t) < INF:
			continue
		# Issue #232: the same Market desk as the player, in lots of 10.
		var lot: float = float(MarketDesk.lot())
		var amount: float = floorf(Game.bank_surplus_amount(t.id, r) * _num("sell_slider", 0.5) / lot) * lot
		if amount >= lot and Game.market_sell(t.id, r, amount) > 0:
			sold += int(amount)
	if sold <= 0:
		return ""
	stats["market_sales"] = int(stats["market_sales"]) + 1
	stats["market_sold_units"] = int(stats["market_sold_units"]) + sold
	return "sold:%d" % sold


## "List surplus" on the Market (standing asks), every `sell_every_s`.
func _list_surplus(t: Town) -> String:
	if float(Game.clock) < _next_list or t.count_of("market") == 0:
		return ""
	_next_list = float(Game.clock) + _num("sell_every_s", 90.0)
	return "listed" if Game.list_surplus(t.id) > 0 else ""


## Proposes a non-aggression pact to the strongest lord it is not at peace
## with, at most `pacts_max` signed per match.
func _pact() -> String:
	if float(Game.clock) < _next_pact_try or int(stats["pacts_signed"]) >= int(_num("pacts_max", 2)):
		return ""
	_next_pact_try = float(Game.clock) + _num("pact_every_s", 240.0)
	var best: String = ""
	for other: String in ["baron", "warlord", "merchant"]:
		if Game.towns_held(other) == 0 or Game.at_peace(owner, other):
			continue
		if Game.treaty_block_reason(owner, other, "pact") != "":
			continue
		if best == "" or Game.crowns_of(other) > Game.crowns_of(best):
			best = other
	if best == "":
		return ""
	stats["pact_tries"] = int(stats["pact_tries"]) + 1
	var res: Dictionary = Game.propose_treaty(owner, best, "pact")
	if bool(res.get("accepted", false)):
		stats["pacts_signed"] = int(stats["pacts_signed"]) + 1
		_mark_event()
		return "pact:%s" % best
	return "tried:%s" % best


## Issue #191: a human-like ally. Seeks an alliance, proposes synced joint
## attacks to its allies and asks them for aid when it is attacked.
var _next_ally_try: float = 360.0
var _next_joint_try: float = 420.0


func _allies() -> String:
	var now: float = float(Game.clock)
	if Game.threatened(owner):
		for ally: String in Game.diplomacy.allies_of(owner):
			if Game.aid_block_reason(owner, ally) == "":
				var r: Dictionary = Game.request_aid(owner, ally)
				_mark_event()
				return "aid:%s:%s" % [ally, String(r.get("answer", ""))]
	if now >= _next_ally_try and Game.diplomacy.allies_of(owner).is_empty():
		_next_ally_try = now + _num("ally_every_s", 240.0)
		for other: String in ["baron", "merchant", "warlord"]:
			if Game.towns_held(other) > 0 and Game.treaty_block_reason(owner, other, "alliance") == "":
				if bool(Game.propose_treaty(owner, other, "alliance").get("accepted", false)):
					_mark_event()
					return "alliance:%s" % other
	if now >= _next_joint_try:
		_next_joint_try = now + _num("joint_every_s", 180.0)
		for ally: String in Game.diplomacy.allies_of(owner):
			# Round 8: like a player reading the scout report, only when both
			# armies together outmatch the target (round 9: else a joint raid).
			var plan: Dictionary = Game.joint_plan(owner, ally)
			if plan.is_empty():
				continue
			var target: String = String(plan["target"])
			# Like a human: "in half a minute", leaving time to get ready.
			var r: Dictionary = Game.propose_joint_attack(owner, ally, target, now + 30.0, -1, String(plan["mode"]))
			if bool(r.get("accepted", false)):
				_mark_event()
				return "joint:%s:%s" % [ally, target]
			return "joint_refused:%s" % ally
	return ""


## Issue #219: Diplomacy 3 like a player reading the Diplomacy panel. Buys or
## fights its way out of vassalage, sues for peace when a war goes badly (or
## names terms when it is winning), demands fealty from a beaten lord, sends
## home hostages it has held a while and arranges one marriage.
var _next_peace_try: float = 0.0
var _next_marriage_try: float = 0.0


func _accords() -> String:
	var now: float = float(Game.clock)
	if Game.accords == null or not Game.campaign.allows("diplomacy"):
		return ""
	if Game.accords.is_vassal(owner):
		if Game.independence_block_reason(owner, "buy") == "" and Game.buy_independence(owner):
			stats["independence"] = int(stats.get("independence", 0)) + 1
			_mark_event()
			return "bought_freedom"
		if Game.independence_block_reason(owner, "rebel") == "" and Game.declare_independence(owner):
			stats["rebellions"] = int(stats.get("rebellions", 0)) + 1
			_mark_event()
			return "rebelled"
		return ""
	var keep_s: float = _num("hostage_keep_s", 300.0)
	for h: Dictionary in Game.accords.held_by(owner):
		if now - float(h.get("since", now)) >= keep_s and Game.release_hostage(owner, int(h["id"])):
			stats["hostages_released"] = int(stats.get("hostages_released", 0)) + 1
			return "released"
	if now >= _next_peace_try:
		_next_peace_try = now + _num("peace_every_s", 120.0)
		var out: String = _peace()
		if out != "":
			return out
	if now >= maxf(_next_marriage_try, _num("marriage_from_s", 420.0)) and Game.accords.marriage_of(owner).is_empty():
		_next_marriage_try = now + _num("marriage_every_s", 240.0)
		return _marriage()
	return ""


func _peace() -> String:
	for other: String in Game.lords():
		if other == owner or Game.towns_held(other) == 0 or not Game.at_war(owner, other) or Game.at_peace(owner, other):
			continue
		var ws: float = Game.war_score(owner, other)
		if ws >= _num("fealty_at_score", 0.6) and int(stats.get("fealty_demands", 0)) < int(_num("fealty_demands_max", 1)) \
				and Game.fealty_block_reason(owner, other) == "":
			stats["fealty_demands"] = int(stats.get("fealty_demands", 0)) + 1
			if bool(Game.demand_fealty(owner, other).get("accepted", false)):
				stats["vassals_won"] = int(stats.get("vassals_won", 0)) + 1
				_mark_event()
				return "fealty:%s" % other
			continue
		# Peace only when losing; a winning player keeps marching.
		if ws > _num("peace_at_score", -0.3):
			continue
		var terms: Dictionary = Game.peace_terms_for(owner, other)
		if Game.treaty_block_reason(owner, other, "peace", terms) != "":
			terms = Game.counter_peace_terms(terms)
			if Game.treaty_block_reason(owner, other, "peace", terms) != "":
				continue
		stats["peace_tries"] = int(stats.get("peace_tries", 0)) + 1
		if bool(Game.propose_treaty(owner, other, "peace", terms).get("accepted", false)):
			stats["peace_deals"] = int(stats.get("peace_deals", 0)) + 1
			_mark_event()
			return "peace:%s" % other
	return ""


func _marriage() -> String:
	var best: String = ""
	for other: String in Game.lords():
		if other == owner or Game.towns_held(other) == 0 or Game.treaty_block_reason(owner, other, "marriage") != "":
			continue
		if best == "" or Game.diplomacy.relation(owner, other) > Game.diplomacy.relation(owner, best):
			best = other
	if best == "":
		return ""
	stats["marriage_tries"] = int(stats.get("marriage_tries", 0)) + 1
	if bool(Game.propose_treaty(owner, best, "marriage").get("accepted", false)):
		stats["marriages"] = int(stats.get("marriages", 0)) + 1
		_mark_event()
		return "marriage:%s" % best
	return "tried_marriage:%s" % best

class_name AiPlanner
extends RefCounted
## Goal-oriented utility AI for one AI lord (scripts/ai/planner/).
##
## Every `interval_s` it scores all goals in [0, 1], keeps the current goal
## unless a challenger beats it by `hysteresis_margin` after `hold_s`, then
## runs the chosen goal's plan through the public `Game` API. The legacy
## controller stays available behind data/ai.json planner.mode = "legacy".
##
## The planner itself holds no reference back to AiController (a save-friendly
## tree); the controller is passed into update() / think().

const GrowEconomyGoal := preload("res://scripts/ai/planner/goals/grow_economy.gd")
const TradeSurplusGoal := preload("res://scripts/ai/planner/goals/trade_surplus.gd")
const BuildMilitaryGoal := preload("res://scripts/ai/planner/goals/build_military.gd")
const RaidGoal := preload("res://scripts/ai/planner/goals/raid.gd")
const AttackGoal := preload("res://scripts/ai/planner/goals/attack.gd")
const DefendGoal := preload("res://scripts/ai/planner/goals/defend.gd")
const SeekAllianceGoal := preload("res://scripts/ai/planner/goals/seek_alliance.gd")
const JointAttackGoal := preload("res://scripts/ai/planner/goals/joint_attack.gd")
const AnswerAidGoal := preload("res://scripts/ai/planner/goals/answer_aid.gd")
const PursueWonderGoal := preload("res://scripts/ai/planner/goals/pursue_wonder.gd")
const ClaimTitleGoal := preload("res://scripts/ai/planner/goals/claim_title.gd")

var owner: String = ""
var personality: Dictionary = {}
var goals: Array[AiGoal] = []
var timer: float = 0.0
## The active goal and its last score.
var current_id: String = ""
var current_score: float = 0.0
## Clock before which the planner will not switch (hysteresis hold).
var hold_until: float = 0.0
## Last chosen / best goal for the debug trace.
var last_best_id: String = ""
var last_best_score: float = 0.0
var last_trace: Dictionary = {}
## True when the last plan could not do anything; the next decision drops the
## hysteresis hold so an idle goal cannot starve a useful one.
var _stalled: bool = false


func _init(p_owner: String, p_personality: Dictionary = {}) -> void:
	owner = p_owner
	personality = p_personality.duplicate(true)
	goals = [
		GrowEconomyGoal.new(),
		TradeSurplusGoal.new(),
		BuildMilitaryGoal.new(),
		RaidGoal.new(),
		AttackGoal.new(),
		DefendGoal.new(),
		SeekAllianceGoal.new(),
		JointAttackGoal.new(),
		AnswerAidGoal.new(),
		PursueWonderGoal.new(),
		ClaimTitleGoal.new(),
	]
	for g: AiGoal in goals:
		g.configure(owner, personality)


static func config() -> Dictionary:
	return Defs.ai.get("planner", {}) as Dictionary


static func mode_from_config() -> String:
	var m: String = String(config().get("mode", "legacy")).to_lower()
	return m if m in ["legacy", "utility"] else "legacy"


func update(dt: float, controller: AiController) -> bool:
	timer += dt
	var interval: float = float(config().get("interval_s", float(Defs.ai.get("loop_interval", 15.0))))
	interval *= Difficulty.mult("ai_think_interval", Game.difficulty)
	var thought: bool = false
	while timer >= interval:
		timer -= interval
		think(controller)
		thought = true
	return thought


## Scores every goal, picks one with hysteresis, runs its plan and returns
## the trace dictionary (also stored in `last_trace`).
func think(controller: AiController) -> Dictionary:
	var t: Town = controller.home()
	if t == null:
		return {}
	var state: Dictionary = build_state(controller, t)
	var scores: Dictionary = score_state(state)
	var previous: String = current_id
	var chosen: String = decide(scores, float(Game.clock))
	var goal: AiGoal = goal_by_id(chosen)
	if goal == null:
		return {}
	var executed: Array[String] = []
	var primary_done: bool = false
	var max_actions: int = maxi(1, int(config().get("max_actions_per_think", 6)))
	var budget: float = float(config().get("action_budget", 8.0))
	var used: float = 0.0
	# The chosen plan first: urgent goals (defend / aid / attack) must not be
	# starved by the support actions of the other goals.
	var plan: Array[PlannerAction] = goal.plan(state)
	for action: PlannerAction in plan:
		if executed.size() >= max_actions or used + action.cost > budget:
			break
		if not action.available():
			continue
		var result: Variant = action.execute()
		used += action.cost
		if _did(result):
			executed.append(action.id)
			primary_done = true
	# Cheap upkeep: trade bookkeeping etc. still runs every tick, like the
	# legacy controller's always-on calls.
	for g: AiGoal in goals:
		if g.id == chosen:
			continue
		for action: PlannerAction in g.support(state):
			if executed.size() >= max_actions or used + action.cost > budget:
				break
			if not action.available():
				continue
			var result: Variant = action.execute()
			used += action.cost
			if _did(result):
				executed.append(action.id)
	current_score = float(scores.get(chosen, 0.0))
	_stalled = not primary_done
	var trace: Dictionary = {
		"goal": chosen,
		"goal_title": goal.title,
		"score": current_score,
		"best": last_best_id,
		"best_score": last_best_score,
		"switched": chosen != previous,
		"scores": scores.duplicate(),
		"actions": executed,
		"budget": snappedf(used, 0.01),
		"force": Town.count_units(state.get("force", {}) as Dictionary),
		"plans": (state.get("attack_plans", []) as Array).size(),
	}
	last_trace = trace
	return trace


## Builds the read-only state dictionary the goals score against.
func build_state(controller: AiController, t: Town) -> Dictionary:
	var force: Dictionary = controller.strike_force(t)
	var warnings: Array[Army] = Game.warnings_for(owner)
	var ally_threats: Array[Dictionary] = []
	for a: Army in warnings:
		var target_id: String = String((Game.warnings.get(a.id, {}) as Dictionary).get("town", ""))
		var site: Town = Game.site(target_id)
		if site != null and site.owner != owner and Game.diplomacy.allied(owner, site.owner):
			ally_threats.append({"army": a, "town": target_id, "ally": site.owner})
	return {
		"owner": owner,
		"town": t,
		"controller": controller,
		"personality": personality,
		"clock": float(Game.clock),
		"own_threatened": Game.threatened(owner),
		"warnings": warnings,
		"ally_threats": ally_threats,
		"force": force,
		"attack_plans": controller.attack_plans(t, force),
	}


## Scores from a state dictionary; useful for tests and the trace.
func score_state(state: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for g: AiGoal in goals:
		out[g.id] = clampf(g.score(state), 0.0, 1.0)
	return out


## Hysteresis: stay on the current goal unless a challenger is clearly better
## and the minimum hold time has passed. A dead goal (score 0) is dropped at
## once, and the first decision always picks the best goal.
func decide(scores: Dictionary, now: float) -> String:
	last_best_id = ""
	last_best_score = 0.0
	for g: AiGoal in goals:
		var s: float = float(scores.get(g.id, 0.0))
		if last_best_id == "" or s > last_best_score:
			last_best_id = g.id
			last_best_score = s
	if last_best_id == "":
		current_id = ""
		return ""
	var margin: float = maxf(float(config().get("hysteresis_margin", 0.06)), 0.0)
	var hold_s: float = maxf(float(config().get("hold_s", 35.0)), 0.0)
	if current_id == "" or not scores.has(current_id) or float(scores.get(current_id, 0.0)) <= 0.0:
		_switch(last_best_id, now, hold_s)
		_stalled = false
		return current_id
	var current: float = float(scores.get(current_id, 0.0))
	if _stalled and last_best_id != current_id:
		_switch(last_best_id, now, hold_s)
		_stalled = false
		return current_id
	if last_best_id != current_id and last_best_score > current + margin and now >= hold_until:
		_switch(last_best_id, now, hold_s)
		_stalled = false
	return current_id


func _switch(id: String, now: float, hold_s: float) -> void:
	current_id = id
	current_score = 0.0
	hold_until = now + hold_s


func goal_by_id(id: String) -> AiGoal:
	for g: AiGoal in goals:
		if g.id == id:
			return g
	return null


## "t=120  Warlord  goal=build_military score=0.72 ..." for --ai-trace.
func trace_line(controller: AiController) -> String:
	var trace: Dictionary = last_trace
	if trace.is_empty():
		return ""
	var parts: PackedStringArray = []
	var scores: Dictionary = trace.get("scores", {}) as Dictionary
	for g: AiGoal in goals:
		var value: float = float(scores.get(g.id, 0.0))
		if value >= 0.05:
			parts.append("%s=%.2f" % [g.id, value])
	var actions: PackedStringArray = []
	for a: String in (trace.get("actions", []) as Array):
		actions.append(a)
	return "[ai-trace] t=%5.0f %-9s goal=%-14s score=%.2f best=%-14s best_score=%.2f actions=%s scores=%s" % [
		float(Game.clock), controller.owner.capitalize(), String(trace.get("goal", "")),
		float(trace.get("score", 0.0)), String(trace.get("best", "")), float(trace.get("best_score", 0.0)),
		",".join(actions), " ".join(parts)]


static func _did(result: Variant) -> bool:
	if result is bool:
		return result
	if result is String:
		return String(result) != ""
	if result is int:
		return int(result) > 0
	return result != null

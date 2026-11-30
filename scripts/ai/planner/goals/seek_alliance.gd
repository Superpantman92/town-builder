class_name SeekAllianceGoal
extends AiGoal
## SeekAlliance: while a free Embassy slot exists, court the best lord and
## propose an alliance (a timed treaty in match-arc mode, the direct call
## otherwise).


var _next_propose: float = 0.0


func _init() -> void:
	id = "seek_alliance"
	title = "Seek alliance"


func score(state: Dictionary) -> float:
	var t: Town = state.get("town") as Town
	if t == null or Game.towns_held(owner) == 0:
		return 0.0
	var allies: Array[String] = Game.diplomacy.allies_of(owner)
	var slots: int = Game.ally_slots(owner)
	if slots > 0 and allies.size() >= slots:
		return 0.0
	var best: String = _candidate()
	if best == "":
		return 0.0
	var raw: float = 0.12 + clampf(float(Game.diplomacy.relation(owner, best)) / 200.0, 0.0, 0.20)
	if t.count_of("embassy") > 0:
		raw += 0.18
	else:
		raw += 0.10
	raw += clampf(float(personality.get("ally_bias", 0)) / 100.0, -0.1, 0.2)
	return scaled(raw, weight())


## Old controller diplomacy upkeep: relation drift from both lords' ally
## biases, every think. This is what lets the timed treaty offers succeed.
func support(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var t: Town = state.get("town") as Town
	if t == null:
		return out
	out.append(PlannerAction.new("relations", "Drift diplomatic relations", 0.2,
		func() -> bool: return true,
		func() -> bool: return _drift(), id))
	if t.count_of("embassy") == 0:
		var target: String = AiController.build_target(t, "embassy")
		if target.begins_with("new:"):
			var plot: int = int(target.substr(4))
			out.append(PlannerAction.new("embassy", "Build an Embassy", 0.5,
				func() -> bool: return plot >= 0 and t.can_build(plot, "embassy"),
				func() -> bool: return Game.request_build(t.id, plot, "embassy"), id))
	out.append(PlannerAction.new("court", "Court an alliance", 0.5,
		func() -> bool: return float(Game.clock) >= _next_propose and _court_ready(),
		func() -> bool: return _court(), id))
	return out


func _court_ready() -> bool:
	if Game.ally_slots(owner) <= Game.diplomacy.allies_of(owner).size():
		return false
	var best: String = _candidate()
	return best != "" and Game.diplomacy.relation(owner, best) >= int(Defs.diplo("alliance_accept_relation"))


func _court() -> bool:
	_next_propose = float(Game.clock) + 90.0
	var best: String = _candidate()
	if best == "":
		return false
	return _propose(best)


func plan(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	var best: String = _candidate()
	if t == null or c == null or best == "":
		return out
	if t.count_of("embassy") == 0:
		var target: String = AiController.build_target(t, "embassy")
		if target.begins_with("new:"):
			var plot: int = int(target.substr(4))
			out.append(PlannerAction.new("embassy", "Build an Embassy", 1.0,
				func() -> bool: return plot >= 0 and t.can_build(plot, "embassy"),
				func() -> bool: return Game.request_build(t.id, plot, "embassy"), id))
		return out
	out.append(PlannerAction.new("alliance:" + best, "Propose an alliance", 1.0,
		func() -> bool: return Game.towns_held(best) > 0 and not Game.diplomacy.allied(owner, best),
		func() -> bool: return _propose(best), id))
	return out


func _candidate() -> String:
	if not Game.campaign.allows("diplomacy"):
		return ""
	var best: String = ""
	var best_score: float = -INF
	for other: String in Game.lords():
		if other == owner or Game.towns_held(other) == 0:
			continue
		if Game.diplomacy.allied(owner, other):
			continue
		var block: String = Game.treaty_block_reason(owner, other, "alliance")
		if block != "" and block != "Needs an Embassy slot":
			continue
		# Prefer a friendly lord with room and some strength.
		var score: float = float(Game.diplomacy.relation(owner, other)) + float(Game.towns_held(other)) * 2.0
		if score > best_score:
			best = other
			best_score = score
	return best


func _drift() -> bool:
	var bias: int = int(personality.get("ally_bias", 0))
	var changed: bool = false
	for other: String in ["baron", "warlord", "merchant"]:
		if other == owner or Game.towns_held(other) == 0:
			continue
		var other_bias: int = int(Defs.ai["personalities"][other].get("ally_bias", 0))
		var delta: int = signi(bias + other_bias)
		if delta != 0:
			Game.diplomacy.change(owner, other, delta)
			changed = true
	return changed


func _propose(other: String) -> bool:
	if Game.arc_enabled:
		return bool(Game.propose_treaty(owner, other, "alliance").get("accepted", false))
	return Game.propose_alliance(owner, other)

class_name GrowEconomyGoal
extends AiGoal
## GrowEconomy: repair burned plots, fix the biggest resource deficit, then
## take the next priority build (opening, production, Town Hall, late military).
## This is the legacy controller's repair + fix_deficit + spend_build chain.


func _init() -> void:
	id = "grow_economy"
	title = "Grow economy"


func score(state: Dictionary) -> float:
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	if t == null or c == null:
		return 0.0
	var raw: float = 0.10
	var grain_net: float = float(Economy.net_rates(t).get("grain", 0.0))
	if grain_net <= c._econ("grain_upgrade_threshold", 0.1):
		raw += 0.22
	if c._missing_resource(t) != "":
		raw += 0.12
	if not AiController.opening_done(t):
		raw += 0.30
	if c.producers(t) < c.max_producers(t):
		raw += 0.08
	if c._saving_for_repair(t):
		raw += 0.10
	if c._saving_for_town_hall(t):
		raw += 0.08
	if t.can_upgrade("town_hall"):
		raw += 0.30
	if AiController.opening_done(t) and t.count_of("military") == 0:
		raw += 0.08
	if t.plots_used() < t.plot_cap():
		raw += 0.04
	if t.queue.size() >= t.queue_slots() and not c._saving_for_repair(t):
		# Waiting on the build queue: let trade / military take the turn.
		raw -= 0.12
	return scaled(clampf(raw, 0.0, 0.86), weight())


func plan(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	if t == null or c == null:
		return out
	var rep: int = repair_index(t)
	if rep >= 0:
		out.append(PlannerAction.new("repair:%d" % rep, "Repair burned plot", 1.0,
			func() -> bool: return t.repair_block_reason(rep) == "",
			func() -> bool: return Game.request_repair(t.id, rep), id))
	out.append(PlannerAction.new("fix_deficit", "Fix resource deficit", 1.0,
		func() -> bool: return t.owner != "",
		func() -> bool: return c.fix_deficit(t) != "", id))
	out.append(PlannerAction.new("build", "Take the next priority build", 1.0,
		func() -> bool: return t.owner != "",
		func() -> bool: return c.spend_build(t) != "", id))
	return out


static func repair_index(t: Town) -> int:
	for i: int in t.plots.size():
		if bool(t.plots[i]["burned"]) and t.repair_block_reason(i) == "":
			return i
	return -1

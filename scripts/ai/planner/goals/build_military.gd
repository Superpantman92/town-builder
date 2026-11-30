class_name BuildMilitaryGoal
extends AiGoal
## BuildMilitary: raise the Military building and the late Siege Workshop,
## under sustained raiding put up a Wall, and train the biggest affordable
## batch the grain rate supports. Wraps the legacy spend_train / military
## build priorities.


func _init() -> void:
	id = "build_military"
	title = "Build military"


func score(state: Dictionary) -> float:
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	if t == null or c == null:
		return 0.0
	var raw: float = 0.08
	var army: int = t.unit_count() + Town.count_units(t.away)
	var min_army: int = int(Defs.ai.get("min_army", 5))
	if AiController.opening_done(t) and t.count_of("military") == 0:
		raw += 0.45
	if army < min_army:
		raw += 0.30
	elif army < 14:
		raw += 0.12
	if float(Economy.net_rates(t).get("grain", 0.0)) > c._econ("grain_train_threshold", 0.6):
		raw += 0.18
	if Game.raids_suffered_recent(owner) >= 2:
		raw += 0.16
	if AiController._saving_for_late_military(t):
		raw += 0.22
	if t.level("town_hall") >= 3 and t.count_of("siege_workshop") > 0 and not AiController._has_siege_units(t):
		raw += 0.24
	if t.level("town_hall") >= 2 and t.level("military") < 2:
		raw += 0.16
	# Let the economy finish the opening / take an affordable Town Hall first.
	if not AiController.opening_done(t):
		raw -= 0.20
	if t.can_upgrade("town_hall"):
		raw -= 0.15
	return scaled(clampf(raw, 0.0, 1.0), weight())


func plan(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	if t == null or c == null:
		return out
	# Military building first: without it no army can form.
	var mil: String = AiController.build_target(t, "military")
	if mil != "":
		out.append(_advance_action(t, "military", mil))
	# Under sustained raiding the Wall is the cheapest defender bonus.
	if Game.raids_suffered_recent(owner) >= 2 and t.can_upgrade("wall"):
		out.append(PlannerAction.new("wall", "Upgrade the Wall", 1.0,
			func() -> bool: return t.can_upgrade("wall"),
			func() -> bool: return Game.request_upgrade(t.id, "wall"), id))
	# Late game: the Siege Workshop unlocks captures.
	if t.level("town_hall") >= 3 and t.count_of("siege_workshop") == 0:
		var sieges: String = AiController.build_target(t, "siege_workshop")
		if sieges != "":
			out.append(_advance_action(t, "siege_workshop", sieges))
	# Train the current batch.
	out.append(PlannerAction.new("train", "Train a batch", 1.0,
		func() -> bool: return t.count_of("military") > 0,
		func() -> bool: return c.spend_train(t) != "", id))
	return out


## Old controller housekeeping: idle home armies go back into the garrison so
## the next strike force can form from the whole pool.
func support(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	if t == null or c == null:
		return out
	out.append(PlannerAction.new("recall_idle", "Recall idle home armies", 0.2,
		func() -> bool: return true,
		func() -> bool: return _recall(c), id))
	return out


static func _recall(c: AiController) -> bool:
	c.recall_idle()
	return true


func _advance_action(t: Town, building: String, target: String) -> PlannerAction:
	if target.begins_with("new:"):
		var plot: int = int(target.substr(4))
		return PlannerAction.new("build:" + building, "Build " + building, 1.0,
			func() -> bool: return plot >= 0 and t.can_build(plot, building),
			func() -> bool: return Game.request_build(t.id, plot, building), id)
	return PlannerAction.new("upgrade:" + building, "Upgrade " + building, 1.0,
		func() -> bool: return t.can_upgrade(target),
		func() -> bool: return Game.request_upgrade(t.id, target), id)

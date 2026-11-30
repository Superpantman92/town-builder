class_name DefendGoal
extends AiGoal
## Defend: answer a warning about a town this lord owns. Meets a weaker
## attacker on the road, otherwise holds the walls and recalls idle armies.


func _init() -> void:
	id = "defend"
	title = "Defend"


func score(state: Dictionary) -> float:
	if not bool(state.get("own_threatened", false)):
		return 0.0
	var warnings: int = (state.get("warnings", []) as Array).size()
	var raw: float = 0.92 + minf(float(warnings) * 0.02, 0.08)
	return scaled(raw, weight())


func plan(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	if t == null or c == null:
		return out
	out.append(PlannerAction.new("defend", "Answer the warning", 1.0,
		func() -> bool: return Game.threatened(t.owner),
		func() -> bool: return c.defend(t) != "", id))
	out.append(PlannerAction.new("recall", "Recall idle armies", 0.5,
		func() -> bool: return true,
		func() -> bool: return _recall(c), id))
	return out


static func _recall(c: AiController) -> bool:
	c.recall_idle()
	return true

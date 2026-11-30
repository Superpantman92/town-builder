class_name RaidGoal
extends AiGoal
## Raid: send the strike force at the best target whose ratio clears the
## personality's raid threshold and whose expected loot beats the send cost.


func _init() -> void:
	id = "raid"
	title = "Raid"


func score(state: Dictionary) -> float:
	var plan: Dictionary = _best_plan(state)
	if plan.is_empty():
		return 0.0
	var raw: float = 0.30
	raw += clampf(float(plan.get("ratio", 0.0)) / 2.0, 0.0, 0.30)
	raw += clampf(float(plan.get("raid_score", 0.0)) / 200.0, 0.0, 0.22)
	if bool(state.get("own_threatened", false)):
		raw -= 0.25
	return scaled(raw, weight())


func plan(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	var pick: Dictionary = _best_plan(state)
	if t == null or c == null or pick.is_empty():
		return out
	var target: String = String(pick["target"])
	var ratio: float = float(pick.get("ratio", 1.0))
	out.append(PlannerAction.new("raid:" + target, "Raid " + target, 1.0,
		func() -> bool: return not c._has_army_out() and Game.site(target) != null,
		func() -> bool: return _go(c, t, target, ratio), id))
	return out


func _best_plan(state: Dictionary) -> Dictionary:
	for plan: Dictionary in (state.get("attack_plans", []) as Array):
		if int(plan.get("mode", -1)) == Army.Mode.RAID:
			return plan
	return {}


static func _go(c: AiController, t: Town, target: String, ratio: float) -> bool:
	var force: Dictionary = c.strike_force(t)
	var a: Army = c.order_army(t, force, Army.Order.RAID, target)
	if a == null:
		return false
	Game.set_army_stance(a.id, Combat.choose_stance(force, ratio))
	return true

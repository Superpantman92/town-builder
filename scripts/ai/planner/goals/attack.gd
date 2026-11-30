class_name AttackGoal
extends AiGoal
## Attack: the capture plan (a siege crew, or a fort when forts are enabled)
## is worth more than a raid; the goal takes the best capture the intel supports.


func _init() -> void:
	id = "attack"
	title = "Attack"


func score(state: Dictionary) -> float:
	var plan: Dictionary = _best_plan(state)
	if plan.is_empty():
		return 0.0
	var raw: float = 0.44
	raw += clampf(float(plan.get("ratio", 0.0)) / 2.0, 0.0, 0.32)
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
	out.append(PlannerAction.new("attack:" + target, "Capture " + target, 1.0,
		func() -> bool: return not c._has_army_out() and Game.site(target) != null,
		func() -> bool: return _go(c, t, target, ratio), id))
	return out


func _best_plan(state: Dictionary) -> Dictionary:
	for plan: Dictionary in (state.get("attack_plans", []) as Array):
		if int(plan.get("mode", -1)) != Army.Mode.CAPTURE:
			continue
		var s: Town = Game.site(String(plan.get("target", "")))
		if s != null and s.is_fort and not MapGen.forts_enabled():
			continue
		return plan
	return {}


static func _go(c: AiController, t: Town, target: String, ratio: float) -> bool:
	var force: Dictionary = c.strike_force(t)
	var a: Army = c.order_army(t, force, Army.Order.ATTACK, target)
	if a == null:
		return false
	Game.set_army_stance(a.id, Combat.choose_stance(force, ratio))
	return true

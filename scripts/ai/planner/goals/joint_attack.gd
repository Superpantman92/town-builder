class_name JointAttackGoal
extends AiGoal
## JointAttack: when an ally and this lord together outmatch a target, propose
## a synced joint attack (or a joint raid). Game.propose_joint_attack owns the
## scheduling and both legs' orders.


func _init() -> void:
	id = "joint_attack"
	title = "Joint attack"


func score(state: Dictionary) -> float:
	if not Game.arc_enabled or state.get("town") == null:
		return 0.0
	if bool(state.get("own_threatened", false)):
		return 0.0
	var plan: Dictionary = _best_plan()
	if plan.is_empty():
		return 0.0
	var raw: float = 0.32
	if String(plan.get("mode", "attack")) == "attack":
		raw += 0.18
	raw += clampf(float(Game.diplomacy.relation(owner, String(plan["ally"]))) / 200.0, 0.0, 0.12)
	return scaled(raw, weight())


func plan(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var plan: Dictionary = _best_plan()
	if plan.is_empty():
		return out
	var ally: String = String(plan["ally"])
	var target: String = String(plan["target"])
	var mode: String = String(plan.get("mode", "attack"))
	out.append(PlannerAction.new("joint:%s:%s" % [ally, target], "Joint %s" % mode, 1.0,
		func() -> bool: return not Game.ops.has_open_between(owner, ally) and Game.site(target) != null,
		func() -> bool: return bool(Game.propose_joint_attack(owner, ally, target, -1.0, -1, mode).get("accepted", false)), id))
	return out


func _best_plan() -> Dictionary:
	for ally: String in Game.diplomacy.allies_of(owner):
		if Game.towns_held(ally) == 0 or Game.ops.has_open_between(owner, ally):
			continue
		var plan: Dictionary = Game.joint_plan(owner, ally)
		if plan.is_empty():
			continue
		return {"ally": ally, "target": String(plan["target"]), "mode": String(plan.get("mode", "attack"))}
	return {}

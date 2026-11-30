class_name AnswerAidGoal
extends AiGoal
## AnswerAid: an ally's town is warned and this lord is safe at home. Send
## gold / grain if it can spare it, else march a defensive army there.
## Uses Game.gift / Game.create_army / Game.issue_order — the same calls a
## player's Help action makes.


func _init() -> void:
	id = "answer_aid"
	title = "Answer aid"


func score(state: Dictionary) -> float:
	if bool(state.get("own_threatened", false)):
		return 0.0
	var threats: Array = state.get("ally_threats", []) as Array
	if threats.is_empty():
		return 0.0
	var first: Dictionary = threats[0] as Dictionary
	var relation: float = float(Game.diplomacy.relation(owner, String(first["ally"])))
	var raw: float = 0.38 + clampf(relation / 200.0, 0.0, 0.20)
	raw += clampf(float(personality.get("ally_bias", 0)) / 100.0, -0.1, 0.2)
	return scaled(raw, weight())


func plan(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var threats: Array = state.get("ally_threats", []) as Array
	if threats.is_empty():
		return out
	var first: Dictionary = threats[0] as Dictionary
	var town_id: String = String(first["town"])
	var ally: String = String(first["ally"])
	out.append(PlannerAction.new("aid:" + ally, "Answer the plea for aid", 1.0,
		func() -> bool: return _still_threatened(town_id, ally),
		func() -> bool: return _answer(state, town_id, ally), id))
	return out


func _still_threatened(town_id: String, ally: String) -> bool:
	var site: Town = Game.site(town_id)
	return site != null and site.owner == ally and Game.towns_held(ally) > 0


func _answer(state: Dictionary, town_id: String, ally: String) -> bool:
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	if t == null or c == null:
		return false
	var gold_need: float = maxf(AllianceOps.c("aid", "gold", 40.0), 1.0)
	var grain_need: float = maxf(AllianceOps.c("aid", "grain", 60.0), 1.0)
	if float(Treasury.gold(t)) >= gold_need * 2.0 and Game.gift(t.id, ally, "gold", gold_need):
		return true
	if float(t.stock.get("grain", 0.0)) >= grain_need * 2.0 and Game.gift(t.id, ally, "grain", grain_need):
		return true
	var force: Dictionary = c.strike_force(t)
	if Town.count_units(force) < 3:
		return false
	return c.order_army(t, force, Army.Order.DEFEND_WALLS, town_id) != null

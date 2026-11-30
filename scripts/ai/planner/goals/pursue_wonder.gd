class_name PursueWonderGoal
extends AiGoal
## PursueWonder: start the personality's favourite wonder once Town Hall 3 and
## Military 2 stand, then keep feeding its next stage.
## LateGameAi owns the wonder choice and the contribution call.


func _init() -> void:
	id = "pursue_wonder"
	title = "Pursue wonder"


func score(state: Dictionary) -> float:
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	if not Game.arc_enabled or t == null or c == null:
		return 0.0
	var pid: String = LateGameAi.personality_of(c)
	var project: Dictionary = Game.late_game.project_of(owner)
	if not project.is_empty():
		# A running project always wants the next contribution.
		return scaled(0.58, weight())
	if not LateGameAi.ready_for_wonder(t):
		return scaled(0.04, weight())
	if LateGameAi.pick_wonder(owner, pid) == "":
		return 0.0
	return scaled(0.30, weight())


func plan(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	if t == null or c == null:
		return out
	var pid: String = LateGameAi.personality_of(c)
	out.append(PlannerAction.new("wonder", "Fund the wonder", 1.0,
		func() -> bool: return Game.arc_enabled,
		func() -> bool: return LateGameAi.wonders(c, t, pid) != "", id))
	return out

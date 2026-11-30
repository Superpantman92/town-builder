class_name ClaimTitleGoal
extends AiGoal
## ClaimTitle: claim the personality's royal title when the votes / cost look
## worth it, or contest it when the holder is weak. LateGameAi owns the vote
## checking and the claim / contest calls.


func _init() -> void:
	id = "claim_title"
	title = "Claim title"


func score(state: Dictionary) -> float:
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	if not Game.arc_enabled or t == null or c == null:
		return 0.0
	var pid: String = LateGameAi.personality_of(c)
	if Game.title_of(owner) == "":
		if not Defs.buildings.has("embassy") or t.count_of("embassy") == 0:
			return scaled(0.06, weight())
		return scaled(0.34, weight())
	# Holding a title: a contest is the only remaining move.
	var fav: String = LateGame.favourite_title(pid)
	if fav != "" and Game.late_game.holder(fav) != "" and Game.late_game.holder(fav) != owner:
		return scaled(0.20, weight())
	return 0.0


func plan(state: Dictionary) -> Array[PlannerAction]:
	var out: Array[PlannerAction] = []
	var t: Town = state.get("town") as Town
	var c: AiController = state.get("controller") as AiController
	if t == null or c == null:
		return out
	var pid: String = LateGameAi.personality_of(c)
	out.append(PlannerAction.new("title", "Claim or contest a title", 1.0,
		func() -> bool: return Game.arc_enabled,
		func() -> bool: return LateGameAi.titles(c, pid) != "", id))
	return out

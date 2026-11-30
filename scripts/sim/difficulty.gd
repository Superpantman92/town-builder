class_name Difficulty
extends RefCounted
## Issue #167: Easy / Normal / Hard as runtime multipliers from
## data/difficulty.json. The balance files (economy, ai, units, combat) stay
## untouched; every AI-side number is scaled here. Multipliers only apply to
## AI rivals, never to the player (nor to a playtest "player" AI).
##
## Keys per level:
## - ai_income: AI production multiplier (Town.production_mult).
## - ai_attack_ratio: scales the power ratio an AI needs before it attacks.
## - ai_min_army: scales ai.json min_army (smallest force it sends).
## - ai_think_interval: scales ai.json loop_interval (slower = less pressure).
## - ai_start_units: scales the AI towns' starting garrison.
## - event_harshness: bandit warband size, plague speed, winter grain.
## - player_grace_s: seconds no AI or bandit attacks the player; -1 keeps
##   ai.json player_grace_period.


static func levels() -> Array[String]:
	var out: Array[String] = []
	for v: Variant in (Defs.difficulty.get("order", ["easy", "normal", "hard"]) as Array):
		out.append(String(v))
	return out


static func level(id: String) -> Dictionary:
	var all: Dictionary = Defs.difficulty.get("levels", {})
	return all.get(id, all.get(String(Defs.difficulty.get("default", "normal")), {}))


static func display_name(id: String) -> String:
	return String(level(id).get("name", id.capitalize()))


static func blurb(id: String) -> String:
	return String(level(id).get("blurb", ""))


## One multiplier of the current match's difficulty (1.0 when unknown).
static func mult(key: String, id: String = "") -> float:
	if id == "":
		id = Game.difficulty
	return float(level(id).get(key, 1.0))


## AI production multiplier (ai.json "difficulty" is the old fallback).
static func ai_income(id: String = "") -> float:
	if id == "":
		id = Game.difficulty
	if level(id).has("ai_income"):
		return float(level(id)["ai_income"])
	return float((Defs.ai.get("difficulty", {}) as Dictionary).get(id, 1.0))


## Seconds from the start during which no AI army or bandit warband targets the player.
static func player_grace_s(id: String = "") -> float:
	if id == "":
		id = Game.difficulty
	var g: float = float(level(id).get("player_grace_s", -1.0))
	if g < 0.0:
		return float(Defs.ai.get("player_grace_period", 0.0))
	return g


## True while the player is still protected by the grace period.
static func in_grace(clock: float, id: String = "") -> bool:
	return clock < player_grace_s(id)

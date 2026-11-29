class_name BattleResolver
extends RefCounted
## Resolves a battle instantly by running a BattleSim to the end (phase 3).
## The battle scene plays the same sim in real time for player battles.
##
## context keys (all optional):
##   "mode": Army.Mode (RAID / CAPTURE),
##   "hold_at_town": bool (defenders fight behind the wall, default true),
##   "battle_context": BattleSim.Context (overrides mode / hold_at_town),
##   "rng": RandomNumberGenerator (deterministic tests), "seed": int.


static func resolve(attackers: Dictionary, attacker_town: Town, defenders: Dictionary, defender_town: Town, context: Dictionary = {}) -> BattleResult:
	return build(attackers, attacker_town, defenders, defender_town, context).run_to_end()


## The sim `resolve` would run, deployed but not stepped.
static func build(attackers: Dictionary, attacker_town: Town, defenders: Dictionary, defender_town: Town, context: Dictionary = {}) -> BattleSim:
	var seed_value: int = int(context.get("seed", -1))
	if seed_value < 0:
		var rng: RandomNumberGenerator = context.get("rng", null)
		if rng == null:
			rng = RandomNumberGenerator.new()
			rng.randomize()
		seed_value = rng.randi()
	var ctx: int = int(context.get("battle_context", BattleSim.context_for(
		int(context.get("mode", Army.Mode.RAID)), defender_town, bool(context.get("hold_at_town", true)))))
	return BattleSim.create(attackers, attacker_town, defenders, defender_town, ctx as BattleSim.Context, seed_value)


## Sum of count x hp x average damage with the town's Blacksmith tiers.
static func power(p_units: Dictionary, town: Town) -> float:
	var p: float = 0.0
	for u: String in p_units:
		var s: Dictionary = Military.combatant_stats(u, town)
		p += int(p_units[u]) * float(s["hp"]) * float(s["damage_avg"])
	return p

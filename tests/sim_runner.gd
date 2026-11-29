extends RefCounted
## Test helper (not a test): builds a BattleSim deployed like a map fight
## and plays it over game time with `advance`, the same way Engagements do.
## There is no instant resolver in the game.


static func build(attackers: Dictionary, attacker_town: Town, defenders: Dictionary, defender_town: Town, context: Dictionary = {}) -> BattleSim:
	var seed_value: int = int(context.get("seed", -1))
	if seed_value < 0:
		var rng: RandomNumberGenerator = context.get("rng", null)
		seed_value = rng.randi() if rng != null else 1
	var ctx: int = int(context.get("battle_context", BattleSim.context_for(
		int(context.get("mode", Army.Mode.RAID)), defender_town, bool(context.get("hold_at_town", true)))))
	return BattleSim.create(attackers, attacker_town, defenders, defender_town, ctx as BattleSim.Context, seed_value)


## Steps `sim` in `dt` slices of game time until it ends (or `max_time`).
static func play(sim: BattleSim, dt: float = 0.1, max_time: float = 1500.0) -> BattleResult:
	while not sim.finished and sim.time < max_time:
		sim.advance(dt)
	return sim.result()


static func resolve(attackers: Dictionary, attacker_town: Town, defenders: Dictionary, defender_town: Town, context: Dictionary = {}) -> BattleResult:
	return play(build(attackers, attacker_town, defenders, defender_town, context))

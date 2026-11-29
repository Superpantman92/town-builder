class_name BattleResolver
extends RefCounted
## Placeholder auto-resolve (phase 2). Phase 3 swaps this for the TABS-style
## battle scene behind the same `resolve` signature.
##
## context keys (all optional):
##   "mode": Army.Mode (RAID / CAPTURE),
##   "hold_at_town": bool (defenders get the wall bonus, default true),
##   "rng": RandomNumberGenerator (deterministic tests).


static func resolve(attackers: Dictionary, attacker_town: Town, defenders: Dictionary, defender_town: Town, context: Dictionary = {}) -> BattleResult:
	var r := BattleResult.new()
	var rng: RandomNumberGenerator = context.get("rng", null)
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var wall: int = defender_town.level("wall") if defender_town != null else 0
	var jitter: float = float(Defs.mil("battle_random"))
	r.attacker_power = power(attackers, attacker_town) * rng.randf_range(1.0 - jitter, 1.0 + jitter)
	r.defender_power = power(defenders, defender_town) * rng.randf_range(1.0 - jitter, 1.0 + jitter)
	if bool(context.get("hold_at_town", true)):
		r.defender_power *= 1.0 + float(Defs.mil("wall_defence_bonus_per_level")) * wall
	var breach_blocked: bool = int(context.get("mode", Army.Mode.RAID)) == Army.Mode.CAPTURE \
		and wall >= int(Defs.mil("capture_needs_siege_engine_wall_level")) \
		and int(attackers.get("siege_engine", 0)) <= 0
	r.attacker_won = r.attacker_power > r.defender_power and not breach_blocked
	if breach_blocked:
		r.note = "Wall L%d needs a Siege Engine" % wall
	var lo: float = minf(r.attacker_power, r.defender_power)
	var hi: float = maxf(r.attacker_power, r.defender_power)
	var keep: float = sqrt(maxf(1.0 - lo / hi, 0.0)) if hi > 0.0 else 0.0
	if breach_blocked and r.attacker_power > r.defender_power:
		# Stalled at the wall: both sides bleed, nobody breaks through.
		_split(attackers, 0.5, r.attacker_survivors, r.attacker_losses)
		_split(defenders, 1.0 - 0.25 * lo / hi, r.defender_survivors, r.defender_losses)
	elif r.attacker_won:
		_split(attackers, keep, r.attacker_survivors, r.attacker_losses)
		_split(defenders, 0.0, r.defender_survivors, r.defender_losses)
	else:
		_split(attackers, 0.0, r.attacker_survivors, r.attacker_losses)
		_split(defenders, keep if Town.count_units(attackers) > 0 else 1.0, r.defender_survivors, r.defender_losses)
	return r


## Sum of count x hp x average damage with the town's Blacksmith tiers.
static func power(p_units: Dictionary, town: Town) -> float:
	var p: float = 0.0
	for u: String in p_units:
		var s: Dictionary = Military.combatant_stats(u, town)
		p += int(p_units[u]) * float(s["hp"]) * float(s["damage_avg"])
	return p


static func _split(p_units: Dictionary, keep: float, survivors: Dictionary, losses: Dictionary) -> void:
	for u: String in p_units:
		var n: int = int(p_units[u])
		var alive: int = clampi(roundi(n * keep), 0, n)
		if alive > 0:
			survivors[u] = alive
		if n - alive > 0:
			losses[u] = n - alive

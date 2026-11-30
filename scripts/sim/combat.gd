class_name Combat
extends RefCounted
## Combat v2 rules helper (GDD 4.6, issue #153). Pure lookups over
## data/combat.json (`Defs.combat`): unit roles, the counter matrix, stance
## modifiers, free volleys and the AI's stance choice. BattleSim calls these
## per soldier; nothing here holds state.

const BALANCED := "balanced"


static func cfg() -> Dictionary:
	return Defs.combat


## Role of a unit: listed by id in combat.json, else derived from its class
## and flags (so a new unit such as the slinger works before it is listed).
static func role_of(unit_id: String) -> String:
	var roles: Dictionary = cfg().get("roles", {})
	if roles.has(unit_id):
		return String(roles[unit_id])
	var u: Dictionary = Defs.unit(unit_id)
	var klass: String = String(u.get("class", "infantry"))
	var flags: Dictionary = u.get("flags", {})
	match klass:
		"siege":
			return "ram" if bool(flags.get("structures_only", false)) else "siege"
		"ranged":
			return "crossbow" if float(u.get("attack_interval", 1.0)) >= 2.5 else "archer"
		"cavalry":
			return "cavalry"
	return "spear" if flags.has("vs_siege_mult") else "infantry"


## Plural display name of a role ("spearmen").
static func role_name(role: String) -> String:
	return String(cfg().get("role_names", {}).get(role, role))


## Damage multiplier for `att_role` hitting `def_role` (1.0 when unlisted).
static func counter(att_role: String, def_role: String) -> float:
	var row: Dictionary = cfg().get("counters", {}).get(att_role, {})
	return float(row.get(def_role, 1.0))


static func counter_units(att_unit: String, def_unit: String) -> float:
	return counter(role_of(att_unit), role_of(def_unit))


static func role_pierce(role: String) -> float:
	return float(cfg().get("role_armour_pierce", {}).get(role, 0.0))


static func structure_mult(role: String) -> float:
	return float(cfg().get("structure_mult", {}).get(role, 1.0))


static func stance_ids() -> Array[String]:
	var out: Array[String] = []
	for s: Variant in cfg().get("stance_order", [BALANCED]):
		out.append(String(s))
	return out


static func valid_stance(stance: String) -> bool:
	return cfg().get("stances", {}).has(stance)


## Modifier table of a stance (Balanced when unknown).
static func stance(stance_id: String) -> Dictionary:
	var all: Dictionary = cfg().get("stances", {})
	return all.get(stance_id, all.get(BALANCED, {}))


static func stance_value(stance_id: String, key: String, fallback: float = 1.0) -> float:
	return float(stance(stance_id).get(key, fallback))


static func stance_name(stance_id: String) -> String:
	return String(stance(stance_id).get("name", stance_id.capitalize()))


static func volley(key: String) -> float:
	return float(cfg().get("volley", {}).get(key, 0.0))


static func kite(key: String) -> float:
	return float(cfg().get("kite", {}).get(key, 0.0))


static func callout_cfg() -> Dictionary:
	return cfg().get("callouts", {})


static func report_cfg() -> Dictionary:
	return cfg().get("reports", {})


## A hit counts as a counter for callouts and reports at this multiplier.
static func is_counter(mult: float) -> bool:
	return mult >= float(cfg().get("counter_callout_at", 1.2))


static func is_resisted(mult: float) -> bool:
	return mult <= float(cfg().get("resisted_callout_at", 0.8))


## Share of `p_units` that is ranged (by unit count).
static func ranged_share(p_units: Dictionary) -> float:
	var total: int = 0
	var ranged: int = 0
	for u: String in p_units:
		var n: int = maxi(int(p_units[u]), 0)
		total += n
		if role_of(u) in ["archer", "crossbow", "slinger"]:
			ranged += n
	return float(ranged) / float(total) if total > 0 else 0.0


## AI stance for an army of `p_units` at power ratio own / enemy: shield
## wall when outnumbered, skirmish when mostly ranged, aggressive when it
## clearly outclasses the target (raids on weak towns), else balanced.
static func choose_stance(p_units: Dictionary, ratio: float) -> String:
	var ai: Dictionary = cfg().get("ai", {})
	if ratio < float(ai.get("defensive_below", 0.9)):
		return "defensive"
	if ranged_share(p_units) >= float(ai.get("skirmish_ranged_share", 0.6)):
		return "skirmish"
	if ratio > float(ai.get("aggressive_above", 1.8)):
		return "aggressive"
	return BALANCED

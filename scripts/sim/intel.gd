class_name Intel
extends RefCounted
## Military intelligence about an incoming army (GDD section 6). Pure logic:
## what a defender with a given Watchtower level learns about an attack.

const BANDS: Array[String] = ["Smaller", "Similar", "Larger", "Overwhelming"]
## Fixed ETA skew bounds at Watchtower 0 (ETA shown x skew).
const SKEW_MIN := 0.5
const SKEW_MAX := 1.5


## A fixed random skew for one attack, in [SKEW_MIN, SKEW_MAX].
static func roll_skew(rng: RandomNumberGenerator) -> float:
	return rng.randf_range(SKEW_MIN, SKEW_MAX)


## Size band of the attacker vs the defender garrison (by unit count).
static func size_band(attacker_count: int, garrison_count: int) -> String:
	var ratio: float = float(attacker_count) / float(maxi(garrison_count, 1))
	if ratio < 0.75:
		return BANDS[0]
	if ratio <= 1.33:
		return BANDS[1]
	if ratio <= 2.5:
		return BANDS[2]
	return BANDS[3]


## Infantry / ranged / siege share in percent (rounded).
static func composition(p_units: Dictionary) -> Dictionary:
	var out: Dictionary = {"infantry": 0, "ranged": 0, "siege": 0}
	var total: int = Town.count_units(p_units)
	if total <= 0:
		return out
	var raw: Dictionary = {"infantry": 0, "ranged": 0, "siege": 0}
	for u: String in p_units:
		raw[unit_class(u)] = int(raw[unit_class(u)]) + int(p_units[u])
	for k: String in raw:
		out[k] = roundi(100.0 * float(raw[k]) / float(total))
	return out


static func unit_class(unit_id: String) -> String:
	var b: String = Military.training_building(unit_id)
	if b == "siege_workshop":
		return "siege"
	if b == "archery_range":
		return "ranged"
	return "infantry"


## Everything a defender at `level` sees. Keys always present: "level",
## "eta" (shown ETA in s), "eta_exact" (bool). Higher levels add "attacker",
## "band", "composition", "mode", "units". "recallable" is always known.
static func report(a: Army, level: int, garrison_count: int, skew: float) -> Dictionary:
	var r: Dictionary = {"level": level, "eta_exact": level >= 1, "recallable": a.can_recall()}
	r["eta"] = a.eta() if level >= 1 else a.eta() * skew
	if level >= 1:
		r["attacker"] = a.owner
	if level >= 2:
		r["band"] = size_band(a.size(), garrison_count)
	if level >= 3:
		r["composition"] = composition(a.units)
		r["mode"] = a.mode_name()
	if level >= 4:
		r["units"] = a.units.duplicate()
	return r


## One-line text for the banner / event log.
static func describe(r: Dictionary, attacker_name: String = "") -> String:
	var parts: PackedStringArray = ["Attack incoming!"]
	if r.has("attacker"):
		parts[0] = "%s attacks!" % (attacker_name if attacker_name != "" else String(r["attacker"]))
	var eta_s: String = "%02d:%02d" % [int(r["eta"]) / 60, int(r["eta"]) % 60]
	parts.append(("ETA %s" if bool(r["eta_exact"]) else "ETA ~%s") % eta_s)
	if r.has("band"):
		parts.append("Size: %s" % r["band"])
	if r.has("composition"):
		var c: Dictionary = r["composition"]
		parts.append("%s · inf %d%% / rng %d%% / siege %d%%" % [r["mode"], int(c["infantry"]), int(c["ranged"]), int(c["siege"])])
	if r.has("units"):
		var u: PackedStringArray = []
		for id: String in r["units"]:
			u.append("%d %s" % [int(r["units"][id]), Defs.unit(id).get("name", id)])
		parts.append(", ".join(u))
	if not bool(r["recallable"]):
		parts.append("can no longer be recalled")
	return " · ".join(parts)

class_name Diplomacy
extends RefCounted
## Relations and alliances between owners (GDD section 7b). Pure logic.
## Relations are symmetric per pair, -100..+100, start at 0.

const MIN_REL := -100
const MAX_REL := 100

## "a|b" (sorted) -> int relation.
var relations: Dictionary = {}
## "a|b" (sorted) -> true.
var alliances: Dictionary = {}


static func key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]


func relation(a: String, b: String) -> int:
	return int(relations.get(key(a, b), 0))


func change(a: String, b: String, amount: int) -> void:
	if a == b:
		return
	relations[key(a, b)] = clampi(relation(a, b) + amount, MIN_REL, MAX_REL)


func allied(a: String, b: String) -> bool:
	return a != b and alliances.has(key(a, b))


func allies_of(a: String) -> Array[String]:
	var out: Array[String] = []
	for k: String in alliances:
		var parts: PackedStringArray = k.split("|")
		if parts[0] == a:
			out.append(parts[1])
		elif parts[1] == a:
			out.append(parts[0])
	return out


## Would `ai` accept an alliance from `from`? Needs relation >= accept threshold.
func would_accept(from: String, ai: String) -> bool:
	return relation(from, ai) >= int(Defs.diplo("alliance_accept_relation"))


func make_alliance(a: String, b: String) -> void:
	if a != b:
		alliances[key(a, b)] = true


func break_alliance(a: String, b: String) -> void:
	alliances.erase(key(a, b))


## A raid on `victim` by `raider`: -50 with the victim; raiding an ally
## breaks the alliance and drops every relation of the raider by 60.
func on_raid(raider: String, victim: String, all_owners: Array[String]) -> void:
	if raider == victim or victim == "neutral":
		return
	if allied(raider, victim):
		break_alliance(raider, victim)
		for o: String in all_owners:
			change(raider, o, -int(Defs.diplo("betrayal_penalty")))
	else:
		change(raider, victim, -int(Defs.diplo("raid_penalty")))


## Gift of `amount` resources: +1 per 5.
func on_gift(from: String, to: String, amount: float) -> void:
	change(from, to, int(amount / float(Defs.diplo("gift_per_point"))))


func on_fair_trade(a: String, b: String) -> void:
	change(a, b, int(Defs.diplo("fair_trade_bonus")))

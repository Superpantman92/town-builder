class_name LogFilter
extends RefCounted
## Issue #170: event log categories for the log panel filters. A line goes
## to the first category whose keywords it contains (lower case), else
## "events". Order matters: "Gift ... accepts" is diplomacy, not economy.

const ALL := "all"
const CATEGORIES: Array[String] = ["combat", "economy", "diplomacy", "events"]
const NAMES := {"all": "All", "combat": "Combat", "economy": "Economy", "diplomacy": "Diplomacy", "events": "Events"}
const KEYWORDS := {
	"diplomacy": ["alliance", "allied", "ally", "gift", "relation", "embassy", "treaty", "betray"],
	"combat": ["battle", "raid", "siege", "army", "retreat", "captur", "attack", "fell", "killed", "wounded",
		"commander", "committed", "breaks", "breach", "garrison", "deserted", "intercept", "defend", "march",
		"rout", "bandit", "victory", "defeat", "burn", "loot"],
	"economy": ["complete", "research", "training", "trade", "market", "bank", "sold", "bought", "grain",
		"starved", "citizen", "repair", "built", "upgrade", "offer", "gold", "wood", "stone", "iron", "lot"],
}


## Category id of a log line ("combat", "economy", "diplomacy", "events").
static func category(line: String) -> String:
	var l: String = line.to_lower()
	# Strip the "[12:34] " clock so its digits never match.
	var close: int = l.find("] ")
	if l.begins_with("[") and close > 0:
		l = l.substr(close + 2)
	for c: String in ["diplomacy", "combat", "economy"]:
		for k: String in KEYWORDS[c]:
			if l.contains(k):
				return c
	return "events"


## Lines of `lines` in category `cat` ("all" keeps every line).
static func filter(lines: Array, cat: String) -> Array[String]:
	var out: Array[String] = []
	for line: Variant in lines:
		if cat == ALL or category(String(line)) == cat:
			out.append(String(line))
	return out

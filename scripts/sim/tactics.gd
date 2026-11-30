class_name Tactics
extends RefCounted
## Issue #170: mid-battle tactics tuning (data/tactics.json): Focus target
## bias, Commit reserves reach and the live battle panel feed size.

const PATH := "res://data/tactics.json"

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Defs.load_json(PATH)
	return _cfg


static func value(section: String, key: String, fallback: Variant) -> Variant:
	return (cfg().get(section, {}) as Dictionary).get(key, fallback)


## Squared-distance multiplier a focusing melee soldier applies to a
## preferred target (ranged / siege): distance_mult^2.
static func focus_sq_mult() -> float:
	var m: float = float(value("focus_target", "distance_mult", 0.4))
	return m * m


static func focus_prefers(ranged: bool, siege: bool) -> bool:
	return (ranged and bool(value("focus_target", "prefer_ranged", true))) \
		or (siege and bool(value("focus_target", "prefer_siege", true)))

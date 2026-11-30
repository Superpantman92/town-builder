class_name LordVoice
extends RefCounted
## Issue #173: short characterful lines from the AI lords, rate limited per
## lord ("messages.min_gap_s") and per lord + kind ("messages.kind_gap_s").
## Lines live in data/diplomacy_ai.json "lines"; pure logic, saved with Game.

## {"t", "owner", "kind", "text"} newest last (at most messages.feed_max).
var feed: Array[Dictionary] = []
## Lines dropped by the rate limit (for tests and the playtest).
var suppressed: int = 0
var said: int = 0
var _last: Dictionary = {}
var _last_kind: Dictionary = {}
var rng := RandomNumberGenerator.new()


func reset(seed_value: int) -> void:
	feed.clear()
	suppressed = 0
	said = 0
	_last.clear()
	_last_kind.clear()
	rng.seed = seed_value * 13 + 1173


static func lines(owner: String, kind: String) -> Array:
	var all: Dictionary = Treaties.cfg().get("lines", {})
	var mine: Dictionary = all.get(owner, all.get("baron", {}))
	return mine.get(kind, []) as Array


## True when `owner` may speak a `kind` line now.
func can_say(owner: String, kind: String, clock: float) -> bool:
	var gap: float = Treaties.sub("messages", "min_gap_s", 40.0)
	var kgap: float = Treaties.sub("messages", "kind_gap_s", 120.0)
	if _last.has(owner) and clock - float(_last[owner]) < gap:
		return false
	var k: String = "%s|%s" % [owner, kind]
	return not (_last_kind.has(k) and clock - float(_last_kind[k]) < kgap)


## Speaks a line (fills {player}, {place}, {crowns}, {deal} from `vars`).
## `force` skips the rate limit (proposals, betrayals). Returns the message
## or {} when rate limited / no line.
func say(owner: String, kind: String, clock: float, vars: Dictionary = {}, force: bool = false) -> Dictionary:
	if not force and not can_say(owner, kind, clock):
		suppressed += 1
		return {}
	var pool: Array = lines(owner, kind)
	if pool.is_empty():
		return {}
	var text: String = String(pool[rng.randi() % pool.size()])
	for k: String in vars:
		text = text.replace("{%s}" % k, str(vars[k]))
	return speak(owner, kind, clock, text)


## Adds a scripted line to the same feed without drawing from the random pool.
func speak(owner: String, kind: String, clock: float, text: String) -> Dictionary:
	_last[owner] = clock
	_last_kind["%s|%s" % [owner, kind]] = clock
	var m: Dictionary = {"t": clock, "owner": owner, "kind": kind, "text": text}
	feed.append(m)
	said += 1
	while feed.size() > int(Treaties.sub("messages", "feed_max", 30)):
		feed.pop_front()
	return m

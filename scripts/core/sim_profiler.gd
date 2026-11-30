class_name SimProfiler
extends RefCounted
## Opt-in timers for the headless simulation profiler (tools/profile_sim.gd).
## Disabled in normal play, tests and the harness, so the hot path only pays
## one boolean branch.

static var enabled: bool = false
static var totals_us: Dictionary = {}
static var counts: Dictionary = {}


static func begin() -> void:
	enabled = true
	totals_us.clear()
	counts.clear()


static func end() -> void:
	enabled = false


## Monotonic microsecond stamp. Kept here (outside scripts/sim) so the
## determinism lint never sees wall-clock calls in game rules.
static func now() -> int:
	return Time.get_ticks_usec()


static func lap(label: String, started_us: int) -> void:
	if enabled:
		add(label, Time.get_ticks_usec() - started_us)


static func add(label: String, usec: int, count: int = 1) -> void:
	if not enabled:
		return
	totals_us[label] = int(totals_us.get(label, 0)) + maxi(usec, 0)
	counts[label] = int(counts.get(label, 0)) + count


## Top entries by total time, as [{label, ms, count, avg_ms}].
static func top(n: int = 10) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for label: String in totals_us:
		var ms: float = float(totals_us[label]) / 1000.0
		var count: int = int(counts.get(label, 0))
		rows.append({"label": label, "ms": ms, "count": count,
			"avg_ms": ms / float(maxi(count, 1))})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["ms"]) > float(b["ms"]))
	return rows.slice(0, n)

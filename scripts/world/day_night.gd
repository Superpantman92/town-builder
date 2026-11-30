class_name DayNight
extends RefCounted
## Issue #177: the slow cosmetic day / night cycle, pure functions of the
## match clock (so it pauses with the game and survives save / load without
## new state). `params(phase)` interpolates the keyframes in
## data/atmosphere.json "day_night": sun / ambient energy and colour and the
## sky's top / horizon colours. No rule reads it.

const PATH := "res://data/atmosphere.json"

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Defs.load_json(PATH)
	return _cfg


static func section(key: String) -> Dictionary:
	return cfg().get(key, {}) as Dictionary


## 0..1 through the day: 0 midnight, 0.5 noon.
static func phase(clock: float) -> float:
	var d: Dictionary = section("day_night")
	return fposmod(float(d.get("start_phase", 0.3)) + clock / maxf(float(d.get("cycle_s", 600.0)), 1.0), 1.0)


## Interpolated lighting at `p` (wraps from the last key to the first).
static func params(p: float) -> Dictionary:
	var keys: Array = section("day_night").get("keys", [])
	if keys.is_empty():
		return {}
	p = fposmod(p, 1.0)
	var a: Dictionary = keys.back()
	var b: Dictionary = keys[0]
	var a_at: float = float(a["at"]) - 1.0
	var b_at: float = float(b["at"])
	for i: int in keys.size():
		var k: Dictionary = keys[i]
		if float(k["at"]) <= p:
			a = k
			a_at = float(k["at"])
			b = keys[(i + 1) % keys.size()]
			b_at = float(b["at"]) + (1.0 if i + 1 >= keys.size() else 0.0)
	var t: float = clampf((p - a_at) / maxf(b_at - a_at, 0.0001), 0.0, 1.0)
	var out: Dictionary = {}
	for f: String in ["sun", "ambient"]:
		out[f] = lerpf(float(a[f]), float(b[f]), t)
	for f: String in ["sun_color", "ambient_color", "sky_top", "sky_horizon"]:
		out[f] = Color(String(a[f])).lerp(Color(String(b[f])), t)
	return out


## 0 at full day, 1 at deepest night (from the sun energy range of the keys).
static func night_amount(clock: float) -> float:
	return night_at(phase(clock)) if Settings.day_night else 0.0


static func night_at(at: float) -> float:
	var keys: Array = section("day_night").get("keys", [])
	if keys.is_empty():
		return 0.0
	var lo: float = INF
	var hi: float = -INF
	for k: Dictionary in keys:
		lo = minf(lo, float(k["sun"]))
		hi = maxf(hi, float(k["sun"]))
	var sun: float = float(params(at).get("sun", hi))
	return clampf((hi - sun) / maxf(hi - lo, 0.0001), 0.0, 1.0)


## True while windows and torches glow.
static func lights_on(clock: float) -> bool:
	return night_amount(clock) >= float(section("day_night").get("lights_on_below", 0.45))


## Snow-tinted colour: `base` mixed toward the snow colour by `amount * mix`.
static func winter_color(base: Color, amount: float, mix: float) -> Color:
	var snow := Color(String(section("winter").get("snow", "#eef2f7")))
	return base.lerp(snow, clampf(amount, 0.0, 1.0) * mix)

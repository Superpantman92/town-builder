class_name MusicDirector
extends RefCounted
## Issue #177: the adaptive music state machine, pure logic (no audio). It
## reads the match (`read_state`) and picks a mood: calm (the build theme, or
## its winter variation), tension (hostile armies marching on the player's
## towns or a crown rival near victory), battle (a battle the player can see
## is running), then victory / defeat once the match ends. Escalation is
## immediate; calming down waits `min_hold_s` so the score never flaps. The
## Music autoload turns `layer_targets()` into crossfaded volumes.
## Tuning: data/audio.json "music".

const PATH := "res://data/audio.json"
const LAYERS: Array[String] = ["calm", "winter", "tension", "battle"]
const RANK := {"calm": 0, "tension": 1, "battle": 2, "victory": 3, "defeat": 3}

static var _cfg: Dictionary = {}

var mood: String = "calm"
## True when licensed tracks are in the lumbria_music/ slots: whole tracks
## crossfade (only the current mood's track plays) instead of layering
## battle drums over the calm theme like the procedural score.
var exclusive: bool = false
var winter: bool = false
## Seconds since the desired mood was last at or above the current one.
var _calm_for: float = 0.0
## Mood changes, oldest first: [{"from", "to"}] (tests, debug).
var history: Array[Dictionary] = []


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Defs.load_json(PATH)
	return _cfg


static func music_cfg() -> Dictionary:
	return cfg().get("music", {}) as Dictionary


static func num(key: String, fallback: float) -> float:
	return float(music_cfg().get(key, fallback))


## The match facts the score reacts to.
static func read_state(game: Node) -> Dictionary:
	var s: Dictionary = {"battle": false, "tension": false, "winter": false, "over": false, "won": false}
	if game == null:
		return s
	var me: String = game.PLAYER_TOWN
	s["over"] = bool(game.match_over)
	s["won"] = s["over"] and String(game.match_winner) == me
	s["winter"] = game.world_events.is_active("winter")
	for e: Engagement in game.engagements:
		if game.engagement_visible(e, me):
			s["battle"] = true
			break
	if not game.warnings_for(me).is_empty():
		s["tension"] = true
	else:
		for o: String in game.lords():
			if o != me and game.near_victory(o):
				s["tension"] = true
				break
	return s


## The mood a state asks for, before hysteresis.
static func desired_mood(state: Dictionary) -> String:
	if bool(state.get("over", false)):
		return "victory" if bool(state.get("won", false)) else "defeat"
	if bool(state.get("battle", false)):
		return "battle"
	if bool(state.get("tension", false)):
		return "tension"
	return "calm"


## Advances the machine by `dt` seconds. True when the mood changed.
func update(state: Dictionary, dt: float) -> bool:
	winter = bool(state.get("winter", false))
	var want: String = desired_mood(state)
	if mood in ["victory", "defeat"] and want == mood:
		return false
	var up: bool = RANK[want] >= RANK[mood]
	if up or want in ["victory", "defeat"]:
		_calm_for = 0.0
		if want != mood:
			_set_mood(want)
			return true
		return false
	_calm_for += dt
	if _calm_for >= num("min_hold_s", 8.0):
		_calm_for = 0.0
		_set_mood(want)
		return true
	return false


## Back to the calm theme (a new match or the menu).
func reset() -> void:
	mood = "calm"
	winter = false
	_calm_for = 0.0
	history.clear()


func _set_mood(to: String) -> void:
	history.append({"from": mood, "to": to})
	mood = to


## Linear volume per layer for the current mood: the base theme (calm or
## winter), the tension layer, and the battle drums. Stinger moods silence
## every loop.
func layer_targets() -> Dictionary:
	var gains: Dictionary = music_cfg().get("layers", {}) as Dictionary
	var out: Dictionary = {}
	for l: String in LAYERS:
		out[l] = 0.0
	if mood in ["victory", "defeat"]:
		return out
	var base: String = "winter" if winter else "calm"
	if exclusive:
		var only: String = mood if mood in ["tension", "battle"] else base
		out[only] = float(gains.get(only, 0.5))
		return out
	var base_mult: float = 1.0
	match mood:
		"tension":
			base_mult = 0.6
			out["tension"] = float(gains.get("tension", 0.5))
		"battle":
			base_mult = num("duck_under_battle", 0.45)
			out["tension"] = float(gains.get("tension", 0.5)) * 0.5
			out["battle"] = float(gains.get("battle", 0.6))
	out[base] = float(gains.get(base, 0.5)) * base_mult
	return out


## Moves each current volume toward its target at the crossfade speed.
static func crossfade(current: Dictionary, target: Dictionary, dt: float, seconds: float) -> Dictionary:
	var out: Dictionary = {}
	var step: float = dt / maxf(seconds, 0.01)
	for l: String in target:
		out[l] = move_toward(float(current.get(l, 0.0)), float(target[l]), step)
	return out

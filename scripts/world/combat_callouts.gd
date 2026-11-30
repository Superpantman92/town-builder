extends Node3D
## Combat v2 hit callouts (issue #153): floating damage numbers and
## "COUNTER!" / "SHIELD WALL" / "VOLLEY" / "RESISTED" tags over live fights.
## Listens to Game combat signals; a fixed pool of Label3D nodes is reused,
## throttled per engagement (combat.json "callouts"), and only near, visible
## fights show them. Colours come from combat.json.

var _pool: Array[Label3D] = []
## Label -> seconds alive (only for labels in use).
var _age: Dictionary = {}
var _next: int = 0
## engagement id -> seconds of the last tagged / plain callout.
var _last_tag: Dictionary = {}
var _last_plain: Dictionary = {}
## engagement id -> [checked at, visible] (fog check at most once a second).
var _seen: Dictionary = {}
var _time: float = 0.0
var _cfg: Dictionary = {}


func _ready() -> void:
	name = "CombatCallouts"
	_cfg = Combat.callout_cfg()
	for i: int in int(_cfg.get("pool", 28)):
		var l := Label3D.new()
		l.layers = WorldDetail.HUD_LAYER
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0011
		l.font_size = 44
		l.outline_size = 10
		l.outline_modulate = Color(0.05, 0.05, 0.08, 0.9)
		l.render_priority = 10
		l.visible = false
		add_child(l)
		_pool.append(l)
	Game.combat_hit.connect(_on_hit)
	Game.combat_rout.connect(_on_rout)
	Game.commander_down.connect(_on_commander_down)


func _exit_tree() -> void:
	if Game.combat_hit.is_connected(_on_hit):
		Game.combat_hit.disconnect(_on_hit)
	if Game.combat_rout.is_connected(_on_rout):
		Game.combat_rout.disconnect(_on_rout)
	if Game.commander_down.is_connected(_on_commander_down):
		Game.commander_down.disconnect(_on_commander_down)


## Combat v3 (issue #161) callout text / colour from commanders.json "callouts".
static func v3_callout(kind: String) -> Dictionary:
	var c: Dictionary = Commander.cfg().get("callouts", {}).get(kind, {})
	return {"text": String(c.get("text", kind.to_upper())), "color": Color.html(String(c.get("color", "#ffffff")))}


## A unit group broke: "ROUT!" over it (never throttled; routs are rare).
func _on_rout(engagement_id: int, _army: int, _unit: String, world_pos: Vector3) -> void:
	if not _visible_fight(engagement_id):
		return
	var c: Dictionary = v3_callout("rout")
	show_callout(world_pos, String(c["text"]), c["color"], true)


func _on_commander_down(engagement_id: int, _army: int, killed: bool, world_pos: Vector3) -> void:
	if not _visible_fight(engagement_id):
		return
	var c: Dictionary = v3_callout("commander_killed" if killed else "commander_wounded")
	show_callout(world_pos, String(c["text"]), c["color"], true)


static func color_for(tag: String) -> Color:
	var colors: Dictionary = Combat.callout_cfg().get("colors", {})
	return Color.html(String(colors.get(tag if tag != "" else "hit", colors.get("hit", "#f2f2f2"))))


## Callout text for a hit: "COUNTER! 18", "SHIELD WALL 4", or just "12".
static func text_for(tag: String, damage: float) -> String:
	var texts: Dictionary = Combat.callout_cfg().get("texts", {})
	var n: String = str(roundi(damage))
	if tag != "" and texts.has(tag):
		return "%s %s" % [String(texts[tag]), n]
	return n


func _visible_fight(engagement_id: int) -> bool:
	var e: Engagement = Game.engagement(engagement_id)
	if e == null or Game.view_far(e):
		return false
	var c: Array = _seen.get(engagement_id, [-99.0, false])
	if _time - float(c[0]) > 1.0:
		c = [_time, Game.engagement_visible(e, Game.PLAYER_TOWN)]
		_seen[engagement_id] = c
	return bool(c[1])


func _on_hit(engagement_id: int, _attacker: int, _defender: int, _unit: String, damage: float, _was_counter: bool, tag: String, world_pos: Vector3) -> void:
	var gap_key: Dictionary = _last_tag if tag != "" else _last_plain
	var gap: float = float(_cfg.get("min_gap" if tag != "" else "plain_gap", 0.3))
	if _time - float(gap_key.get(engagement_id, -99.0)) < gap:
		return
	if tag == "" and damage < float(_cfg.get("min_damage", 6.0)):
		return
	if not _visible_fight(engagement_id):
		return
	gap_key[engagement_id] = _time
	show_callout(world_pos, text_for(tag, damage), color_for(tag), tag != "")


## Pops a label at `at` (reuses the oldest when the pool is full).
func show_callout(at: Vector3, text: String, color: Color, big: bool) -> Label3D:
	var l: Label3D = _pool[_next]
	_next = (_next + 1) % _pool.size()
	l.text = text
	l.modulate = color
	l.font_size = 52 if big else 40
	l.position = at + Vector3(randf_range(-0.6, 0.6), 1.8, randf_range(-0.6, 0.6))
	l.set_meta("base_y", l.position.y)
	l.visible = true
	_age[l] = 0.0
	return l


func active_count() -> int:
	return _age.size()


func _process(delta: float) -> void:
	_time += delta
	if _age.is_empty():
		return
	var life: float = float(_cfg.get("lifetime", 1.1))
	var rise: float = 0.0 if Settings.reduce_motion else float(_cfg.get("rise", 2.2))
	for l: Label3D in _age.keys():
		var a: float = float(_age[l]) + delta
		if a >= life:
			l.visible = false
			_age.erase(l)
			continue
		_age[l] = a
		var t: float = a / life
		l.position.y = float(l.get_meta("base_y", 0.0)) + rise * (1.0 - pow(1.0 - t, 2.0))
		l.modulate.a = clampf((1.0 - t) * 2.0, 0.0, 1.0)

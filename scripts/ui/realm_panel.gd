class_name RealmPanel
extends ScreenPanel
## Issue #195: the Wonders & Titles panel. Shows every lord's wonder progress,
## who holds each royal title, open title contests (with vote buttons when the
## player is a voter) and the active endgame crisis. Opened from the Crowns
## strip ("Realm" button) or `get_tree().call_group("realm_panel", "open_panel")`.

var _body: VBoxContainer
var _refresh_left: float = 0.0


func _init() -> void:
	super("Wonders & Titles", Vector2(760, 520))
	name = "RealmPanel"
	add_to_group("realm_panel")
	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.add_theme_constant_override("separation", 6)
	content.add_child(_body)
	hide()


func _ready() -> void:
	super()
	Game.late_game_changed.connect(_on_changed)


func _exit_tree() -> void:
	if Game.late_game_changed.is_connected(_on_changed):
		Game.late_game_changed.disconnect(_on_changed)


func _on_changed() -> void:
	if visible:
		refresh()


func open_panel() -> void:
	refresh()
	if not visible:
		open()


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = 1.0
		refresh()


## Text rows for one wonder: status, effect and each lord's progress.
static func wonder_lines(wonder: String) -> PackedStringArray:
	var d: Dictionary = LateGame.wonder_def(wonder)
	var out: PackedStringArray = []
	var lg: LateGame = Game.late_game
	if lg.built.has(wonder):
		var holder: String = Game.town(String(lg.built[wonder])).owner if Game.town(String(lg.built[wonder])) != null else ""
		out.append("Built by %s, held by %s (+%d crowns)" % [Game.owner_name(String((lg.built_by.get(wonder, {}) as Dictionary).get("owner", ""))),
			Game.owner_name(holder), int(d.get("crowns", 2))])
	else:
		var projects: Array[Dictionary] = lg.projects_of_wonder(wonder)
		if projects.is_empty():
			out.append("Nobody builds it yet. Needs Town Hall %d; %d stages of %s." % [int(LateGame.rule("wonder_rules", "town_hall", 3)),
				LateGame.stages_needed(wonder), Game._late_cost_text(LateGame.stage_cost(wonder))])
		for p: Dictionary in projects:
			var state: String = "raising stage %d" % (int(p["stages"]) + 1) if float(p.get("working_until", 0.0)) > 0.0 \
				else "stage %d %d%% paid" % [int(p["stages"]) + 1, roundi(LateGame.paid_share(p) * 100.0)]
			out.append("%s at %s: %d%% (%s)" % [Game.owner_name(String(p["owner"])), Game._site_name(String(p["town"])),
				roundi(LateGame.progress(p, Game.clock) * 100.0), state])
	out.append(String(d.get("effect", "")))
	return out


## Text rows for one title: holder, bonus, obligation and any open contest.
static func title_lines(title: String) -> PackedStringArray:
	var d: Dictionary = LateGame.title_def(title)
	var lg: LateGame = Game.late_game
	var out: PackedStringArray = []
	var h: String = lg.holder(title)
	out.append("Held by %s" % Game.owner_name(h) if h != "" else "Vacant")
	out.append("Bonus: %s (+%d crown)" % [String(d.get("bonus", "")), int(d.get("crowns", 1))])
	out.append("Obligation: %s" % String(d.get("obligation", "")))
	var c: Dictionary = lg.contest_of(title)
	if not c.is_empty():
		var t: Dictionary = LateGame.tally(c, Game.title_vote_weight)
		out.append("Contested by %s: %s %s - %s %s (%ds left)" % [Game.owner_name(String(c["challenger"])),
			Game.owner_name(String(c["challenger"])).trim_prefix("The "), str(snappedf(float(t.get(String(c["challenger"]), 0.0)), 0.1)),
			Game.owner_name(String(c["holder"])).trim_prefix("The "), str(snappedf(float(t.get(String(c["holder"]), 0.0)), 0.1)),
			maxi(roundi(float(c["until"]) - Game.clock), 0)])
	return out


static func crisis_text() -> String:
	var c: Dictionary = Game.late_game.crisis
	if c.is_empty():
		var after: int = int(LateGame.rule("crises", "start_after_s", 1800.0) / 60.0)
		return "No crisis. Endgame crises (succession, revolt, invasion, famine) can strike after %d:00." % after
	return "%s (%ds left): %s" % [String(c["name"]), maxi(roundi(float(c["until"]) - Game.clock), 0), String(c.get("text", ""))]


func refresh() -> void:
	for ch: Node in _body.get_children():
		_body.remove_child(ch)
		ch.queue_free()
	var me: String = Game.PLAYER_TOWN
	var home: Town = Game.player_town()
	_heading("Crisis")
	_line(crisis_text())
	if not Game.settle_succession_reason(me).begins_with("No "):
		_button("Settle the succession (%d gold)" % int(LateGame.crisis_def("succession").get("settle_gold", 15)),
			Game.settle_succession_reason(me), func() -> void: Game.settle_succession(me))
	_heading("Wonders")
	var mine: Dictionary = Game.late_game.project_of(me)
	for w: String in LateGame.wonder_ids():
		_line(String(LateGame.wonder_def(w).get("name", w)), 15, true)
		for l: String in wonder_lines(w):
			_line(l)
		if mine.is_empty() and not Game.late_game.built.has(w) and home != null:
			_button("Begin the %s at %s" % [String(LateGame.wonder_def(w).get("name", w)), home.display_name],
				Game.wonder_start_reason(home.id, w), func() -> void: Game.start_wonder(home.id, w))
		elif not mine.is_empty() and String(mine["wonder"]) == w:
			var owed: Dictionary = LateGame.owed(mine)
			_button("Contribute (owed: %s)" % Game._late_cost_text(owed) if not owed.is_empty() else "Contribute",
				Game.wonder_stage_reason(me), func() -> void: Game.fund_wonder_stage(me))
	_heading("Royal titles")
	for t: String in LateGame.title_ids():
		_line(String(LateGame.title_def(t).get("name", t)), 15, true)
		for l: String in title_lines(t):
			_line(l)
		var h: String = Game.late_game.holder(t)
		if h == "":
			_button("Claim %s" % String(LateGame.title_def(t).get("name", t)), Game.title_claim_reason(me, t),
				func() -> void: Game.claim_title(me, t))
		elif h != me:
			var c: Dictionary = Game.late_game.contest_of(t)
			if c.is_empty():
				_button("Contest %s" % String(LateGame.title_def(t).get("name", t)), Game.title_contest_reason(me, t),
					func() -> void: Game.contest_title(me, t))
			elif String(c["challenger"]) != me and not (c["votes"] as Dictionary).has(me):
				for cand: String in [String(c["challenger"]), String(c["holder"])]:
					_button("Vote for %s" % Game.owner_name(cand), "", func() -> void: Game.vote_title(me, t, cand))


func _heading(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Heading"
	l.add_theme_font_size_override("font_size", 17)
	_body.add_child(l)


func _line(text: String, size: int = 13, bold: bool = false) -> void:
	if text == "":
		return
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	if bold:
		l.add_theme_color_override("font_color", UiTheme.GOLD)
	_body.add_child(l)


func _button(text: String, why: String, fn: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = "GoldButton"
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = why != ""
	b.tooltip_text = why
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func() -> void:
		fn.call()
		refresh())
	_body.add_child(b)

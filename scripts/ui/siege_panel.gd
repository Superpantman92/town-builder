class_name SiegePanel
extends PanelContainer
## Issue #212: the siege panel. Shown while one of your armies camps outside
## enemy walls, or while your town is invested: camp status, food left,
## garrison morale, wall sections and breaches, the engine build queue and the
## Assault button (attacker), or Sally / Boiling oil / Archers on walls /
## Repair / Call allies (defender). With one of your armies selected on an
## attack march it also offers the plan at the walls (Assault / Invest).
## Refreshes twice a second; buttons are rebuilt only when the mode changes.

const REFRESH_S := 0.5

## Reads `selection` (MatchUI) when set.
var match_ui: Node = null
var site_id: String = ""
var title: Label
var status: Label
var morale_bar: ProgressBar
var food_label: Label
var walls_label: Label
var engines_label: Label
var buttons: HBoxContainer
var buttons2: HBoxContainer
var plan_row: HBoxContainer
var plan_label: Label
var last_info: Dictionary = {}
var _mode: String = ""
var _since: float = 0.0
var _btn: Dictionary = {}


func _ready() -> void:
	name = "SiegePanel"
	custom_minimum_size = Vector2(320, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(12, 92)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	title = Label.new()
	title.name = "Title"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 16)
	col.add_child(title)
	status = Label.new()
	status.name = "Status"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(status)
	food_label = Label.new()
	food_label.name = "Food"
	col.add_child(food_label)
	var mrow := HBoxContainer.new()
	col.add_child(mrow)
	var ml := Label.new()
	ml.text = "Garrison morale"
	mrow.add_child(ml)
	morale_bar = ProgressBar.new()
	morale_bar.name = "Morale"
	morale_bar.max_value = 100.0
	morale_bar.custom_minimum_size = Vector2(140, 14)
	morale_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mrow.add_child(morale_bar)
	walls_label = Label.new()
	walls_label.name = "Walls"
	col.add_child(walls_label)
	engines_label = Label.new()
	engines_label.name = "Engines"
	engines_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(engines_label)
	buttons = HBoxContainer.new()
	buttons.name = "Buttons"
	col.add_child(buttons)
	buttons2 = HBoxContainer.new()
	buttons2.name = "Buttons2"
	col.add_child(buttons2)
	plan_row = HBoxContainer.new()
	plan_row.name = "Plan"
	col.add_child(plan_row)
	plan_label = Label.new()
	plan_row.add_child(plan_label)
	for p: String in ["assault", "invest"]:
		var b := Button.new()
		b.name = "Plan_" + p
		b.text = "Assault" if p == "assault" else "Invest (siege camp)"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Storm the walls on arrival" if p == "assault" \
			else "Pitch a siege camp on arrival: cut off caravans and aid, build engines, starve the town"
		b.pressed.connect(_set_plan.bind(p))
		plan_row.add_child(b)
		_btn["plan_" + p] = b
	hide()
	if Game.has_signal("siege_changed"):
		Game.siege_changed.connect(func(_id: String) -> void: _since = REFRESH_S)


func _process(delta: float) -> void:
	_since += delta
	if _since < REFRESH_S:
		return
	_since = 0.0
	refresh()


func _selection() -> Dictionary:
	if match_ui != null and "selection" in match_ui:
		return match_ui.get("selection")
	return {}


func _selected_army() -> Army:
	var sel: Dictionary = _selection()
	if String(sel.get("kind", "")) != "own_army":
		return null
	return Game.army(int(sel.get("army", -1)))


## The camp to show: the selected site / army's camp, else any involving you.
func pick_site() -> String:
	var sel: Dictionary = _selection()
	var sid: String = String(sel.get("site", ""))
	if sid != "" and Game.invested(sid) and _involved(sid):
		return sid
	var a: Army = _selected_army()
	if a != null:
		var c: Dictionary = Game.camp_of_army(a.id)
		if not c.is_empty():
			return String(c["site"])
	for id: String in Game.sieges.camps:
		if _involved(id):
			return id
	return ""


func _involved(id: String) -> bool:
	var c: Dictionary = Game.siege_camp(id)
	var t: Town = Game.site(id)
	return not c.is_empty() and t != null and (String(c["owner"]) == Game.PLAYER_TOWN or t.owner == Game.PLAYER_TOWN)


func refresh() -> void:
	site_id = pick_site()
	var a: Army = _selected_army()
	var planning: bool = a != null and a.order == Army.Order.ATTACK and a.mode == Army.Mode.CAPTURE \
		and Game.camp_of_army(a.id).is_empty() and a.engagement_id < 0
	plan_row.visible = planning
	if planning:
		plan_label.text = "At the walls:"
		(_btn["plan_assault"] as Button).set_pressed_no_signal(a.siege_plan != "invest")
		(_btn["plan_invest"] as Button).set_pressed_no_signal(a.siege_plan == "invest")
	if site_id == "":
		last_info = {}
		_set_mode("")
		for n: Control in [title, status, food_label, morale_bar.get_parent(), walls_label, engines_label]:
			n.visible = false
		if planning:
			title.visible = true
			title.text = "Siege plan"
		visible = planning
		return
	for n: Control in [title, status, food_label, morale_bar.get_parent(), walls_label, engines_label]:
		n.visible = true
	visible = true
	var info: Dictionary = Game.siege_info(site_id)
	last_info = info
	var attacker: bool = String(info["attacker"]) == Game.PLAYER_TOWN
	_set_mode("attack" if attacker else "defend")
	title.text = "Siege of %s  %s" % [String(info["name"]), Game.format_clock(float(info["age"]))]
	status.text = "%s camp: %d armies, %d soldiers%s" % [Game.owner_name(String(info["attacker"])), int(info["armies"]),
		int(info["units"]), "  |  odds %.1f : 1" % float(info["ratio"]) if attacker else ""]
	food_label.text = "Food left: %d%s" % [int(info["food"]), "  - STARVING" if bool(info["starving"]) else ""]
	morale_bar.value = float(info["morale"]) * 100.0
	walls_label.text = wall_text(info)
	engines_label.text = engines_text(info)
	_update_buttons(info)


static func wall_text(info: Dictionary) -> String:
	if int(info["wall"]) <= 0:
		return "No wall"
	var parts: PackedStringArray = []
	for hp: float in info["sections"]:
		parts.append("BREACH" if hp <= 0.0 else "%d%%" % roundi(hp * 100.0))
	return "Wall L%d sections: %s%s" % [int(info["wall"]), " / ".join(parts), "  (repairing)" if bool(info["repairing"]) else ""]


static func engines_text(info: Dictionary) -> String:
	var have: PackedStringArray = []
	var eng: Dictionary = info["engines"]
	for id: String in SiegeWarfare.ENGINES:
		if int(eng.get(id, 0)) > 0:
			have.append(SiegeWarfare.engine_name(id))
	var q: PackedStringArray = []
	for job: Dictionary in info["queue"]:
		q.append("%s %ds" % [SiegeWarfare.engine_name(String(job["engine"])), ceili(float(job["left"]))])
	var need: PackedStringArray = []
	for id: String in info["missing"]:
		need.append(SiegeWarfare.engine_name(id))
	var t: String = "Engines: %s" % (", ".join(have) if not have.is_empty() else "none")
	if not q.is_empty():
		t += "\nBuilding: %s" % ", ".join(q)
	t += "\n%s" % ("Ready to assault" if bool(info["ready"]) else "Needs: %s" % ", ".join(need))
	if bool(info["oil"]):
		t += "\nBoiling oil waits over the gate"
	if bool(info["archers"]):
		t += "\nArchers on the walls"
	return t


func _set_mode(mode: String) -> void:
	if mode == _mode:
		return
	_mode = mode
	for row: HBoxContainer in [buttons, buttons2]:
		for c: Node in row.get_children():
			row.remove_child(c)
			c.queue_free()
	for k: String in _btn.keys():
		if not k.begins_with("plan_"):
			_btn.erase(k)
	if mode == "attack":
		for id: String in SiegeWarfare.ENGINES:
			_add(buttons, "build_" + id, SiegeWarfare.engine_name(id), _build.bind(id))
		_add(buttons2, "assault", "Assault", func() -> void: Game.siege_assault(site_id))
		_add(buttons2, "lift", "Lift siege", func() -> void: Game.lift_siege(site_id))
	elif mode == "defend":
		_add(buttons, "sally", "Sally out", func() -> void: Game.siege_sally(site_id))
		_add(buttons, "oil", "Boiling oil", func() -> void: Game.prepare_oil(site_id))
		_add(buttons, "archers", "Archers on walls", func() -> void:
			Game.set_wall_archers(site_id, not bool(Game.siege_camp(site_id).get("archers", false))))
		_add(buttons2, "repair", "Repair wall", func() -> void: Game.repair_breach(site_id))
		_add(buttons2, "aid", "Call allies", func() -> void: Game.call_siege_aid(site_id))


func _add(row: HBoxContainer, key: String, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.name = key
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if key == "assault":
		b.theme_type_variation = "GoldButton"
	b.pressed.connect(func() -> void:
		cb.call()
		_since = REFRESH_S)
	row.add_child(b)
	_btn[key] = b


func _build(engine: String) -> void:
	Game.build_engine(site_id, engine)


func _set_plan(plan: String) -> void:
	var a: Army = _selected_army()
	if a != null:
		Game.set_siege_plan(a.id, plan)
	_since = REFRESH_S


func _update_buttons(info: Dictionary) -> void:
	if _mode == "attack":
		for id: String in SiegeWarfare.ENGINES:
			var r: String = Game.engine_block_reason(site_id, id)
			var cost: String = Game._cost_text(SiegeWarfare.engine_cost(id))
			_state("build_" + id, r, "%s: %s, %ds" % [SiegeWarfare.engine_name(id), cost, int(SiegeWarfare.engine_time(id))])
		var ar: String = Game.assault_block_reason(site_id)
		_state("assault", ar, "Storm the walls now" if bool(info["ready"]) else "Storm now - the wall still needs engines")
		_state("lift", "", "March the camp home")
	elif _mode == "defend":
		_state("sally", Game.sally_block_reason(site_id), "Charge the camp: burns its engines if you win")
		_state("oil", Game.oil_block_reason(site_id), "Kills part of the first wave at the gate")
		_state("archers", "", "Wall archers pick off camp soldiers but eat more grain")
		_state("repair", Game.repair_block_reason(site_id), "Masons close breaches (stone)")
		_state("aid", "" if Game.diplomacy.allies_of(Game.PLAYER_TOWN).size() > 0 else "You have no allies",
			"Ask your allies to send a relief army")


func _state(key: String, reason: String, tip: String) -> void:
	var b: Button = _btn.get(key)
	if b == null:
		return
	b.disabled = reason != ""
	b.tooltip_text = tip if reason == "" else reason

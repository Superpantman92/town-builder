extends Node3D
## Battle view: plays a BattleSim in real time with low-poly visuals, a HUD
## (counts, health bars, wall/gate HP), speed buttons 1x/2x/4x, Skip, and
## an end screen. Used for player battles (the world map is paused) and for
## the F8 Skirmish test.

signal closed

const SPEEDS: Array[float] = [1.0, 2.0, 4.0]
const RUST := Color(0.62, 0.32, 0.18)
const MAX_ARROWS := 256
const MAX_STONES := 32
const MAX_PUFFS := 40

const SKIRMISH_ARMIES: Array[Dictionary] = [
	{"name": "Footmen 20", "units": {"footman": 20}},
	{"name": "Spear wall 24", "units": {"footman": 8, "spearman": 16}},
	{"name": "Archers 24", "units": {"bowman": 16, "crossbowman": 8}},
	{"name": "Mixed 40", "units": {"footman": 14, "spearman": 10, "bowman": 10, "crossbowman": 6}},
	{"name": "Elite 30", "units": {"trained_footman": 12, "trained_spearman": 8, "skilled_bowman": 6, "skilled_arbalest": 4}},
	{"name": "Siege assault 46", "units": {"trained_footman": 24, "spearman": 10, "bowman": 8, "catapult": 3, "siege_engine": 1}},
	{"name": "Horde 60", "units": {"footman": 40, "bowman": 20}},
]
const SKIRMISH_FIELDS: Array[Dictionary] = [
	{"name": "Open road", "context": BattleSim.Context.ROAD, "wall": 0},
	{"name": "Town, Wall L2", "context": BattleSim.Context.TOWN_HOLD, "wall": 2},
	{"name": "Town, Wall L4", "context": BattleSim.Context.TOWN_HOLD, "wall": 4},
	{"name": "Raid, Wall L2", "context": BattleSim.Context.RAID, "wall": 2},
	{"name": "Fort (Wall L2)", "context": BattleSim.Context.FORT, "wall": 2},
]

var sim: BattleSim
var speed: float = 1.0
var from_game: bool = false
var ended: bool = false
var summary: Dictionary = {}
var _wall: Node3D
var _arrows: MultiMesh
var _stones: MultiMesh
var _puffs: Array[MeshInstance3D] = []
var _title: String = ""

@onready var camera_rig: Node3D = $CameraRig
@onready var soldier_layer: Node3D = $Soldiers
@onready var siege_layer: Node3D = $Siege
@onready var fx: Node3D = $Effects
@onready var hud: Control = $UI/HUD
@onready var att_label: Label = $UI/HUD/Box/Attackers
@onready var att_bar: ProgressBar = $UI/HUD/Box/AttackerBar
@onready var def_label: Label = $UI/HUD/Box/Defenders
@onready var def_bar: ProgressBar = $UI/HUD/Box/DefenderBar
@onready var info_label: Label = $UI/HUD/Box/Info
@onready var end_panel: PanelContainer = $UI/EndPanel
@onready var end_title: Label = $UI/EndPanel/Box/Title
@onready var end_text: Label = $UI/EndPanel/Box/Text
@onready var picker: PanelContainer = $UI/Skirmish
@onready var pick_att: OptionButton = $UI/Skirmish/Box/Attackers
@onready var pick_def: OptionButton = $UI/Skirmish/Box/Defenders
@onready var pick_field: OptionButton = $UI/Skirmish/Box/Field


func _ready() -> void:
	end_panel.hide()
	picker.hide()
	var ground: MeshInstance3D = MeshKit.box(self, Vector3(160, 0.2, 160), Vector3(0, -0.1, 0), Color(0.5, 0.39, 0.25))
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i: int in 40:
		var r := RandomNumberGenerator.new()
		r.seed = i
		MeshKit.box(self, Vector3(r.randf_range(2, 6), 0.05, r.randf_range(2, 6)), Vector3(r.randf_range(-60, 60), 0.01, r.randf_range(-60, 60)), Color(0.44, 0.34, 0.22), r.randf() * PI)
	_arrows = _projectile_mesh(_arrow_mesh(), MAX_ARROWS, Color(0.3, 0.22, 0.12))
	_stones = _projectile_mesh(_stone_mesh(), MAX_STONES, Palette.ROCK)
	for i: int in SPEEDS.size():
		($UI/HUD/Box.get_node("Speed%d" % i) as Button).pressed.connect(set_speed.bind(SPEEDS[i]))
	$UI/HUD/Box/Skip.pressed.connect(skip)
	$UI/EndPanel/Box/Continue.pressed.connect(close)
	$UI/Skirmish/Box/Fight.pressed.connect(_on_fight)
	$UI/Skirmish/Box/Cancel.pressed.connect(close)
	for a: Dictionary in SKIRMISH_ARMIES:
		pick_att.add_item(a["name"])
		pick_def.add_item(a["name"])
	for f: Dictionary in SKIRMISH_FIELDS:
		pick_field.add_item(f["name"])
	pick_att.select(3)
	pick_def.select(1)
	camera_rig.min_distance = 18.0
	camera_rig.max_distance = 140.0
	camera_rig.bounds = 60.0
	camera_rig.distance = 70.0
	camera_rig.yaw_deg = -20.0
	camera_rig.edge_pan = false
	camera_rig.focus(Vector3(0, 0, 4))
	($CameraRig/Camera3D as Camera3D).current = true


## Plays `p_sim`. `p_from_game` applies the result to the world when it ends.
func start(p_sim: BattleSim, title: String, attacker_color: Color, defender_color: Color, p_from_game: bool) -> void:
	sim = p_sim
	from_game = p_from_game
	ended = false
	_title = title
	picker.hide()
	end_panel.hide()
	hud.show()
	soldier_layer.setup(sim, attacker_color, defender_color)
	for c: Node in siege_layer.get_children():
		c.queue_free()
	for s: BattleSim.Soldier in sim.soldiers:
		if s.siege:
			var v: Node3D = (load("res://scenes/art/siege.tscn") as PackedScene).instantiate()
			siege_layer.add_child(v)
			v.build(s, attacker_color if s.team == BattleSim.ATTACKER else defender_color)
	if _wall != null:
		_wall.queue_free()
		_wall = null
	if sim.has_wall():
		_wall = (load("res://scenes/art/battle_wall.tscn") as PackedScene).instantiate()
		add_child(_wall)
		_wall.build(float(Defs.mil("wall_width")), sim.gate_half)
	set_speed(1.0)
	_update_hud()


## Opens the Skirmish picker (F8 / debug button).
func open_skirmish() -> void:
	hud.hide()
	end_panel.hide()
	picker.show()


func _on_fight() -> void:
	var field: Dictionary = SKIRMISH_FIELDS[pick_field.selected]
	var def_town: Town = Town.create_start("skirmish", "Skirmish", "warlord", RUST, false)
	def_town.levels["wall"] = int(field["wall"])
	var s: BattleSim = BattleSim.create(SKIRMISH_ARMIES[pick_att.selected]["units"], null,
		SKIRMISH_ARMIES[pick_def.selected]["units"], def_town, field["context"], randi())
	start(s, "Skirmish: %s" % field["name"], Color(0.2, 0.4, 0.85), RUST, false)


func set_speed(value: float) -> void:
	speed = value
	for i: int in SPEEDS.size():
		($UI/HUD/Box.get_node("Speed%d" % i) as Button).button_pressed = is_equal_approx(SPEEDS[i], value)


## Finishes the sim instantly.
func skip() -> void:
	if sim != null and not ended:
		sim.run_to_end()
		_on_end()


func close() -> void:
	closed.emit()


func _process(delta: float) -> void:
	if sim == null:
		return
	if not ended:
		sim.advance(delta * speed)
		if sim.finished:
			_on_end()
	_draw_projectiles()
	_spawn_impacts()
	if _wall != null:
		_wall.show_hp(sim.gate_hp / maxf(sim.gate_max_hp, 1.0), sim.wall_hp / maxf(sim.wall_max_hp, 1.0))
	_update_hud()


func _update_hud() -> void:
	if sim == null:
		return
	att_label.text = "Attackers %d" % sim.alive_count(BattleSim.ATTACKER)
	def_label.text = "Defenders %d" % sim.alive_count(BattleSim.DEFENDER)
	att_bar.value = sim.health_share(BattleSim.ATTACKER) * 100.0
	def_bar.value = sim.health_share(BattleSim.DEFENDER) * 100.0
	var info: String = "%s  %s" % [_title, Game.format_clock(sim.time)]
	if sim.has_wall():
		info += "  Wall %d/%d  Gate %d/%d" % [roundi(sim.wall_hp), roundi(sim.wall_max_hp), roundi(maxf(sim.gate_hp, 0.0)), roundi(sim.gate_max_hp)]
	if sim.context == BattleSim.Context.RAID and sim.has_wall():
		info += "  Plunder %ds" % maxi(0, ceili(sim.plunder_time - sim.time))
	info_label.text = info


func _on_end() -> void:
	ended = true
	if from_game:
		summary = Game.finish_battle()
		# Keep the world paused behind the end screen until Continue.
		Game.paused = true
	var r: BattleResult = sim.result()
	end_title.text = "%s wins" % ("Attacker" if r.attacker_won else "Defender")
	end_text.text = result_text(r, summary)
	end_panel.show()


## End screen body: casualties per unit type per side, loot, burned, captured.
static func result_text(r: BattleResult, p_summary: Dictionary) -> String:
	var lines: PackedStringArray = []
	lines.append("Attacker lost: %s" % _units_text(r.attacker_losses))
	lines.append("Attacker left: %s" % _units_text(r.attacker_survivors))
	lines.append("Defender lost: %s" % _units_text(r.defender_losses))
	lines.append("Defender left: %s" % _units_text(r.defender_survivors))
	if r.gate_damage > 0.0 or r.wall_damage > 0.0:
		lines.append("Gate damage %d%s, wall damage %d" % [roundi(r.gate_damage), " (breached)" if r.gate_breached else "", roundi(r.wall_damage)])
	if r.note != "":
		lines.append(r.note)
	var loot: Dictionary = p_summary.get("loot", {})
	if not loot.is_empty():
		var parts: PackedStringArray = []
		for k: String in Defs.RESOURCE_IDS:
			if float(loot.get(k, 0.0)) > 0.0:
				parts.append("%d %s" % [int(loot[k]), k])
		lines.append("Loot: " + ", ".join(parts))
	if int(p_summary.get("burned", 0)) > 0:
		lines.append("Fields burned: %d" % int(p_summary["burned"]))
	if bool(p_summary.get("captured", false)):
		lines.append("Town captured!")
	var friendly: int = 0
	for k: Dictionary in r.kills:
		if bool(k["friendly"]):
			friendly += 1
	if friendly > 0:
		lines.append("Friendly-fire kills: %d" % friendly)
	lines.append("Battle time %s" % Game.format_clock(r.duration))
	return "\n".join(lines)


static func _units_text(d: Dictionary) -> String:
	var parts: PackedStringArray = []
	for u: String in Defs.unit_order:
		if int(d.get(u, 0)) > 0:
			parts.append("%d %s" % [int(d[u]), Defs.unit(u)["name"]])
	return "none" if parts.is_empty() else ", ".join(parts)


# --- Projectiles and effects -----------------------------------------------

func _projectile_mesh(mesh: Mesh, count: int, color: Color) -> MultiMesh:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	mmi.multimesh = mm
	mmi.material_override = MeshKit.material(color)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(mmi)
	return mm


static func _arrow_mesh() -> Mesh:
	var b := BoxMesh.new()
	b.size = Vector3(0.06, 0.06, 0.9)
	return b


static func _stone_mesh() -> Mesh:
	var s := SphereMesh.new()
	s.radius = 0.35
	s.height = 0.6
	s.radial_segments = 6
	s.rings = 3
	return s


## Point on the arc of projectile `p` at progress `k`.
static func arc_point(p: BattleSim.Projectile, k: float) -> Vector3:
	var a := Vector3(p.from.x, 1.3 + (3.0 if p.from_wall else 0.0), -p.from.y)
	var b := Vector3(p.to.x, 0.4, -p.to.y)
	var dist: float = p.from.distance_to(p.to)
	var h: float = dist * (0.3 if p.kind == "stone" else 0.15)
	var pos: Vector3 = a.lerp(b, k)
	pos.y += h * 4.0 * k * (1.0 - k)
	return pos


func _draw_projectiles() -> void:
	var na: int = 0
	var ns: int = 0
	for p: BattleSim.Projectile in sim.projectiles:
		var k: float = p.progress()
		var pos: Vector3 = arc_point(p, k)
		var ahead: Vector3 = arc_point(p, minf(k + 0.05, 1.0))
		var xf := Transform3D(Basis.IDENTITY, pos)
		if ahead.distance_squared_to(pos) > 0.0001:
			xf = xf.looking_at(ahead, Vector3.UP)
		if p.kind == "stone":
			if ns < MAX_STONES:
				_stones.set_instance_transform(ns, xf)
				ns += 1
		elif na < MAX_ARROWS:
			_arrows.set_instance_transform(na, xf)
			na += 1
	_arrows.visible_instance_count = na
	_stones.visible_instance_count = ns


func _spawn_impacts() -> void:
	for im: Dictionary in sim.impacts:
		var kind: String = im["kind"]
		if kind == "arrow" or kind == "bolt":
			continue
		var pos: Vector2 = im["pos"]
		var color: Color = Color(0.78, 0.76, 0.7)
		var size: float = 1.6
		var y: float = 0.5
		if kind == "wall_hit":
			color = Color(1.0, 0.55, 0.15)
			size = 0.9
			y = 2.0
		elif kind == "gate_broken":
			size = 4.0
		_puff(Vector3(pos.x, y, -pos.y), color, size)
	sim.impacts.clear()


func _puff(at: Vector3, color: Color, size: float) -> void:
	if _puffs.size() >= MAX_PUFFS:
		return
	var mi: MeshInstance3D = MeshKit.sphere(fx, 0.5, at, color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puffs.append(mi)
	var tw: Tween = create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * size * 2.0, 0.6).from(Vector3.ONE * 0.3)
	tw.parallel().tween_property(mi, "position:y", at.y + 1.2, 0.6)
	tw.tween_callback(func() -> void:
		_puffs.erase(mi)
		mi.queue_free())

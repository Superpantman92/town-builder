class_name WonderLayer
extends Node3D
## Issue #195: procedural low-poly wonders next to the towns that build them,
## in the MeshKit primitive style. A project shows as a rising, scaffolded
## model (height follows its progress) so every lord can watch it grow; a
## finished wonder stands complete with its holder's banner.

const OFFSET := 44.0
var _nodes: Dictionary = {}
var _signature: String = ""
var _refresh_left: float = 0.0


func _ready() -> void:
	name = "WonderLayer"
	Game.late_game_changed.connect(refresh)
	Game.site_captured.connect(func(_s: String, _o: String) -> void: refresh())
	refresh()


func _exit_tree() -> void:
	if Game.late_game_changed.is_connected(refresh):
		Game.late_game_changed.disconnect(refresh)


func _process(delta: float) -> void:
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = 2.0
		refresh()


## [{"wonder", "town", "progress", "owner", "done"}] for every wonder on the map.
static func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lg: LateGame = Game.late_game
	for w: String in lg.built:
		var t: Town = Game.town(String(lg.built[w]))
		out.append({"wonder": w, "town": String(lg.built[w]), "progress": 1.0, "owner": t.owner if t != null else "", "done": true})
	for p: Dictionary in lg.projects:
		out.append({"wonder": String(p["wonder"]), "town": String(p["town"]), "progress": LateGame.progress(p, Game.clock),
			"owner": String(p["owner"]), "done": false})
	return out


func refresh() -> void:
	var list: Array[Dictionary] = entries()
	var sig: PackedStringArray = []
	for e: Dictionary in list:
		sig.append("%s@%s:%d:%s" % [e["wonder"], e["town"], roundi(float(e["progress"]) * 10.0), e["owner"]])
	var joined: String = "|".join(sig)
	if joined == _signature:
		return
	_signature = joined
	for k: String in _nodes:
		(_nodes[k] as Node3D).queue_free()
	_nodes.clear()
	for e: Dictionary in list:
		if not Game.roads.nodes.has(String(e["town"])):
			continue
		var at: Vector3 = Game.roads.position_of(String(e["town"]))
		var dir: Vector3 = (-at).normalized() if at.length() > 1.0 else Vector3(0, 0, 1)
		var root := build_model(String(e["wonder"]), float(e["progress"]), bool(e["done"]), MapOverlay.owner_color(String(e["owner"])))
		root.position = at + dir * OFFSET
		root.rotation.y = atan2(dir.x, dir.z)
		add_child(root)
		_nodes["%s@%s" % [e["wonder"], e["town"]]] = root


## The wonder model; unfinished ones rise with `progress` inside scaffolding.
static func build_model(wonder: String, progress: float, done: bool, banner: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Wonder_%s" % wonder
	var body := Node3D.new()
	root.add_child(body)
	MeshKit.box(root, Vector3(16, 0.3, 14), Vector3(0, 0.15, 0), Palette.STONE_DARK)
	match wonder:
		"cathedral":
			MeshKit.box(body, Vector3(6, 6, 11), Vector3(0, 3, 0), Palette.PLASTER)
			MeshKit.roof(body, Vector3(6.6, 3, 11.4), Vector3(0, 6, 0), Palette.STONE_DARK)
			MeshKit.box(body, Vector3(3.4, 12, 3.4), Vector3(0, 6, -6.5), Palette.STONE)
			MeshKit.cone(body, 2.4, 6, Vector3(0, 12, -6.5), Palette.STONE_DARK, 8)
			MeshKit.sphere(body, 0.9, Vector3(0, 4.5, 5.6), Color(0.35, 0.45, 0.85))
		"market_hall":
			MeshKit.box(body, Vector3(13, 1.0, 7), Vector3(0, 0.5, 0), Palette.STONE)
			for i: int in 6:
				for side: float in [-3.0, 3.0]:
					MeshKit.cylinder(body, 0.35, 4.0, Vector3(-5.5 + i * 2.2, 3.0, side), Palette.PLASTER, 6)
			MeshKit.box(body, Vector3(13.4, 1.2, 7.4), Vector3(0, 5.6, 0), Palette.TIMBER)
			MeshKit.roof(body, Vector3(14, 3, 8), Vector3(0, 6.2, 0), Palette.ROOF_ORANGE, PI / 2.0)
			MeshKit.box(body, Vector3(2.2, 4.5, 2.2), Vector3(0, 9.4, 0), Palette.PLASTER)
			MeshKit.cone(body, 1.7, 2.6, Vector3(0, 11.6, 0), Palette.ROOF_TILE, 4)
		_:
			MeshKit.box(body, Vector3(7, 9, 7), Vector3(0, 4.5, 0), Palette.STONE)
			for x: float in [-4.5, 4.5]:
				for z: float in [-4.5, 4.5]:
					MeshKit.cylinder(body, 1.5, 11, Vector3(x, 5.5, z), Palette.STONE_DARK, 8)
					MeshKit.cone(body, 1.9, 3, Vector3(x, 11, z), Palette.ROOF_TILE, 8)
			for i: int in 4:
				MeshKit.box(body, Vector3(1.0, 1.2, 1.0), Vector3(-2.5 + i * 1.66, 9.6, 3.5), Palette.STONE)
	if done:
		MeshKit.banner(root, Vector3(6.5, 0.3, 5.5), banner, 7.0)
		return root
	# Under construction: the model rises out of the ground inside scaffolding.
	body.scale = Vector3(1, clampf(progress, 0.12, 1.0), 1)
	var h: float = 12.0 * clampf(progress + 0.15, 0.25, 1.0)
	for x: float in [-6.5, 6.5]:
		for z: float in [-5.5, 5.5]:
			MeshKit.box(root, Vector3(0.3, h, 0.3), Vector3(x, h * 0.5, z), Palette.TIMBER)
	for y: float in [h * 0.5, h]:
		MeshKit.box(root, Vector3(13.3, 0.25, 0.25), Vector3(0, y, 5.5), Palette.WOOD_DARK)
		MeshKit.box(root, Vector3(13.3, 0.25, 0.25), Vector3(0, y, -5.5), Palette.WOOD_DARK)
	MeshKit.banner(root, Vector3(6.5, 0.3, 5.5), banner, 4.0)
	return root

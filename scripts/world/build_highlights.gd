extends Node3D
## Build mode on the map (issue #139): glowing plot markers on the managed
## town. Inside-the-walls plots get a warm gold square, outside field plots a
## green ring; plots past the Town Hall cap show a dim red marker; built plots
## show nothing. The hovered plot lifts and brightens. Visual only: MatchUI
## owns the mode and main.gd routes the clicks.

const TownVisual := preload("res://scripts/world/town_visual.gd")

## Town whose plots are marked ("" = hidden).
var town_id: String = ""
## Plot under the mouse, or -1.
var hover_index: int = -1
## index -> {"root": Node3D, "mat": StandardMaterial3D, "state": String}.
var markers: Dictionary = {}
var _site: Node3D
var _time: float = 0.0


func _ready() -> void:
	name = "BuildHighlights"
	Game.build_started.connect(func(id: String, _target: String) -> void: _on_town_changed(id))
	Game.build_finished.connect(func(id: String, _target: String, _level: int) -> void: _on_town_changed(id))
	Game.fields_changed.connect(_on_town_changed)
	set_process(false)


## Shows markers on `id`'s plots; `site` is its map node (plot_pos is local).
func show_for(id: String, site: Node3D) -> void:
	town_id = id
	_site = site
	hover_index = -1
	rebuild()
	set_process(true)


func clear() -> void:
	town_id = ""
	hover_index = -1
	for c: Node in get_children():
		c.queue_free()
	markers.clear()
	set_process(false)


func active() -> bool:
	return town_id != ""


## "open" (empty, buildable), "locked" (empty, over the plot cap) or "taken".
static func plot_state(t: Town, i: int) -> String:
	if t.plots[i]["building"] != "":
		return "taken"
	return "locked" if t.plots_used() >= t.plot_cap() else "open"


func set_hover(index: int) -> void:
	if index == hover_index:
		return
	hover_index = index


func _on_town_changed(id: String) -> void:
	if id == town_id and active():
		rebuild()


func rebuild() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	markers.clear()
	var t: Town = Game.town(town_id)
	if t == null or _site == null:
		return
	for i: int in t.plots.size():
		var state: String = plot_state(t, i)
		if state == "taken":
			continue
		markers[i] = _make_marker(t, i, state)


func _make_marker(t: Town, i: int, state: String) -> Dictionary:
	var inside: bool = bool(t.plots[i]["inside"])
	var root := Node3D.new()
	root.name = "Plot%d" % i
	add_child(root)
	root.global_transform = _site.global_transform * Transform3D(Basis(Vector3.UP, TownVisual.plot_angle(t, i)), TownVisual.plot_pos(t, i))
	var color: Color = UiTheme.ZONE_LOCKED if state == "locked" else (UiTheme.ZONE_INSIDE if inside else UiTheme.ZONE_OUTSIDE)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color, 0.85)
	var fill_mat: StandardMaterial3D = mat.duplicate()
	fill_mat.albedo_color = Color(color, 0.18)
	if inside:
		# A square frame of four bars around the pad, plus a soft fill.
		var w: float = 3.4
		var d: float = 3.0
		for side: Array in [[Vector3(w, 0.12, 0.22), Vector3(0, 0.2, d / 2.0)], [Vector3(w, 0.12, 0.22), Vector3(0, 0.2, -d / 2.0)],
				[Vector3(0.22, 0.12, d), Vector3(w / 2.0, 0.2, 0)], [Vector3(0.22, 0.12, d), Vector3(-w / 2.0, 0.2, 0)]]:
			_bar(root, side[0], side[1], mat)
		_bar(root, Vector3(w, 0.02, d), Vector3(0, 0.16, 0), fill_mat)
	else:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 3.9
		torus.outer_radius = 4.3
		torus.rings = 32
		torus.ring_segments = 4
		ring.mesh = torus
		ring.scale = Vector3(1.0, 0.25, 1.0)
		ring.position.y = 0.25
		ring.material_override = mat
		ring.layers = WorldDetail.HUD_LAYER
		root.add_child(ring)
		var disc := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 3.9
		cyl.bottom_radius = 3.9
		cyl.height = 0.02
		cyl.radial_segments = 24
		disc.mesh = cyl
		disc.position.y = 0.17
		disc.material_override = fill_mat
		disc.layers = WorldDetail.HUD_LAYER
		root.add_child(disc)
	var gem: MeshInstance3D = null
	if state == "open":
		# A small floating diamond reads as "place here" from far out.
		gem = MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.9, 1.1, 0.9)
		gem.mesh = prism
		gem.rotation.z = PI
		gem.position.y = 2.6 if inside else 3.2
		gem.material_override = mat
		gem.layers = WorldDetail.HUD_LAYER
		root.add_child(gem)
	return {"root": root, "mat": mat, "fill": fill_mat, "state": state, "inside": inside, "gem": gem,
		"scale": root.scale}


static func _bar(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	m.mesh = box
	m.position = pos
	m.material_override = mat
	m.layers = WorldDetail.HUD_LAYER
	parent.add_child(m)


func _process(delta: float) -> void:
	# A handful of markers, one shared pulse: cheap enough for the web build.
	_time += delta
	var pulse: float = 0.5 + 0.5 * sin(_time * 4.0)
	for i: int in markers:
		var m: Dictionary = markers[i]
		var hovered: bool = i == hover_index
		var root: Node3D = m["root"]
		var target: float = 1.12 if hovered else 1.0
		root.scale = root.scale.lerp((m["scale"] as Vector3) * target, minf(1.0, delta * 12.0))
		var mat: StandardMaterial3D = m["mat"]
		var base: float = 0.55 if m["state"] == "locked" else 0.65
		mat.albedo_color.a = 1.0 if hovered else base + 0.3 * pulse
		(m["fill"] as StandardMaterial3D).albedo_color.a = 0.38 if hovered else 0.12 + 0.08 * pulse
		var gem: MeshInstance3D = m["gem"]
		if gem != null:
			gem.position.y = (2.6 if m["inside"] else 3.2) + 0.25 * sin(_time * 2.5 + float(i))
			gem.rotation.y = _time * 1.5

class_name SiegeCampLayer
extends Node3D
## Issue #212: siege camps on the 3D map. Each invested site the player can
## see gets a ring of owner-tinted tents and a banner outside its gate, plus
## a small engine frame per finished siege engine. Rebuilt twice a second
## from `Game.sieges`.

const SYNC_S := 0.5

var _camps: Dictionary = {}
var _timer: float = 0.0


func _ready() -> void:
	name = "SiegeCampLayer"
	sync()


func _process(delta: float) -> void:
	_timer += delta
	if _timer < SYNC_S:
		return
	_timer = 0.0
	sync()


## Number of camps drawn (tests).
func camp_count() -> int:
	return _camps.size()


func sync() -> void:
	var seen: Dictionary = {}
	for site_id: String in Game.sieges.camps:
		var c: Dictionary = Game.sieges.camps[site_id]
		var t: Town = Game.site(site_id)
		if t == null or not _visible(c, t):
			continue
		var key: String = "%s|%s|%d" % [site_id, String(c["owner"]), _engine_total(c)]
		seen[site_id] = true
		if _camps.has(site_id) and String((_camps[site_id] as Node3D).get_meta("key", "")) == key:
			continue
		if _camps.has(site_id):
			(_camps[site_id] as Node3D).queue_free()
		var n: Node3D = _build(c, t)
		n.set_meta("key", key)
		add_child(n)
		_camps[site_id] = n
	for id: String in _camps.keys():
		if not seen.has(id):
			(_camps[id] as Node3D).queue_free()
			_camps.erase(id)


func _engine_total(c: Dictionary) -> int:
	var n: int = 0
	for k: String in c["engines"]:
		n += int(c["engines"][k])
	return n


func _visible(c: Dictionary, t: Town) -> bool:
	if String(c["owner"]) == Game.PLAYER_TOWN or t.owner == Game.PLAYER_TOWN:
		return true
	for id: Variant in c["armies"]:
		var a: Army = Game.army(int(id))
		if a != null and Game.army_visible(a, Game.PLAYER_TOWN):
			return true
	return false


func _build(c: Dictionary, t: Town) -> Node3D:
	var root := Node3D.new()
	root.name = "Camp_" + t.id
	var at: Vector3 = Game.camp_position(t, 0)
	var home: Town = Game.town(Game.army(int(c["armies"][0])).origin) if not (c["armies"] as Array).is_empty() and Game.army(int(c["armies"][0])) != null else null
	var tint: Color = home.color if home != null else Color(0.6, 0.2, 0.2)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = tint.lerp(Color(0.92, 0.88, 0.78), 0.45)
	for i: int in 5:
		var ang: float = TAU * float(i) / 5.0
		var tent := MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.top_radius = 0.0
		m.bottom_radius = 1.6
		m.height = 2.2
		m.radial_segments = 6
		tent.mesh = m
		tent.material_override = cloth
		tent.position = at + Vector3(cos(ang), 0.0, sin(ang)) * 4.5 + Vector3(0, 1.1, 0)
		root.add_child(tent)
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.08
	pm.bottom_radius = 0.08
	pm.height = 5.0
	pole.mesh = pm
	pole.position = at + Vector3(0, 2.5, 0)
	root.add_child(pole)
	var flag := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(1.6, 1.0, 0.05)
	flag.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = tint
	flag.material_override = fmat
	flag.position = at + Vector3(0.85, 4.4, 0)
	root.add_child(flag)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.3, 0.16)
	var k: int = 0
	for id: String in SiegeWarfare.ENGINES:
		if int((c["engines"] as Dictionary).get(id, 0)) <= 0:
			continue
		var frame := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.2, 3.0 if id == "tower" else 1.2, 2.0 if id == "ram" else 1.2)
		frame.mesh = bm
		frame.material_override = wood
		frame.position = at + Vector3(-6.0 + 3.0 * k, bm.size.y * 0.5, 6.5)
		frame.name = "Engine_" + id
		root.add_child(frame)
		k += 1
	return root

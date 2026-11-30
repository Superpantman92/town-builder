extends GutTest
## Buildings use a mapped model when one exists, with the town's flag on its
## FlagTop marker, and fall back to primitives otherwise.

const BUILDING_SCENE := preload("res://scenes/art/building.tscn")
const FIELD_SCENE := preload("res://scenes/art/field_plot.tscn")
const FORT_SCENE := preload("res://scenes/art/fort.tscn")
const TownVisual := preload("res://scripts/world/town_visual.gd")



func before_each() -> void:
	MapGen.set_forts_enabled(true)

func after_each() -> void:
	MapGen.set_forts_enabled(false)
	ModelLibrary.reload()


func _building(id: String, level: int, color: Color = Color.RED) -> Node3D:
	var b: Node3D = BUILDING_SCENE.instantiate()
	b.set("building_id", id)
	b.set("level", level)
	b.set("banner_color", color)
	add_child_autofree(b)
	return b


func _model_child(b: Node3D) -> Node3D:
	for c: Node in b.get_children():
		if c.has_meta("model_id"):
			return c as Node3D
	return null


func _field(id: String, burned: bool = false) -> Node3D:
	var field: Node3D = FIELD_SCENE.instantiate()
	field.set("field_type", id)
	field.set("burned", burned)
	add_child_autofree(field)
	return field


func _model_bounds(visual: Node3D, model: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	for mi: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = mi
		var local: AABB = visual.global_transform.affine_inverse() * mesh_instance.global_transform * mesh_instance.get_aabb()
		bounds = local if first else bounds.merge(local)
		first = false
	return bounds


func test_town_hall_model_is_mapped_and_imports() -> void:
	assert_true(ModelLibrary.has_model("bld_town_hall"))


func test_town_hall_uses_the_model_with_a_team_flag_on_its_pole() -> void:
	var b: Node3D = _building("town_hall", 1, Color(0.1, 0.2, 0.9))
	var model: Node3D = _model_child(b)
	assert_not_null(model, "The Town Hall model replaces the primitive")
	var flag_top: Node3D = model.find_child("FlagTop", true, false) as Node3D
	assert_not_null(flag_top)
	var flags: Array = []
	for c: Node in b.get_children():
		if c is MeshInstance3D:
			flags.append(c)
	assert_eq(flags.size(), 1, "Only the flag cloth is added next to the model")
	var flag: MeshInstance3D = flags[0]
	var top: Vector3 = model.transform * flag_top.position
	assert_lt(flag.position.distance_to(top), 1.2, "The flag hangs from the model's pole")
	assert_gt(top.y, 6.0, "The pole is above the roof")


func test_model_sits_on_the_ground_and_fits_the_footprint() -> void:
	var b: Node3D = _building("town_hall", 1)
	var box: AABB = _model_bounds(b, _model_child(b))
	assert_almost_eq(box.position.y, 0.0, 0.1, "Origin at the base")
	assert_lt(box.size.x, 6.0)
	assert_lt(box.size.z, 6.0)
	assert_almost_eq(box.get_center().x, 0.0, 0.3, "Centred on the footprint")
	assert_almost_eq(box.get_center().z, 0.0, 0.3, "Centred on the footprint")


func test_production_models_fit_their_pads() -> void:
	for id: String in ["woodcutter", "quarry", "iron_mine", "farm"]:
		var field: Node3D = _field(id)
		_assert_model_footprint(field, id, 7.0)


func test_economic_models_fit_inside_plots() -> void:
	for id: String in ["sawmill", "stonemason", "foundry", "mill"]:
		var building: Node3D = _building(id, 1)
		_assert_model_footprint(building, id, 5.0)


func _assert_model_footprint(visual: Node3D, id: String, max_size: float) -> void:
	var model: Node3D = _model_child(visual)
	assert_not_null(model, id + " uses the imported model")
	if model == null:
		return
	assert_eq(model.get_meta("model_id"), "bld_" + id)
	var bounds: AABB = _model_bounds(visual, model)
	assert_gt(bounds.get_volume(), 0.0, id + " has geometry")
	assert_almost_eq(bounds.position.y, 0.0, 0.05, id + " sits on the ground")
	assert_lte(bounds.size.x, max_size, id + " fits the plot width")
	assert_lte(bounds.size.z, max_size, id + " fits the plot depth")
	assert_almost_eq(bounds.get_center().x, 0.0, 0.25, id + " is centred on X")
	assert_almost_eq(bounds.get_center().z, 0.0, 0.25, id + " is centred on Z")


func test_burned_plot_uses_the_fire_fallback() -> void:
	var field: Node3D = _field("farm", true)
	assert_true(ModelLibrary.has_model("bld_farm"))
	assert_null(_model_child(field))
	var fire: PlotFire = field.get("fire")
	assert_not_null(fire, "Burned plots keep their fire")
	assert_eq(fire.stage, "blaze", "a fresh burn blazes")
	for p: CPUParticles3D in [fire.flames, fire.smoke, fire.embers]:
		assert_true(p.emitting)
		assert_lte(p.amount, 20, "web-safe particle counts")
	assert_gt(field.get_child_count(), 3, "charred remains of the field")


func test_fire_settles_into_a_smoulder() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var fire := PlotFire.new()
	fire.age = PlotFire.BLAZE_SECONDS - 0.05
	parent.add_child(fire)
	assert_eq(fire.stage, "blaze")
	var blaze_flames: int = fire.flames.amount
	var blaze_smoke: int = fire.smoke.amount
	fire._process(0.1)
	assert_eq(fire.stage, "smoulder")
	assert_lt(fire.flames.amount, blaze_flames, "lower flames")
	assert_gt(fire.smoke.amount, blaze_smoke, "more smoke")
	var old := PlotFire.new()
	old.age = 600.0
	parent.add_child(old)
	assert_eq(old.stage, "smoulder", "a rebuilt old burn keeps smouldering")


func test_fire_lights_are_capped() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var lit: int = 0
	for i: int in PlotFire.MAX_LIGHTS + 4:
		var f := PlotFire.new()
		parent.add_child(f)
		if f.light != null:
			lit += 1
			assert_false(f.light.shadow_enabled)
	assert_lte(lit, PlotFire.MAX_LIGHTS, "many burning fields never add many lights")


func test_missing_production_model_uses_primitives() -> void:
	ModelLibrary.set_model("bld_woodcutter", "res://assets/models/does_not_exist.glb")
	var field: Node3D = _field("woodcutter")
	assert_null(_model_child(field))
	assert_gt(field.get_child_count(), 2, "The clearing and trees still spawn")


func test_gate_model_scales_to_the_door_opening() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var gate: Node3D = TownVisual.make_gate(false, 4.0)
	parent.add_child(gate)
	assert_eq(gate.get_meta("model_id", ""), "wall_gate")
	var bounds: AABB = _model_bounds(parent, gate)
	assert_almost_eq(bounds.position.y, 0.0, 0.01)
	assert_almost_eq(bounds.size.y, 4.0, 0.01)


func test_fort_replaces_the_gate_when_breached() -> void:
	Game.new_game(3)
	var site: Town = Game.site("fort_west")
	var previous_breach: String = site.breach
	site.breach = ""
	var fort: Node3D = FORT_SCENE.instantiate()
	fort.set("fort_id", "fort_west")
	add_child_autofree(fort)
	assert_eq(fort.get_node("Gate").get_meta("model_id", ""), "wall_gate")
	site.breach = "gate"
	Game.walls_changed.emit("fort_west")
	assert_null(fort.get_node_or_null("Gate"), "The old gate is removed")
	assert_eq(fort.get_node("GateBroken").get_meta("model_id", ""), "wall_gate_broken")
	site.breach = previous_breach


func test_model_grows_with_level() -> void:
	var low: Node3D = _model_child(_building("town_hall", 1))
	var high: Node3D = _model_child(_building("town_hall", 4))
	assert_gt(high.scale.x, low.scale.x)


func test_unmapped_building_still_uses_primitives() -> void:
	ModelLibrary.set_model("bld_town_hall", "res://assets/models/does_not_exist.glb")
	var b: Node3D = _building("town_hall", 1)
	assert_null(_model_child(b))
	assert_gt(b.get_child_count(), 2, "Box, roof and banner primitives")

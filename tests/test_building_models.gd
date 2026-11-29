extends GutTest
## Buildings use a mapped model when one exists, with the town's flag on its
## FlagTop marker, and fall back to primitives otherwise.

const BUILDING_SCENE := preload("res://scenes/art/building.tscn")


func after_each() -> void:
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
	var box := AABB()
	var first := true
	for mi: Node in _model_child(b).find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var bb: AABB = b.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	assert_almost_eq(box.position.y, 0.0, 0.1, "Origin at the base")
	assert_lt(box.size.x, 6.0)
	assert_lt(box.size.z, 6.0)
	assert_almost_eq(box.get_center().x, 0.0, 0.3, "Centred on the footprint")
	assert_almost_eq(box.get_center().z, 0.0, 0.3, "Centred on the footprint")


func test_model_grows_with_level() -> void:
	var low: Node3D = _model_child(_building("town_hall", 1))
	var high: Node3D = _model_child(_building("town_hall", 4))
	assert_gt(high.scale.x, low.scale.x)


func test_unmapped_building_still_uses_primitives() -> void:
	ModelLibrary.set_model("bld_town_hall", "res://assets/models/does_not_exist.glb")
	var b: Node3D = _building("town_hall", 1)
	assert_null(_model_child(b))
	assert_gt(b.get_child_count(), 2, "Box, roof and banner primitives")

extends GutTest
## ModelLibrary drop-in: ids map to .glb files, missing ones fall back.

const DUMMY := "res://tests/fixtures/dummy_unit.glb"


func after_each() -> void:
	ModelLibrary.reload()


func _fallback() -> Node3D:
	var n := Node3D.new()
	n.name = "Primitive"
	return n


func test_models_json_has_the_spec_ids() -> void:
	for id: String in ["unit_footman", "bld_barracks_l1", "wall_segment", "wall_gate", "wall_gate_broken", "wall_breach", "field_wheat"]:
		assert_true(ModelLibrary.path_for(id).begins_with("res://assets/models/"), id)
		assert_true(ModelLibrary.path_for(id).ends_with(".glb"), id)


func test_every_unit_has_a_model_id() -> void:
	for u: String in Defs.units:
		assert_ne(ModelLibrary.path_for("unit_" + u), "", u)


func test_missing_model_falls_back_to_the_primitive() -> void:
	var n: Node3D = ModelLibrary.instance("unit_footman", _fallback)
	assert_eq(n.name, "Primitive")
	assert_eq(n.get_meta("model_fallback"), "unit_footman")
	n.free()
	var e: Node3D = ModelLibrary.instance("no_such_id")
	assert_not_null(e)
	e.free()


func test_pointing_an_id_at_a_dummy_glb_needs_no_code() -> void:
	assert_true(ResourceLoader.exists(DUMMY), "fixture imported")
	ModelLibrary.set_model("unit_footman", DUMMY)
	assert_true(ModelLibrary.has_model("unit_footman"))
	var n: Node3D = ModelLibrary.instance("unit_footman", _fallback)
	assert_ne(n.name, "Primitive")
	assert_eq(n.get_meta("model_id"), "unit_footman")
	n.free()


func test_mapping_file_swap() -> void:
	var path := "user://test_models.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"models": {"field_wheat": DUMMY}}))
	f.close()
	ModelLibrary.reload(path)
	assert_true(ModelLibrary.has_model("field_wheat"))
	assert_false(ModelLibrary.has_model("unit_footman"))

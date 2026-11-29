extends GutTest
## ModelLibrary drop-in: ids map to .glb files, missing ones fall back.

const DUMMY := "res://tests/fixtures/dummy_unit.glb"
const EngagementLayer := preload("res://scripts/world/engagement_layer.gd")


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


func test_defence_and_inner_plot_assets_are_imported() -> void:
	for id: String in ["wall_segment", "wall_tower", "wall_gate", "wall_gate_broken", "wall_breach",
			"bld_watchtower", "bld_barracks", "bld_archery_range", "bld_siege_workshop",
			"bld_blacksmith", "bld_market", "bld_embassy", "bld_storehouse", "field_wheat"]:
		assert_true(ModelLibrary.has_model(id), id)


func test_generated_models_share_the_vertex_colour_material() -> void:
	var palette: Material = preload("res://assets/models/lumbria_palette.tres")
	for id: String in ["bld_woodcutter", "bld_sawmill", "wall_segment"]:
		var model: Node3D = autofree(ModelLibrary.instance(id))
		var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
		assert_eq(meshes.size(), 1, id + " has one mesh")
		if meshes.size() != 1:
			continue
		var mesh: Mesh = (meshes[0] as MeshInstance3D).mesh
		assert_eq(mesh.get_surface_count(), 1, id + " has one surface")
		assert_eq(mesh.surface_get_material(0), palette, id + " uses the shared palette")
		var colours: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		assert_gt(colours.size(), 0, id + " carries vertex colours")


func test_missing_model_falls_back_to_the_primitive() -> void:
	ModelLibrary.set_model("unit_footman", "res://assets/models/does_not_exist.glb")
	var n: Node3D = ModelLibrary.instance("unit_footman", _fallback)
	assert_eq(n.name, "Primitive")
	assert_eq(n.get_meta("model_fallback"), "unit_footman")
	n.free()
	var e: Node3D = ModelLibrary.instance("no_such_id")
	assert_not_null(e)
	e.free()


func test_battle_models_are_single_surface_meshes_at_the_feet() -> void:
	for id: String in ["footman", "spearman", "bowman"]:
		var mesh: Mesh = EngagementLayer.unit_mesh(id)
		assert_true(mesh is ArrayMesh, id + " uses an imported mesh")
		assert_eq(mesh.get_surface_count(), 1, id + " keeps one battle surface")
		assert_almost_eq(mesh.get_aabb().position.y, 0.0, 0.01, id + " sits at the feet")
	assert_true(ModelLibrary.has_model("army_banner"))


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

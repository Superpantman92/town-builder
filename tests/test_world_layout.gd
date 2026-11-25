extends GutTest


func test_town_sites_form_an_even_ring_with_gates_facing_the_bank() -> void:
	assert_eq(LumbriaMap.WORLD_CENTRE, Vector3(0.0, 0.0, 85.0))
	var sites: Array[Dictionary] = LumbriaMap.TOWN_SITES
	assert_eq(sites.size(), 7)
	assert_eq(sites[0]["position"], Vector3(0.0, 2.2, 0.0))
	assert_eq(sites[0]["facing"], 0.0)
	var names: Array[String] = []
	for index: int in sites.size():
		var site: Dictionary = sites[index]
		var position: Vector3 = site["position"]
		var next_position: Vector3 = sites[(index + 1) % sites.size()]["position"]
		var radius: Vector3 = position - LumbriaMap.BANK_POSITION
		var next_radius: Vector3 = next_position - LumbriaMap.BANK_POSITION
		var facing: float = site["facing"]
		assert_almost_eq(radius.length(), 85.0, 0.001)
		assert_almost_eq(radius.signed_angle_to(next_radius, Vector3.DOWN), TAU / 7.0, 0.001)
		assert_true(Vector3.BACK.rotated(Vector3.UP, facing).is_equal_approx(-radius.normalized()))
		if index > 0:
			names.append(site["name"])
	assert_eq(names, ["Brackenmoor", "Highcairn", "Wyndlemere", "Fernhollow", "Stonebridge", "Corrowick"])

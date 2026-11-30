extends GutTest

const EngagementLayer := preload("res://scripts/world/engagement_layer.gd")
const ArmyVisual := preload("res://scripts/world/army_visual.gd")
const BuildingVisual := preload("res://scripts/world/building_visual.gd")

var _saved_quality: Settings.GraphicsQuality
var _saved_motion: bool


func before_each() -> void:
	_saved_quality = Settings.graphics_quality
	_saved_motion = Settings.reduce_motion
	Settings.graphics_quality = Settings.GraphicsQuality.HIGH
	Settings.reduce_motion = false
	Game.new_game(149)
	Game.paused = true
	Game.ai_enabled = false
	Game.has_view = false
	for id: String in Game.town_order:
		Game.town(id).units = {}


func after_each() -> void:
	Settings.graphics_quality = _saved_quality
	Settings.reduce_motion = _saved_motion
	Game.paused = false


func _layer() -> Node3D:
	var layer := EngagementLayer.new()
	layer.combat_fx_enabled = true
	add_child_autofree(layer)
	layer.set_process(false)
	return layer


func _army(owner: String, soldiers: Dictionary) -> Army:
	Town.add_units(Game.town(owner).units, soldiers)
	return Game.create_army(owner, soldiers)


func _fight(attacking: Dictionary, defending: Dictionary, attacker: String = "player",
		defender: String = "baron") -> Engagement:
	var a: Army = _army(attacker, attacking)
	var b: Army = _army(defender, defending)
	var at: Vector3 = Game.roads.position_of("exchange")
	return Game._start_engagement(a, at + Vector3.BACK * 8.0, b, at + Vector3.FORWARD * 8.0)


func _batch(fx: Node3D, label: String) -> MultiMesh:
	return (fx.get_node(label) as MultiMeshInstance3D).multimesh


func test_combat_models_import_with_shared_palette_and_military_flag() -> void:
	var palette: Material = preload("res://assets/models/lumbria_palette.tres")
	for model_id: String in ["unit_slinger", "unit_spearman", "unit_commander", "unit_catapult", "bld_military",
			"bld_military_l2", "bld_military_l3", "bld_military_l4"]:
		assert_eq(ModelLibrary.path_for(model_id), "res://assets/models/%s.glb" % model_id)
		assert_true(ModelLibrary.has_model(model_id), model_id)
		var model: Node3D = autofree(ModelLibrary.instance(model_id))
		var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
		assert_eq(meshes.size(), 1, model_id)
		if meshes.size() != 1:
			continue
		var mesh: Mesh = (meshes[0] as MeshInstance3D).mesh
		assert_eq(mesh.get_surface_count(), 1)
		assert_eq(mesh.surface_get_material(0), palette)
		assert_almost_eq(mesh.get_aabb().position.y, 0.0, 0.01)
		if model_id.begins_with("bld_military"):
			assert_not_null(model.find_child("FlagTop", true, false))
	for level: int in range(2, 5):
		assert_eq(BuildingVisual.model_for_level("military", level), "bld_military_l%d" % level)


func test_new_models_have_playable_fallbacks() -> void:
	for id: String in ["slinger", "spearman", "commander", "catapult"]:
		var model_id: String = "unit_" + id
		var path: String = ModelLibrary.path_for(model_id)
		ModelLibrary.set_model(model_id, "missing.glb")
		assert_true(EngagementLayer.unit_mesh(id) is BoxMesh, "%s battle fallback" % id)
		if id == "commander":
			var visual := ArmyVisual.new()
			add_child_autofree(visual)
			visual.sync(_army("player", {"footman": 3}))
			var marker: Node3D = visual.get_node("Column/Commander")
			assert_eq(marker.get_meta("model_fallback"), model_id)
			assert_gt(marker.get_child_count(), 0)
		ModelLibrary.set_model(model_id, path)
	var level4: String = ModelLibrary.path_for("bld_military_l4")
	ModelLibrary.set_model("bld_military_l4", "missing.glb")
	assert_eq(BuildingVisual.model_for_level("military", 4), "bld_military")
	ModelLibrary.set_model("bld_military_l4", level4)


func test_combat_tags_drive_distinct_pooled_impacts() -> void:
	var layer: Node3D = _layer()
	var e: Engagement = _fight({"footman": 2}, {"spearman": 2})
	var fx: CombatFx = layer.get_node("CombatFx")
	var at: Vector3 = e.center + Vector3.RIGHT * 2.0
	assert_eq(CombatFx.impact_for_tag(""), CombatFx.Impact.HIT)
	assert_eq(CombatFx.impact_for_tag("", true), CombatFx.Impact.COUNTER)
	assert_eq(CombatFx.impact_for_tag("counter"), CombatFx.Impact.COUNTER)
	assert_eq(CombatFx.impact_for_tag("volley"), CombatFx.Impact.VOLLEY)
	assert_eq(CombatFx.impact_for_tag("shield_wall"), CombatFx.Impact.SHIELD)
	assert_eq(CombatFx.impact_for_tag("resisted"), CombatFx.Impact.RESISTED)
	var attacker: int = e.sides[0][0].id
	var victim: int = e.sides[1][0].id
	Game.combat_hit.emit(e.id, attacker, victim, "footman", 10.0, true, "counter", at)
	Game.combat_hit.emit(e.id, attacker, victim, "bowman", 8.0, false, "volley", at)
	Game.combat_hit.emit(e.id, attacker, victim, "footman", 3.0, false, "shield_wall", at)
	Game.combat_hit.emit(e.id, attacker, victim, "bowman", 2.0, false, "resisted", at)
	Game.combat_casualty.emit(e.id, attacker, victim, "footman", "spearman", at)
	layer.sync()
	assert_eq(_batch(fx, "Sparks").visible_instance_count, 8)
	assert_eq(_batch(fx, "VolleyStreaks").visible_instance_count, 5)
	assert_eq(_batch(fx, "ShieldFlashes").visible_instance_count, 7)
	assert_eq(_batch(fx, "Dust").visible_instance_count, 5)
	assert_eq(fx._sparks.slots[0].origin, at + Vector3.UP)
	assert_almost_eq(fx._streaks.slots[0].velocity.normalized(), e.fwd, Vector3.ONE * 0.001)
	assert_gt(fx._flashes.slots[0].tint.b, fx._flashes.slots[0].tint.r)
	assert_almost_eq(fx._flashes.slots[5].tint.b, fx._flashes.slots[5].tint.r, 0.05)


func test_graphics_presets_scale_impacts_and_projectiles_in_the_same_pools() -> void:
	var layer: Node3D = _layer()
	var e: Engagement = _fight({"bowman": 2}, {"footman": 2})
	var fx: CombatFx = layer.get_node("CombatFx")
	var arrow_batch: MultiMesh = _batch(fx, "Projectiles_arrow")
	for i: int in CombatFx.PROJECTILE_CAP + 1:
		e.sim.launch(e.sim.soldiers[0], e.sim.soldiers[2])
	var counts: Array[int] = []
	for quality: Settings.GraphicsQuality in [Settings.GraphicsQuality.LOW, Settings.GraphicsQuality.MEDIUM,
			Settings.GraphicsQuality.HIGH]:
		Settings.graphics_quality = quality
		fx.clear_battle(e.id)
		Game.combat_hit.emit(e.id, e.sides[0][0].id, e.sides[1][0].id, "bowman", 8.0, false, "volley", e.center)
		layer.sync()
		counts.append(_batch(fx, "VolleyStreaks").visible_instance_count)
		assert_eq(arrow_batch.visible_instance_count, Settings.particle_count(CombatFx.PROJECTILE_CAP))
		assert_eq(arrow_batch.instance_count, CombatFx.PROJECTILE_CAP)
	assert_eq(counts, [2, 4, 5])
	Settings.reduce_motion = true
	layer.sync()
	assert_eq(_batch(fx, "VolleyStreaks").visible_instance_count, 0)
	assert_eq(arrow_batch.visible_instance_count, 0)


func test_projectiles_arc_and_keep_fixed_scene_capacity() -> void:
	var layer: Node3D = _layer()
	var e: Engagement = _fight({"bowman": 1}, {"footman": 1})
	var bow: BattleSim.Soldier = e.sim.soldiers[0]
	var target: BattleSim.Soldier = e.sim.soldiers[1]
	var first: BattleSim.Projectile
	for i: int in CombatFx.PROJECTILE_CAP + 11:
		var arrow: BattleSim.Projectile = e.sim.launch(bow, target)
		if i == 0:
			first = arrow
	var sling := BattleSim.Projectile.new()
	sling.kind = "stone"
	sling.shooter_unit = "slinger"
	sling.from = first.from
	sling.to = first.to
	sling.t = sling.duration * 0.5
	e.sim.projectiles.append(sling)
	layer.sync()
	var fx: CombatFx = layer.get_node("CombatFx")
	var arrows: MultiMesh = _batch(fx, "Projectiles_arrow")
	assert_eq(arrows.visible_instance_count, CombatFx.PROJECTILE_CAP)
	assert_eq(arrows.instance_count, CombatFx.PROJECTILE_CAP)
	assert_eq(_batch(fx, "Projectiles_sling").visible_instance_count, 1)
	assert_eq(_batch(fx, "Projectiles_stone").visible_instance_count, 0)
	var launch: Vector3 = CombatFx._flight(e, first, "arrow", 0.0).origin
	var apex: Vector3 = CombatFx._flight(e, first, "arrow", first.duration * 0.5).origin
	var land: Vector3 = CombatFx._flight(e, first, "arrow", first.duration).origin
	assert_gt(apex.y, maxf(launch.y, land.y), "arrows rise above their endpoints")
	# Issue #217: "far" for visuals is the camera distance (Game.view_far).
	Game.has_view = true
	Game.view_point = e.center + Vector3(5000, 0, 0)
	layer.sync()
	Game.has_view = false
	assert_eq(arrows.visible_instance_count, 0, "far battles release their visible projectiles")


func test_ranged_releases_trigger_their_own_cues_once() -> void:
	var layer: Node3D = _layer()
	var e: Engagement = _fight({"bowman": 2}, {"footman": 1})
	e.deploy_left = 0.0
	var bow: BattleSim.Soldier = e.sim.soldiers[0]
	var sling: BattleSim.Soldier = e.sim.soldiers[1]
	# Keep the bowman's longer reach so both shooters release on the same tick.
	sling.unit = "slinger"
	sling.projectile = "stone"
	for shooter: BattleSim.Soldier in [bow, sling]:
		shooter.pos.y = -9.0
		shooter.retarget_in = 0.0
		shooter.cooldown = 0.0
	var volleys: int = Sfx.arrow_volleys
	var whooshes: int = Sfx.sling_whooshes
	e.sim.step()
	layer.sync()
	layer.sync()
	assert_eq(Sfx.arrow_volleys, volleys + 1)
	assert_eq(Sfx.sling_whooshes, whooshes + 1)
	for soldier: BattleSim.Soldier in e.sim.soldiers:
		soldier.target = null


func test_live_hits_create_sparks_then_a_casualty_tips_and_fades() -> void:
	var layer: Node3D = _layer()
	var e: Engagement = _fight({"footman": 1}, {"footman": 2})
	e.deploy_left = 0.0
	var attacker: BattleSim.Soldier = e.sim.soldiers[0]
	var victim: BattleSim.Soldier = e.sim.soldiers[1]
	attacker.pos = Vector2(0, -0.65)
	victim.pos = Vector2(0, 0.65)
	attacker.retarget_in = 0.0
	attacker.cooldown = 0.0
	attacker.dmin = 1.0
	attacker.dmax = 1.0
	victim.cooldown = 100.0
	layer.sync()
	var clashes: int = Sfx.clashes
	e.sim.step()
	layer.sync()
	var fx: CombatFx = layer.get_node("CombatFx")
	var sparks: MultiMesh = _batch(fx, "Sparks")
	var dust: MultiMesh = _batch(fx, "Dust")
	assert_gt(sparks.visible_instance_count, 0, "the defender's hit registers even when it acts later in the tick")
	assert_gt(dust.visible_instance_count, 0, "close melee kicks up dust")
	assert_eq(Sfx.clashes, clashes + 1)
	if DisplayServer.get_name() != "headless":
		var group: MultiMesh = _batch(layer.get_node("Engagement%d" % e.id), "Units_1_footman")
		assert_gt(group.get_instance_color(0).g, group.get_instance_color(1).g, "the hit figure flashes pale")
	var count: int = sparks.visible_instance_count
	e.sim.step()
	layer.sync()
	assert_eq(sparks.visible_instance_count, count, "an old hit plays its effect once")
	attacker.cooldown = 0.0
	attacker.dmin = victim.hp * 4.0
	attacker.dmax = attacker.dmin
	e.sim.step()
	layer.sync()
	var body: MeshInstance3D = fx.get_node("Casualty0")
	assert_false(victim.alive)
	assert_true(body.visible)
	var upright: Vector3 = body.basis.y
	layer.sync(CombatFx.FALL_TIME + 0.4)
	assert_lt(absf(body.basis.y.dot(upright)), 0.1, "the casualty tips to the ground")
	assert_lt((body.material_override as StandardMaterial3D).albedo_color.a, 1.0)
	layer.sync(CombatFx.BODY_LIFETIME)
	assert_false(body.visible)
	assert_null(body.mesh, "the slot is free for reuse")
	for soldier: BattleSim.Soldier in e.sim.soldiers:
		soldier.target = null


func test_resolution_releases_the_battle_views_and_plays_win_and_loss_cues() -> void:
	var layer: Node3D = _layer()
	var fx: CombatFx = layer.get_node("CombatFx")
	for winner: int in 2:
		var e: Engagement = _fight({"footman": 1}, {"footman": 1})
		e.deploy_left = 0.0
		e.sim.soldiers[0].pos = Vector2(0, -0.65)
		e.sim.soldiers[1].pos = Vector2(0, 0.65)
		var killer: BattleSim.Soldier = e.sim.soldiers[winner]
		killer.retarget_in = 0.0
		killer.cooldown = 0.0
		killer.dmin = 1e6
		killer.dmax = 1e6
		layer.sync()
		var battle_view: Node = layer.get_node("Engagement%d" % e.id)
		var wins: int = Sfx.battle_wins
		var losses: int = Sfx.battle_losses
		Game.step(e.sim.tick + 0.001)
		layer.sync()
		assert_true(not Game.engagements.has(e))
		assert_null(layer.get_node_or_null("Engagement%d" % e.id))
		assert_eq(Sfx.battle_wins, wins + (1 if winner == BattleSim.ATTACKER else 0))
		assert_eq(Sfx.battle_losses, losses + (1 if winner == BattleSim.DEFENDER else 0))
		var flag: Node3D = fx.get_node("VictoryFlag0")
		assert_true(flag.visible)
		assert_gt(_batch(fx, "DefeatSmoke").visible_instance_count, 0)
		assert_true((fx.get_node("Casualty0") as Node3D).visible, "the final blow survives the battle view")
		layer.sync(CombatFx.FLAG_LIFETIME + 0.25)
		assert_false(flag.visible)
		assert_eq(_batch(fx, "DefeatSmoke").visible_instance_count, 0)
		assert_eq(_batch(fx, "Sparks").visible_instance_count, 0)
		assert_eq(_batch(fx, "Dust").visible_instance_count, 0)
		assert_eq(_batch(fx, "Projectiles_arrow").visible_instance_count, 0)
		await wait_process_frames(2)
		assert_false(is_instance_valid(battle_view), "the detached view is freed")
		# Free both the survivors and any recovering armies before starting again.
		for army: Army in Game.armies.duplicate():
			Game._remove_army(army)


func test_captured_player_garrison_still_gets_the_defeat_cue() -> void:
	_layer()
	var attacker: Army = _army("baron", {"footman": 50})
	attacker.mode = Army.Mode.CAPTURE
	var site: Town = Game.town("player")
	site.units = {"footman": 1}
	var e: Engagement = Game._start_siege(attacker, Game.town("baron"), site)
	e.sim.captured = true
	e.sim._finish(BattleSim.ATTACKER)
	var losses: int = Sfx.battle_losses
	Game._end_engagement(e)
	assert_eq(site.owner, "baron")
	assert_eq(Sfx.battle_losses, losses + 1, "the garrison's side survives the change of owner")


func test_fog_hides_projectiles_and_reclaims_effects() -> void:
	var layer: Node3D = _layer()
	var e: Engagement = _fight({"bowman": 1}, {"footman": 1}, "baron", "warlord")
	# As at the Exchange in a normal march, both rivals are outside base vision.
	for army: Army in e.active_armies():
		army.station("exchange")
	e.sim.launch(e.sim.soldiers[0], e.sim.soldiers[1])
	var fx: CombatFx = layer.get_node("CombatFx")
	var arrows: MultiMesh = _batch(fx, "Projectiles_arrow")
	layer.sync()
	assert_eq(arrows.visible_instance_count, 0)
	Game.player_town().set_level("watchtower", 3)
	layer.sync()
	assert_eq(arrows.visible_instance_count, 1)
	var battle_view: Node = layer.get_node("Engagement%d" % e.id)
	fx.dust(e.id, e.center, 8, 1.5)
	layer.sync()
	assert_gt(_batch(fx, "Dust").visible_instance_count, 0)
	Game.player_town().set_level("watchtower", 0)
	layer.sync()
	assert_eq(arrows.visible_instance_count, 0)
	assert_eq(_batch(fx, "Dust").visible_instance_count, 0)
	await wait_process_frames(2)
	assert_false(is_instance_valid(battle_view), "fog frees the detached view")


func test_particle_and_casualty_pools_stay_bounded() -> void:
	var layer: Node3D = _layer()
	var fx: CombatFx = layer.get_node("CombatFx")
	var starting_nodes: int = fx.get_child_count()
	var mesh: Mesh = EngagementLayer.unit_mesh("slinger")
	for i: int in CombatFx.DUST_CAP * 2:
		fx.dust(1, Vector3.ZERO, 4, 1.0)
		fx.hit(1, Vector3.ZERO)
		fx.fall(1, mesh, Vector3.ZERO, Basis.IDENTITY, Color.BLUE)
	layer.sync()
	assert_eq(_batch(fx, "Dust").visible_instance_count, CombatFx.DUST_CAP)
	assert_eq(_batch(fx, "Sparks").visible_instance_count, CombatFx.SPARK_CAP)
	assert_eq(fx.get_child_count(), starting_nodes + CombatFx.CASUALTY_CAP, "only the bounded casualty pool grows")


func test_tagged_bursts_cannot_overflow_the_new_pools() -> void:
	var layer: Node3D = _layer()
	var fx: CombatFx = layer.get_node("CombatFx")
	var e: Engagement = _fight({"footman": 1}, {"spearman": 1})
	var starting_nodes: int = fx.get_child_count()
	for frame: int in 3:
		for i: int in 60:
			Game.combat_hit.emit(e.id, e.sides[0][0].id, e.sides[1][0].id, "bowman", 8.0, false, "volley", e.center)
			Game.combat_hit.emit(e.id, e.sides[0][0].id, e.sides[1][0].id, "footman", 3.0, false, "shield_wall", e.center)
		layer.sync()
	assert_eq(_batch(fx, "VolleyStreaks").visible_instance_count, CombatFx.STREAK_CAP)
	assert_eq(_batch(fx, "ShieldFlashes").visible_instance_count, CombatFx.FLASH_CAP)
	assert_eq(fx.get_child_count(), starting_nodes)


func test_commander_fall_removes_the_mount_and_drops_a_pooled_banner() -> void:
	var layer: Node3D = _layer()
	var e: Engagement = _fight({"footman": 3}, {"footman": 2})
	layer.sync()
	var marker: MultiMesh = _batch(layer.get_node("Engagement%d" % e.id), "Units_0_commander")
	assert_eq(marker.visible_instance_count, 1)
	var guard: BattleSim.Soldier
	for s: BattleSim.Soldier in e.sim.soldiers:
		if s.team == 0 and s.bodyguard:
			guard = s
			break
	assert_not_null(guard)
	if guard == null:
		return
	var fx: CombatFx = layer.get_node("CombatFx")
	var banner: Node3D = fx.get_node("CommanderFlag0")
	e.sim._hurt(guard, guard.hp + 1.0, "footman", 1, e.sides[1][0].id)
	layer.sync()
	assert_eq(marker.visible_instance_count, 0)
	assert_true(banner.visible)
	assert_almost_eq(banner.rotation.x, 0.0, 0.001)
	layer.sync(CombatFx.FALL_TIME)
	assert_almost_eq(banner.rotation.x, PI * 0.5, 0.001)
	assert_gt(Sfx.commander_down_stream.data.size(), 0)
	layer.sync(CombatFx.FLAG_LIFETIME)
	assert_false(banner.visible)


func test_live_rout_leaves_dust_after_soldiers_turn_and_run() -> void:
	var layer: Node3D = _layer()
	var e: Engagement = _fight({"footman": 4, "spearman": 3}, {"footman": 2})
	var fx: CombatFx = layer.get_node("CombatFx")
	e.sim.rout_group(BattleSim.group_key(0, e.sides[0][0].id, "footman"))
	layer.sync()
	assert_eq(_batch(fx, "Dust").visible_instance_count, 6, "the rout starts with a ground puff")
	fx.clear_battle(e.id)
	var running: bool = false
	for frame: int in 13:
		e.sim.step()
		layer.sync(e.sim.tick)
		if _batch(fx, "Dust").visible_instance_count > 0:
			running = true
	assert_true(running, "scattered fleeing soldiers leave a dust trail")
	for s: BattleSim.Soldier in e.sim.soldiers:
		s.target = null


func test_restore_rebuilds_the_view_and_clears_transient_impacts() -> void:
	var layer: Node3D = _layer()
	var e: Engagement = _fight({"spearman": 2}, {"footman": 2})
	layer.sync()
	var fx: CombatFx = layer.get_node("CombatFx")
	var original: Node3D = layer.get_node("Engagement%d" % e.id)
	var snap: Dictionary = SaveGame.snapshot(Game)
	Game.combat_hit.emit(e.id, e.sides[0][0].id, e.sides[1][0].id, "spearman", 10.0, true, "counter", e.center)
	layer.sync()
	assert_gt(_batch(fx, "Sparks").visible_instance_count, 0)
	assert_eq(SaveGame.restore(Game, snap), "")
	layer.sync()
	assert_ne(layer.get_node("Engagement%d" % e.id), original)
	assert_eq(_batch(fx, "Sparks").visible_instance_count, 0)
	var restored: Engagement = Game.engagement(e.id)
	restored.sim.strike(restored.sim.soldiers[0], restored.sim.soldiers[2])
	layer.sync()
	assert_gt(_batch(fx, "Sparks").visible_instance_count, 0, "restored combat feeds the effects again")
	await wait_process_frames(2)
	assert_false(is_instance_valid(original))


func test_cues_have_samples_and_stay_silent_when_muted() -> void:
	var master: int = AudioServer.get_bus_index("Master")
	var was_muted: bool = AudioServer.is_bus_mute(master)
	AudioServer.set_bus_mute(master, true)
	var streams: Array[AudioStreamWAV] = [Sfx.clash_stream, Sfx.arrow_volley_stream, Sfx.sling_whoosh_stream,
			Sfx.battle_win_stream, Sfx.battle_lose_stream]
	for stream: AudioStreamWAV in streams:
		(Sfx._players[stream] as AudioStreamPlayer).stop()
	var before: Array[int] = [Sfx.clashes, Sfx.arrow_volleys, Sfx.sling_whooshes, Sfx.battle_wins, Sfx.battle_losses]
	Sfx.clash()
	Sfx.arrow_volley()
	Sfx.sling_whoosh()
	Sfx.battle_win()
	Sfx.battle_lose()
	var after: Array[int] = [Sfx.clashes, Sfx.arrow_volleys, Sfx.sling_whooshes, Sfx.battle_wins, Sfx.battle_losses]
	for i: int in before.size():
		assert_eq(after[i], before[i] + 1)
	for stream: AudioStreamWAV in streams:
		assert_gt(stream.data.size(), 0)
		assert_false((Sfx._players[stream] as AudioStreamPlayer).playing)
	AudioServer.set_bus_mute(master, was_muted)


func test_default_layer_keeps_battle_markers_in_headless_mode() -> void:
	var layer := EngagementLayer.new()
	add_child_autofree(layer)
	var e: Engagement = _fight({"bowman": 1}, {"footman": 1})
	layer.sync()
	assert_eq(layer.has_node("CombatFx"), DisplayServer.get_name() != "headless")
	assert_not_null(layer.get_node_or_null("Engagement%d" % e.id))


func test_army_column_poses_are_clock_driven_and_keep_the_figure_cap() -> void:
	var visual: Node3D = preload("res://scenes/art/army.tscn").instantiate()
	visual._animate = true
	visual.batch_columns = false
	add_child_autofree(visual)
	Game.player_town().stock["gold"] = 1000  # PR #141: raids cost gold to launch
	var army: Army = _army("player", {"footman": 240})
	visual.sync(army)
	var figure: Node3D = visual.get_node("Column").get_child(1)
	var idle: Transform3D = figure.transform
	visual.sync(army)
	assert_eq(figure.transform, idle, "same game clock gives the same pose")
	assert_true(Game.issue_order(army.id, Army.Order.RAID, "baron"))
	Game.step(0.17)
	visual.sync(army)
	assert_ne(figure.transform, idle)
	assert_eq(visual.get_node("Column").get_child_count(), ArmyVisual.MAX_FIGURES + 2)
	assert_true(visual.get_node("Column/Commander").visible)
	Settings.reduce_motion = true
	visual.sync(army)
	var steady: Transform3D = figure.transform
	Game.step(0.17)
	visual.sync(army)
	assert_eq(figure.transform, steady)


func test_combat_poses_differ_by_weapon() -> void:
	var s := BattleSim.Soldier.new()
	s.since_attack = 0.0
	var footman: Transform3D = UnitAnimator.combat(s, 1.0, 0.0)
	s.spear = true
	var spear: Transform3D = UnitAnimator.combat(s, 1.0, 0.0)
	s.ranged = true
	var bow: Transform3D = UnitAnimator.combat(s, 1.0, 0.0)
	s.unit = "slinger"
	var sling: Transform3D = UnitAnimator.combat(s, 1.0, 0.0)
	s.siege = true
	var catapult: Transform3D = UnitAnimator.combat(s, 1.0, 0.0)
	assert_gt(spear.origin.z, footman.origin.z)
	assert_lt(bow.origin.z, 0.0)
	assert_gt(sling.origin.z, 0.0)
	assert_lt(catapult.origin.z, bow.origin.z)


func test_poses_choose_roles_stances_and_the_rout_turn() -> void:
	var soldier := BattleSim.Soldier.new()
	assert_eq(UnitAnimator.state_for(soldier), UnitAnimator.State.MELEE)
	soldier.spear = true
	assert_eq(UnitAnimator.state_for(soldier), UnitAnimator.State.SPEAR)
	soldier.stance = "defensive"
	var state: UnitAnimator.State = UnitAnimator.state_for(soldier)
	assert_eq(state, UnitAnimator.State.BRACE)
	assert_lt(UnitAnimator.equipment_motion("spearman", state, Vector2.ZERO).r, -1.0)
	soldier.ranged = true
	assert_eq(UnitAnimator.state_for(soldier), UnitAnimator.State.ARCHER)
	soldier.role = "slinger"
	assert_eq(UnitAnimator.state_for(soldier), UnitAnimator.State.SLINGER)
	soldier.siege = true
	assert_eq(UnitAnimator.state_for(soldier), UnitAnimator.State.CATAPULT)
	soldier.moving = true
	assert_eq(UnitAnimator.state_for(soldier), UnitAnimator.State.MARCH)
	soldier.retreating = true
	soldier.retreat_wait = float(Defs.mil("retreat_turn_time")) * 0.5
	assert_eq(UnitAnimator.state_for(soldier), UnitAnimator.State.ROUT)
	assert_almost_eq(UnitAnimator.facing(soldier, 0.0, true).dot(soldier.retreat_dir), 0.0, 0.001)
	assert_eq(UnitAnimator.facing(soldier, 0.0, false), soldier.facing)


func test_articulated_meshes_carry_the_weights_for_the_shared_shader() -> void:
	for unit: String in ["slinger", "spearman", "bowman", "catapult"]:
		var mesh: Mesh = EngagementLayer.unit_mesh(unit)
		var weights: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		assert_true(weights.has(Vector2(0, 1)), "%s carries stationary vertices" % unit)
		assert_true(weights.has(Vector2(1, 1)), "%s carries articulated vertices" % unit)
	var layer: Node3D = _layer()
	var e: Engagement = _fight({"spearman": 2}, {"footman": 2})
	for soldier: BattleSim.Soldier in e.sim.soldiers:
		if soldier.team == 0:
			e.sim.set_stance(soldier, "defensive")
	layer.sync()
	var node: MultiMeshInstance3D = layer.get_node("Engagement%d/Units_0_spearman" % e.id)
	assert_true(node.multimesh.use_custom_data)
	assert_true(node.material_override is ShaderMaterial)
	if DisplayServer.get_name() != "headless":
		assert_almost_eq(node.multimesh.get_instance_custom_data(0).r, -1.05, 0.001)
	Settings.reduce_motion = true
	layer.sync()
	assert_true(node.material_override is StandardMaterial3D)

extends GutTest

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const PLOT: Vector3 = Vector3(-7.5, 2.2, 9.5)

var main: Node3D
var town: Town
var player: Player


class SwordTarget:
	extends StaticBody3D

	var damage_received: int = 0

	func receive_sword_hit(amount: int) -> void:
		damage_received += amount


func before_each() -> void:
	main = MAIN_SCENE.instantiate() as Node3D
	add_child_autofree(main)
	main.set_physics_process(false)
	town = main.get_node("Town") as Town
	town.progress.unlock_all()
	player = main.get_node("Player") as Player
	town.set_physics_process(false)
	player.set_physics_process(false)


func test_guard_leaves_and_returns_to_the_same_perimeter_post() -> void:
	var barracks: Barracks = _open_barracks()
	var guard: SoldierAgent = _recruit_foot(barracks).agent
	barracks.orders.issue(ArmyOrders.Order.DEFEND_PERIMETER)
	_advance(barracks, 1200)
	assert_true(guard.has_arrived())
	var post: Vector3 = guard.position
	var bandit: Bandit = town.spawn_test_bandit(post + Vector3.BACK * 4.0)
	await wait_physics_frames(2)

	_advance(barracks, 15)
	assert_true(guard.engaged)
	assert_gt(guard.position.distance_to(post), 0.5)
	assert_eq(guard.destination, post)
	_advance(barracks, 480)
	assert_true(bandit.combatant.health.is_dead())
	assert_false(guard.health.is_dead())
	assert_eq(barracks.orders.order, ArmyOrders.Order.DEFEND_PERIMETER)
	assert_true(guard.has_arrived())
	assert_eq(guard.position, post)


func test_dead_soldier_frees_slot_and_recruiting_spends_a_new_sword() -> void:
	var barracks: Barracks = _open_barracks()
	var recruit: SoldierView = _recruit_foot(barracks)
	var agent: SoldierAgent = recruit.agent
	agent.health.take_damage(25)
	var bandit: Bandit = town.spawn_test_bandit(agent.position + Vector3.FORWARD)
	await wait_physics_frames(2)

	_advance(barracks, 1)
	assert_true(agent.health.is_dead())
	assert_eq(barracks.roster.size(), 0)
	assert_null(barracks.get_node_or_null("Units/FootSoldier1"))
	assert_eq(town.sim.weapon_count(WeaponType.Kind.SWORD), 0)
	assert_eq(barracks.roster.recruit(ArmyRoster.Kind.FOOT), "Need 1 more sword in hub stock")
	bandit.combatant.health.take_damage(bandit.max_hp)

	var replacement: SoldierView = _recruit_foot(barracks)
	assert_ne(replacement.agent, agent)
	assert_eq(replacement.agent.health.hp, 30)
	assert_eq(barracks.roster.size(), 1)
	assert_eq(town.sim.weapon_count(WeaponType.Kind.SWORD), 0)
	await wait_physics_frames(1)


func test_leader_sword_hit_signal_damages_hostile_bodies() -> void:
	var hostile: SwordTarget = SwordTarget.new()
	hostile.add_to_group(&"damageable")
	hostile.add_to_group(&"hostile")
	add_child_autofree(hostile)
	var friendly: SwordTarget = SwordTarget.new()
	friendly.add_to_group(&"damageable")
	add_child_autofree(friendly)

	player.sword_hit.emit(hostile)
	player.sword_hit.emit(friendly)
	assert_eq(hostile.damage_received, 8)
	assert_eq(friendly.damage_received, 0)


func test_leader_is_down_for_five_seconds_then_respawns_at_the_hall() -> void:
	var health: Health = player.combatant.health
	assert_eq(health.hp, 50)
	var field: Vector3 = town.perimeter.gate_point(8.0)
	player.global_position = field
	town.spawn_test_bandit(field + Vector3.BACK)
	health.take_damage(45)
	await wait_physics_frames(2)
	town.advance_combat(CombatSim.STEP)
	assert_true(player.is_knocked_down)
	assert_eq(health.hp, 0)
	assert_false(player.try_draw_sword())
	var readout: Label = main.get_node("Hud/LeaderHP") as Label
	assert_eq(readout.text, "HP 0 / 50 · Knocked down")

	for tick: int in 299:
		player.advance_knockdown(CombatSim.STEP)
	assert_true(player.is_knocked_down)
	assert_eq(player.global_position, field)
	player.advance_knockdown(CombatSim.STEP)
	assert_false(player.is_knocked_down)
	assert_eq(health.hp, 50)
	assert_eq(player.global_position, town.hall.leader_respawn.global_position)
	assert_eq(readout.text, "HP 50 / 50")


func test_live_sword_swing_hits_bandit_and_dummy_and_bandit_falls_on_death() -> void:
	var field: Vector3 = town.perimeter.gate_point(7.0)
	player.global_position = field
	player.set_physics_process(true)
	var dummy: TrainingDummy = town.get_node("TrainingDummy") as TrainingDummy
	dummy.global_position = field + Vector3(1.35, 0.0, 0.65)
	var bandit: Bandit = town.spawn_test_bandit(field + Vector3(0.0, 0.0, 1.45))
	var health_bar: Sprite3D = bandit.get_node("CombatFeedback/HealthBar") as Sprite3D
	assert_false(health_bar.visible)

	assert_true(player.try_draw_sword())
	await wait_seconds(player.visual.sword.draw_seconds + 0.08)
	player.try_use()
	await wait_seconds(0.24)
	assert_eq(bandit.combatant.health.hp, 17, "The actual slash deals eight damage once")
	assert_true(health_bar.visible)
	var bar_texture: GradientTexture2D = health_bar.texture as GradientTexture2D
	assert_almost_eq(bar_texture.gradient.get_offset(1), 17.0 / 25.0, 0.001)
	assert_gt(dummy.dummy.rotation.length(), 0.01)

	var rig: Node3D = bandit.get_node("Visual/Rig") as Node3D
	bandit.combatant.health.take_damage(17)
	assert_false(bandit.is_in_group(&"damageable"))
	assert_false(health_bar.visible)
	await wait_seconds(0.27)
	assert_almost_eq(rig.rotation.z, PI * 0.5, 0.05)
	await wait_seconds(0.30)
	assert_false(is_instance_valid(bandit))
	assert_true(is_instance_valid(dummy))


func test_archer_fires_visible_tracer_without_advancing_into_melee() -> void:
	var barracks: Barracks = _open_barracks()
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.BOW, 1)
	assert_eq(barracks.roster.recruit(ArmyRoster.Kind.RANGED), "")
	var archer: SoldierView = barracks.get_node("Units/Ranged1") as SoldierView
	var firing_point: Vector3 = town.perimeter.gate_point(4.0)
	archer.agent.position = firing_point
	archer.sync(CombatSim.STEP)
	var bandit: Bandit = town.spawn_test_bandit(firing_point + Vector3.BACK * 11.0)
	await wait_physics_frames(2)

	town.advance_combat(CombatSim.STEP)
	assert_eq(archer.agent.health.hp, 20)
	assert_eq(archer.agent.position, firing_point)
	assert_eq(bandit.combatant.health.hp, 21)
	assert_not_null(archer.get_node_or_null("ArrowTracer"))


func test_bandit_ignores_even_a_worker_with_health() -> void:
	player.global_position = town.perimeter.gate_point(8.0)
	var worker: WorkerAgent = town.sim.workers[0]
	worker.health = Health.new(15)
	var point: Vector3 = worker.position + Vector3.BACK
	var bandit: Bandit = town.spawn_test_bandit(point)

	town.advance_combat(2.0)
	assert_false(bandit.combatant.engaged)
	assert_eq(bandit.combatant.position, point)
	assert_eq(worker.health.hp, 15)


func test_shipping_main_has_no_bandits_on_day_two() -> void:
	var clock: DayClock = main.get_node("DayClock") as DayClock
	assert_false(main.get("debug_spawn_bandits"))
	clock.advance(clock.day_length)
	assert_eq(clock.current_day, 2)
	assert_true(_bandits_in(town).is_empty())


func test_debug_main_places_three_bandits_outside_the_gate_once_on_day_two() -> void:
	var debug_main: Node3D = MAIN_SCENE.instantiate() as Node3D
	debug_main.set("debug_spawn_bandits", true)
	add_child_autofree(debug_main)
	debug_main.set_physics_process(false)
	var debug_town: Town = debug_main.get_node("Town") as Town
	var clock: DayClock = debug_main.get_node("DayClock") as DayClock
	assert_true(_bandits_in(debug_town).is_empty())
	clock.advance(clock.day_length)
	var bandits: Array[Bandit] = _bandits_in(debug_town)
	assert_eq(bandits.size(), 3)
	for bandit: Bandit in bandits:
		assert_false(debug_town.perimeter.is_inside_perimeter(bandit.global_position))
		assert_lt(bandit.global_position.distance_to(debug_town.perimeter.gate_point(0.0)), 6.0)
	clock.advance(clock.day_length)
	assert_eq(_bandits_in(debug_town), bandits)


func _open_barracks() -> Barracks:
	var barracks: Barracks = town.spawn_finished_building(BuildingRecipe.BARRACKS, PLOT, PI) as Barracks
	barracks.set_physics_process(false)
	town.sim.add_gold(100)
	return barracks


func _recruit_foot(barracks: Barracks) -> SoldierView:
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.SWORD, 1)
	assert_eq(barracks.roster.recruit(ArmyRoster.Kind.FOOT), "")
	return barracks.get_node("Units/FootSoldier1") as SoldierView


func _bandits_in(session_town: Town) -> Array[Bandit]:
	var result: Array[Bandit] = []
	for child: Node in session_town.get_children():
		if child is Bandit:
			result.append(child as Bandit)
	return result


func _advance(barracks: Barracks, ticks: int) -> void:
	for tick: int in ticks:
		town.advance_combat(CombatSim.STEP)
		barracks.advance(CombatSim.STEP)

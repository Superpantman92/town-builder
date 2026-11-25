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
	var bandit: Combatant = _add_hostile(post + Vector3.BACK * 4.0)
	await wait_physics_frames(2)

	_advance(barracks, 15)
	assert_true(guard.engaged)
	assert_gt(guard.position.distance_to(post), 0.5)
	assert_eq(guard.destination, post)
	_advance(barracks, 480)
	assert_true(bandit.health.is_dead())
	assert_false(guard.health.is_dead())
	assert_eq(barracks.orders.order, ArmyOrders.Order.DEFEND_PERIMETER)
	assert_true(guard.has_arrived())
	assert_eq(guard.position, post)


func test_dead_soldier_frees_slot_and_recruiting_spends_a_new_sword() -> void:
	var barracks: Barracks = _open_barracks()
	var recruit: SoldierView = _recruit_foot(barracks)
	var agent: SoldierAgent = recruit.agent
	agent.health.take_damage(25)
	var bandit: Combatant = _add_hostile(agent.position + Vector3.FORWARD)
	await wait_physics_frames(2)

	_advance(barracks, 1)
	assert_true(agent.health.is_dead())
	assert_eq(barracks.roster.size(), 0)
	assert_null(barracks.get_node_or_null("Units/FootSoldier1"))
	assert_eq(town.sim.weapon_count(WeaponType.Kind.SWORD), 0)
	assert_eq(barracks.roster.recruit(ArmyRoster.Kind.FOOT), "Need 1 more sword in hub stock")
	town.combat.remove_combatant(bandit)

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
	_add_hostile(field + Vector3.BACK)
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


func _open_barracks() -> Barracks:
	var barracks: Barracks = town.spawn_finished_building(BuildingRecipe.BARRACKS, PLOT, PI) as Barracks
	barracks.set_physics_process(false)
	town.sim.add_gold(100)
	return barracks


func _recruit_foot(barracks: Barracks) -> SoldierView:
	town.sim.deposit_weapons_at_hub(WeaponType.Kind.SWORD, 1)
	assert_eq(barracks.roster.recruit(ArmyRoster.Kind.FOOT), "")
	return barracks.get_node("Units/FootSoldier1") as SoldierView


func _add_hostile(point: Vector3) -> Combatant:
	var bandit: Combatant = Combatant.new(point, Combatant.Faction.HOSTILE, 25,
		CombatAttack.new(5, 1.2, 1.6, 10.0), 3.0)
	town.combat.add_combatant(bandit)
	return bandit


func _advance(barracks: Barracks, ticks: int) -> void:
	for tick: int in ticks:
		town.advance_combat(CombatSim.STEP)
		barracks.advance(CombatSim.STEP)

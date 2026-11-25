extends Node3D
## Drives the session clock and sets up the ground and mineable deposits.

const MINEABLE_ROCK: PackedScene = preload("res://scenes/props/mineable_rock.tscn")
const IRON_DEPOSIT: PackedScene = preload("res://scenes/props/iron_deposit.tscn")
## Two sit inside the palisade (`inner_radius` 17.25); the rest sit in the
## 17.25-32 m band that is clear of both the yard props and the decorative
## scatter (`clearing_radius` 32).
const MINEABLE_ROCK_POSITIONS: Array[Vector3] = [
	Vector3(11.0, 2.2, -10.0),
	Vector3(-10.0, 2.2, -11.0),
	Vector3(22.0, 2.2, 2.0),
	Vector3(-24.0, 2.2, -6.0),
	Vector3(6.0, 2.2, -27.0),
]
## A yard deposit and two more between the palisade and the decorative scatter.
const IRON_DEPOSIT_POSITIONS: Array[Vector3] = [
	Vector3(-13.6, 2.2, 2.4),
	Vector3(23.0, 2.2, -11.0),
	Vector3(-19.0, 2.2, 14.0),
]

@onready var island: MeshInstance3D = $Island
@onready var ground: StaticBody3D = $Ground
@onready var ground_shape: CollisionShape3D = $Ground/CollisionShape3D
@onready var day_clock: DayClock = $DayClock
@onready var player: Player = $Player
@onready var _leader_hp: Label = $Hud/LeaderHP
@onready var bank: BankOfLumbria = $BankPlaza/BankOfLumbria
@onready var caravan_route: CaravanRoute = $CaravanRoute
@onready var caravan_board: CaravanBoard = $Town/CaravanBoard


func _ready() -> void:
	var town: Town = $Town
	var hub: HubEconomy = town.sim
	bank.bind(hub)
	caravan_route.bind(hub, bank)
	caravan_board.bind(hub, bank, caravan_route.run)
	var health: Health = player.combatant.health
	health.changed.connect(_show_leader_hp.bind(health.max_hp))
	_show_leader_hp(health.hp, health.max_hp)
	ground.transform = island.transform
	ground_shape.shape = island.mesh.create_trimesh_shape()
	_spawn_mineable_rocks()
	for ore_position: Vector3 in IRON_DEPOSIT_POSITIONS:
		var deposit: MineableRock = IRON_DEPOSIT.instantiate() as MineableRock
		deposit.position = ore_position
		add_child(deposit)
	town.refresh_army_routes()


func _physics_process(delta: float) -> void:
	bank.advance(delta)
	day_clock.advance(delta)
	caravan_route.advance(delta)


func _show_leader_hp(hp: int, maximum: int) -> void:
	_leader_hp.text = "HP %d / %d" % [hp, maximum]
	if hp == 0:
		_leader_hp.text += " · Knocked down"


func _spawn_mineable_rocks() -> void:
	var town: Town = get_node_or_null("Town") as Town
	for rock_position: Vector3 in MINEABLE_ROCK_POSITIONS:
		var rock: MineableRock = MINEABLE_ROCK.instantiate() as MineableRock
		rock.position = rock_position
		add_child(rock)
		# #49: stonemasons mine the same rocks (inside ones only) in the sim.
		if town != null:
			town.bind_rock(rock)

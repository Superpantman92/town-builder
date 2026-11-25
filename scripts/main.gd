extends Node3D
## Drives the session clock, rival economy, and the town's road and raid encounters.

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

## In debug builds, place three test bandits outside the gate when day 2 starts.
@export var debug_spawn_bandits: bool = false
@export var start_fully_unlocked: bool = false
@export var rival_settings: RivalEconomySettings = RivalEconomySettings.new()
## Reproduces the market visit schedule when replaying a session with the same inputs.
@export var rival_trade_seed: int = 0

@onready var island: MeshInstance3D = $Island
@onready var ground: StaticBody3D = $Ground
@onready var ground_shape: CollisionShape3D = $Ground/CollisionShape3D
@onready var day_clock: DayClock = $DayClock
@onready var player: Player = $Player
@onready var town: Town = $Town
@onready var _leader_hp: Label = $Hud/LeaderHP
@onready var _unlock_toast: Label = $Hud/UnlockToast
@onready var _unlock_jingle: AudioStreamPlayer = $Hud/UnlockJingle
@onready var bank: BankOfLumbria = $BankPlaza/BankOfLumbria
@onready var caravan_route: CaravanRoute = $CaravanRoute
@onready var caravan_board: CaravanBoard = $Town/CaravanBoard
@onready var _build_board: BuildBoard = $Town/BuildBoard
@onready var _training_dummy: TrainingDummy = $Town/TrainingDummy
@onready var raids: RaidController = $Raids
@onready var _raid_beacon: RaidBeacon = $Raids/RaidBeacon
@onready var _raid_horn: AudioStreamPlayer = $Raids/WarningHorn
@onready var _forest: ScatteredProps = $ScatteredProps
@onready var _yard_dressing: YardDressing = $YardDressing
@onready var _rival_towns: Node3D = $RivalTowns
@onready var rival_economy: RivalEconomy = RivalEconomy.new(rival_settings, rival_trade_seed)

var _deposits: Array[MineableRock] = []
var _toast_fade: Tween


func _ready() -> void:
	var hub: HubEconomy = town.sim
	bank.bind(hub)
	rival_economy.bind_market(bank.market, bank.is_open)
	rival_economy.traded.connect(bank.show_rival_trade)
	day_clock.time_advanced.connect(rival_economy.advance)
	day_clock.day_changed.connect(rival_economy.finish_day.unbind(1))
	caravan_route.bind(hub, bank)
	caravan_board.bind(hub, bank, caravan_route.run)
	var health: Health = player.combatant.health
	health.changed.connect(_show_leader_hp.bind(health.max_hp))
	_show_leader_hp(health.hp, health.max_hp)
	if OS.is_debug_build() and debug_spawn_bandits:
		day_clock.day_changed.connect(_spawn_debug_bandits)
	ground.transform = island.transform
	ground_shape.shape = island.mesh.create_trimesh_shape()
	_spawn_mineable_rocks()
	_spawn_iron_cluster()
	town.refresh_army_routes()
	_yard_dressing.bind(town, island)
	var site_obstacles: Array[Rect2] = []
	for site: RivalTownSite in _rival_towns.get_children():
		site.bind(rival_economy.towns[site.site_index - 1])
		site_obstacles.append_array(site.walk_obstacles())
	raids.bind(town, caravan_route, island, _forest, site_obstacles)
	var walls: PerimeterWalls = town.perimeter
	_raid_beacon.global_transform = Transform3D(walls.global_basis,
		walls.to_global(walls.gate_center + Vector3(PerimeterWalls.GATE_POST_OFFSET, 2.66, 0.0)))
	raids.warning_started.connect(_raid_horn.play)
	raids.changed.connect(_show_raid_status)
	town.progress.stage_changed.connect(_apply_progress)
	town.bind_progress_clock(day_clock)
	if start_fully_unlocked:
		town.progress.unlock_all()
	else:
		_apply_progress(town.progress.stage)


func _physics_process(delta: float) -> void:
	bank.advance(delta)
	day_clock.advance(delta)
	caravan_route.advance(delta)
	raids.advance(delta, day_clock)


func _show_leader_hp(hp: int, maximum: int) -> void:
	_leader_hp.text = "HP %d / %d" % [hp, maximum]
	if hp == 0:
		_leader_hp.text += " · Knocked down"


func _show_raid_status() -> void:
	_raid_beacon.set_active(raids.warning_active or raids.remaining > 0)
	town.hall.show_raid_status(raids.warning_active, raids.repelled, raids.remaining)


func _apply_progress(stage: TownProgress.Stage) -> void:
	var progress: TownProgress = town.progress
	var trade: bool = progress.has_reached(TownProgress.Stage.TRADE)
	var defence: bool = progress.has_reached(TownProgress.Stage.DEFENCE)
	_set_available(caravan_board, trade)
	caravan_route.visible = trade
	bank.set_trade_availability(trade, progress.fully_unlocked, day_clock.current_day)
	_set_available(_training_dummy, defence)
	town.rally_point.visible = defence
	town.attack_flag.visible = defence
	for deposit: MineableRock in _deposits:
		var mining_stage: TownProgress.Stage = (TownProgress.Stage.WORKSHOP if deposit.yields_stone()
			else TownProgress.Stage.IRON)
		deposit.mining_enabled = progress.has_reached(mining_stage)
	if defence:
		raids.enable_scheduling(day_clock)
	if stage != TownProgress.Stage.SETTLEMENT and not progress.fully_unlocked:
		_announce_unlock(stage)


func _set_available(prop: Node3D, available: bool) -> void:
	prop.visible = available
	prop.set_deferred("process_mode", Node.PROCESS_MODE_INHERIT if available else Node.PROCESS_MODE_DISABLED)


func _announce_unlock(stage: TownProgress.Stage) -> void:
	var unlock: Dictionary = TownProgress.STAGES[stage]
	_unlock_toast.text = unlock["toast"]
	_unlock_toast.modulate.a = 1.0
	_unlock_toast.show()
	_unlock_jingle.play()
	if _toast_fade != null:
		_toast_fade.kill()
	_toast_fade = create_tween()
	_toast_fade.tween_property(_unlock_toast, "modulate:a", 0.0, 0.5).set_delay(2.5)
	_toast_fade.tween_callback(_unlock_toast.hide)
	for recipe_id: StringName in unlock.get("recipes", []):
		_bounce(_build_board.control_for(recipe_id))
	if stage == TownProgress.Stage.TRADE:
		_bounce(caravan_board)
	elif stage == TownProgress.Stage.DEFENCE:
		_bounce(_training_dummy.dummy)


func _bounce(prop: Node3D) -> void:
	var height: float = prop.position.y
	var bounce: Tween = prop.create_tween().set_trans(Tween.TRANS_SINE)
	bounce.tween_property(prop, "position:y", height + 0.14, 0.16).set_ease(Tween.EASE_OUT)
	bounce.tween_property(prop, "position:y", height, 0.22).set_ease(Tween.EASE_IN)


func _spawn_debug_bandits(day: int) -> void:
	if day != 2:
		return
	var field: Vector3 = town.perimeter.gate_point(5.0)
	var right: Vector3 = town.perimeter.global_basis.x
	for offset: float in [-1.8, 0.0, 1.8]:
		town.spawn_test_bandit(field + right * offset)


func _spawn_mineable_rocks() -> void:
	for rock_position: Vector3 in MINEABLE_ROCK_POSITIONS:
		var rock: MineableRock = MINEABLE_ROCK.instantiate() as MineableRock
		rock.position = rock_position
		add_child(rock)
		_deposits.append(rock)
		# #49: stonemasons mine the same rocks (inside ones only) in the sim.
		town.bind_rock(rock)


func _spawn_iron_cluster() -> void:
	# Along the west wall, clear of worker routes to the yard tree and log pile.
	_spawn_iron_rock(Vector3(-15.1, 2.2, 1.3), -0.38, 1.04)
	_spawn_iron_rock(Vector3(-13.25, 2.2, 2.0), 0.55, 0.94)
	_spawn_iron_rock(Vector3(-14.7, 2.2, 3.4), 0.15, 0.98)


func _spawn_iron_rock(ore_position: Vector3, yaw: float, size: float) -> void:
	var deposit: MineableRock = IRON_DEPOSIT.instantiate() as MineableRock
	deposit.position = ore_position
	deposit.rotation.y = yaw
	deposit.scale = Vector3.ONE * size
	add_child(deposit)
	_deposits.append(deposit)

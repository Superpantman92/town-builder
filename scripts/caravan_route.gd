class_name CaravanRoute
extends Path3D
## The pad is just inside the gate. The curve merges onto the +Z gate
## centerline before the posts and follows BankRoad into the south plaza.

const WHEEL_RADIUS: float = 0.36

@export_range(1, 200, 1, "or_greater") var cargo_cap: int = CaravanRun.DEFAULT_CARGO_CAP
@export_range(0.1, 120.0, 0.1, "or_greater", "suffix:s") var leg_seconds: float = CaravanRun.DEFAULT_LEG_SECONDS

@onready var follower: PathFollow3D = $WagonFollow
@onready var cart: Node3D = $WagonFollow/CaravanCart
@onready var _wheels: Node3D = $WagonFollow/CaravanCart/Wheels

var run: CaravanRun
var raid_target: Combatant
var _bank: BankOfLumbria


func bind(hub: HubEconomy, bank: BankOfLumbria) -> void:
	_bank = bank
	run = CaravanRun.new(hub, bank.market, cargo_cap, leg_seconds)
	run.cargo_sold.connect(bank.refresh_prices)
	run.changed.connect(_move_cart)
	raid_target = Combatant.new(follower.global_position, Combatant.Faction.TOWN, 1)
	raid_target.health.died.connect(run.lose_cargo_to_raid)
	_move_cart()


func advance(delta: float) -> void:
	if run.leg == CaravanRun.Leg.IDLE:
		return
	run.advance(delta, _bank.is_open())
	_move_cart()


func _move_cart() -> void:
	follower.progress_ratio = run.route_progress
	raid_target.position = follower.global_position
	if run.caravan_vulnerable:
		raid_target.health.restore_full()
	cart.rotation.y = PI if run.leg == CaravanRun.Leg.RETURNING else 0.0
	if run.leg != CaravanRun.Leg.IDLE:
		var distance: float = follower.progress
		if run.leg == CaravanRun.Leg.RETURNING:
			distance = 2.0 * curve.get_baked_length() - distance
		for wheel: Node3D in _wheels.get_children():
			wheel.rotation.x = fmod(-distance / WHEEL_RADIUS, TAU)

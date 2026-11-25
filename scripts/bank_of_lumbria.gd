class_name BankOfLumbria
extends Node3D
## Neutral landmark at Main/BankPlaza. Its road and placement belong to the map.

signal prices_changed()

const MAP_CENTRE: Vector3 = LumbriaMap.BANK_POSITION
const OPENING_DAY: int = 2
const GOOD_NAMES: Dictionary[StringName, String] = {
	BankMarket.PLANKS: "plank",
	BankMarket.SLABS: "slab",
	BankMarket.INGOTS: "iron ingot",
}
const CARRIED_GOODS: Dictionary[Player.Carried, StringName] = {
	Player.Carried.PLANK: BankMarket.PLANKS,
	Player.Carried.SLAB: BankMarket.SLABS,
	Player.Carried.INGOT: BankMarket.INGOTS,
}
const DROPPED_LOG_SCENE: PackedScene = preload("res://scenes/props/dropped_log.tscn")
const INGOT_SCENE: PackedScene = preload("res://scenes/props/iron_ingot.tscn")

@export_range(0.0, 1.0, 0.01) var spread: float = BankMarket.SPREAD
@export_range(1, 200, 1, "or_greater") var stock_cap: int = BankMarket.STOCK_CAP
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var drift_seconds: float = BankMarket.DRIFT_SECONDS

@onready var counter: BankControl = $Counter
@onready var price_board_label: Label3D = $PriceBoard/Prices
@onready var last_trade_label: Label3D = $PriceBoard/LastTrade
@onready var market: BankMarket = BankMarket.new(stock_cap, drift_seconds, spread)

@onready var _status: Label3D = $StatusSign/Label
@onready var _shutter: Node3D = $TellerShutter
@onready var _door: Node3D = $Door
@onready var _door_blocker: CollisionShape3D = $Door/Collision
@onready var _door_control: BankControl = $DoorControl
@onready var _pickup_point: Marker3D = $PurchasePickup

var _open: bool = false
var _trade_available: bool = true
var _opens_on_fixed_day: bool = true
var _economy: HubEconomy
var _pickup: Node3D


func bind(economy: HubEconomy) -> void:
	_economy = economy


func is_open() -> bool:
	return _open


func interactions_available() -> bool:
	return _trade_available


func set_trade_availability(available: bool, use_opening_day: bool, day: int) -> void:
	if available == _trade_available and use_opening_day == _opens_on_fixed_day:
		return
	_trade_available = available
	_opens_on_fixed_day = use_opening_day
	_show_availability(day)


func show_day(day: int) -> void:
	if _should_open(day) != _open:
		_show_availability(day)


func _should_open(day: int) -> bool:
	return _trade_available and (not _opens_on_fixed_day or day >= OPENING_DAY)


func _show_availability(day: int) -> void:
	_open = _should_open(day)
	_shutter.visible = not _open
	_door.visible = not _open
	_door_blocker.set_deferred("disabled", _open)
	_door_control.set_deferred("collision_layer", CarryItem.LAYER if _trade_available and not _open else 0)
	var closed_status: String = ("CLOSED · OPENS DAY %d" % OPENING_DAY if _opens_on_fixed_day
		else "CLOSED · OPENS WHEN TRADE UNLOCKS")
	_status.text = "OPEN" if _open else closed_status
	_status.modulate = Color(0.66, 1.0, 0.76) if _open else Color(1.0, 0.76, 0.5)
	refresh_prices()


func advance(delta: float) -> void:
	if is_open() and market.advance(delta):
		refresh_prices()


func sell_rejection(player: Player) -> String:
	if not is_open():
		return "Closed — " + _opening_message().to_lower()
	if _economy == null:
		return "Trading unavailable"
	if not player.is_carrying():
		return "Carry a plank, slab, or iron ingot to sell"
	var good: StringName = CARRIED_GOODS.get(player.carried, &"")
	if good.is_empty():
		return "Only planks, slabs, and iron ingots can be sold"
	if not market.can_sell(good):
		return "Bank stock full for this item"
	return ""


func buy_rejection(player: Player, good: StringName) -> String:
	if not is_open():
		return "Closed — " + _opening_message().to_lower()
	if _economy == null or not GOOD_NAMES.has(good):
		return "Trading unavailable"
	if not CarryItem.can_pick_up(player):
		return "Hands full"
	if market.stock_of(good) == 0:
		return "Sold out"
	if is_instance_valid(_pickup) and not _pickup.is_queued_for_deletion():
		return "Collect the counter pickup"
	if _economy.hub_gold < market.quote_buy(good):
		return "Short gold (%d in treasury)" % _economy.hub_gold
	return ""


func sell(player: Player) -> int:
	if not sell_rejection(player).is_empty():
		return 0
	var good: StringName = CARRIED_GOODS[player.carried]
	var gold: int = market.sell(good)
	match player.carried:
		Player.Carried.PLANK:
			player.drop_plank()
		Player.Carried.SLAB:
			player.drop_slab()
		Player.Carried.INGOT:
			player.drop_ingot()
	refresh_prices()
	_economy.add_gold(gold)
	return gold


func buy(player: Player, good: StringName) -> void:
	if not buy_rejection(player, good).is_empty():
		return
	# The checks above cover both stocks. Finish the inventory update and reserve
	# the pickup spot before notifying any treasury listeners.
	var price: int = market.quote_buy(good)
	market.buy(good)
	_pickup = _make_pickup(good)
	refresh_prices()
	_economy.try_take_gold(price)
	_pickup_point.add_child(_pickup)


func _make_pickup(good: StringName) -> Node3D:
	if good == BankMarket.INGOTS:
		return INGOT_SCENE.instantiate() as IronPickup
	var pickup: DroppedLog = DROPPED_LOG_SCENE.instantiate() as DroppedLog
	pickup.plank = good == BankMarket.PLANKS
	pickup.slab = good == BankMarket.SLABS
	return pickup


func show_rival_trade(town: RivalTown, good: StringName, amount: int, sold: bool) -> void:
	var item: String = GOOD_NAMES[good] if amount == 1 else GOOD_NAMES[good] + "s"
	last_trade_label.text = "Last trade: %s %s %d %s" % [
		town.name, "sold" if sold else "bought", amount, item,
	]
	refresh_prices()


func refresh_prices() -> void:
	last_trade_label.visible = is_open()
	if not is_open():
		price_board_label.text = _opening_message()
	else:
		var lines: PackedStringArray = ["Stock  ·  Sell / Buy"]
		for good: StringName in GOOD_NAMES:
			lines.append("%s  %d  ·  %d / %d" % [String(good).capitalize(),
				market.stock_of(good), market.quote_sell(good), market.quote_buy(good)])
		price_board_label.text = "\n".join(lines)
	prices_changed.emit()


func _opening_message() -> String:
	return "Opens on day %d" % OPENING_DAY if _opens_on_fixed_day else "Opens when Trade unlocks"

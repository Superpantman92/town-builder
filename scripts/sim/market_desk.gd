class_name MarketDesk
extends RefCounted
## Issue #232: the one player-facing Market. Every resource has a Sell price
## and a Buy price for a lot of 10. Underneath, buying fills from the lords'
## standing asks (goods arrive by caravan) and then the Bank; selling pays
## instantly at half the going rate (never below the Bank's floor). Prices
## move with the order book: plenty makes a resource cheap, shortage dear.
##
## Players only see this desk and lord notifications; the order book, Bank
## and trade board stay underneath as the richer sim.

const RESOURCES: Array[String] = ["wood", "stone", "iron", "grain"]

## The three plain lines used by the tutorial, How to Play and encyclopedia.
const EXPLAIN: Array[String] = [
	"Open the Market and press Sell 10 to turn spare goods into gold at once.",
	"Press Buy 10 to spend gold; the goods arrive by cart from a lord's town.",
	"Prices move: plenty makes a resource cheap, shortage makes it dear.",
]


static func config() -> Dictionary:
	return (Defs.econ("market") as Dictionary).get("desk", {}) as Dictionary


## Units per Sell / Buy button.
static func lot() -> int:
	return maxi(1, int(config().get("lot", 10)))


## Share of the going rate the desk pays when you sell (0.5 = half).
static func sell_share() -> float:
	return clampf(float(config().get("sell_share", 0.5)), 0.0, 1.0)


## Whole gold paid for selling `units` of `resource` now.
static func sell_gold(resource: String, units: float) -> int:
	if not RESOURCES.has(resource) or units < 1.0:
		return 0
	var going: float = floorf(units) * Game.order_book.unit_gold(resource) * sell_share()
	return maxi(Bank.sell_gain(resource, units), int(floorf(going + 0.000001)))


## Whole gold that buying `units` would cost `buyer_id` now, or -1 when the
## market cannot supply that many (store full, nothing for sale).
static func buy_cost(buyer_id: String, resource: String, units: float) -> int:
	var buyer: Town = Game.town(buyer_id)
	if buyer == null or not RESOURCES.has(resource) or units < 1.0:
		return -1
	var remaining: int = int(floorf(units))
	var rows: Array[Dictionary] = Game.order_book.book(resource)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["ratio"]) != int(b["ratio"]):
			return int(a["ratio"]) > int(b["ratio"])
		if int(a["available"]) != int(b["available"]):
			return int(a["available"]) > int(b["available"])
		return String(a["town_id"]) < String(b["town_id"]))
	var cost: int = 0
	for row: Dictionary in rows:
		if remaining < 1:
			break
		var seller_id: String = String(row["town_id"])
		if seller_id == buyer_id or Game.trade_roads.ship_block_reason(seller_id, buyer_id) != "":
			continue
		var ratio: int = maxi(1, int(row["ratio"]))
		var qty: int = mini(remaining, int(row["available"]))
		if qty < 1:
			continue
		cost += int(ceili(float(qty) / float(ratio)))
		remaining -= qty
	if remaining > 0:
		cost += maxi(1, int(ceili(float(remaining) * Bank.fallback_sell_gold_per_unit() - 0.000001)))
	return cost


## "" when `t` can sell one lot of `resource`, else a short reason.
static func sell_block_reason(t: Town, resource: String) -> String:
	if t == null:
		return "No town"
	if not RESOURCES.has(resource):
		return "Not sold here"
	if float(t.stock.get(resource, 0.0)) < float(lot()):
		return "You need %d %s" % [lot(), resource.capitalize()]
	return ""


## "" when `t` can buy one lot of `resource`, else a short reason.
static func buy_block_reason(t: Town, resource: String) -> String:
	if t == null:
		return "No town"
	if not RESOURCES.has(resource):
		return "Not sold here"
	if OrderBook.room(t, resource) < float(lot()):
		return "Storage full"
	var cost: int = buy_cost(t.id, resource, float(lot()))
	if cost < 0:
		return "None for sale"
	if Treasury.gold(t) < cost:
		return "Need %s" % Currency.format(cost)
	return ""

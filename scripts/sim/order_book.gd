class_name OrderBook
extends RefCounted
## Market v3 global order book (docs/REDESIGN_ECONOMY_SLOTS.md section 16).
##
## Every town keeps one standing ASK per produced resource: N units for 1 gold.
## N is clamped to 1..5 (default 3). A town only sells stock above its reserve:
## max(50, 25% of the storage cap) by default, and grain also keeps two minutes
## of upkeep. The cheapest available ask (highest N = lowest gold per unit)
## sets the market rate. Buyers fill from the cheapest seller first; the Bank
## is the matchmaker and only steps in with its expensive fallback when the
## book has no supply and the buyer allows any price.
##
## Game owns one OrderBook (`Game.order_book`) and exposes set_ask / ask_of /
## market_rate / buy_resource. This class keeps the ask table and the fill
## maths; it never keeps a clock of its own.

const RESOURCES: Array[String] = ["wood", "stone", "iron", "grain"]

## One fill on the standing-ask book (also the Bank fallback, with seller "").
## Playtest telemetry (tools/playtest_runner.gd) and the UI can listen to it.
signal trade_filled(buyer_id: String, seller_id: String, resource: String, units: int, gold: int, bank: bool)

## "town_id|resource" -> {town_id, resource, ratio, reserve, updated_at}.
## reserve == -1 means the automatic max(50, 25% cap, grain upkeep) reserve.
var asks: Dictionary = {}


func reset() -> void:
	asks.clear()


static func config() -> Dictionary:
	return (Defs.econ("order_book") as Dictionary)


static func default_ratio() -> int:
	return maxi(1, int(config().get("default_ratio", 3)))


static func ratio_min() -> int:
	return maxi(1, int(config().get("ratio_min", 1)))


static func ratio_max() -> int:
	return maxi(ratio_min(), int(config().get("ratio_max", 5)))


## N:1 ask ratio, clamped to the 1..5 integer band.
static func clamp_ratio(ratio: int) -> int:
	return clampi(int(ratio), ratio_min(), ratio_max())


func _key(town_id: String, resource: String) -> String:
	return "%s|%s" % [town_id, resource]


## Creates the default 3:1 ask for every resource the first time a town is
## queried. Existing player/AI choices are never overwritten.
func ensure_town(town_id: String) -> void:
	if Game.town(town_id) == null:
		return
	for r: String in RESOURCES:
		var k: String = _key(town_id, r)
		if asks.has(k):
			continue
		asks[k] = {
			"town_id": town_id,
			"resource": r,
			"ratio": default_ratio(),
			"reserve": -1,
			"updated_at": Game.clock,
		}


## Default reserve: max(50, 25% of the storage cap); grain also keeps two
## minutes of the town's current upkeep. This is the player's rule and the
## AI's buy target; AI grain *asks* use `ai_grain_reserve` instead (below) so
## their granaries can actually sell to each other.
static func default_reserve(t: Town, resource: String) -> int:
	if t == null:
		return 0
	var cfg: Dictionary = config()
	var reserve: float = float(cfg.get("reserve_base", 50.0))
	var cap: float = Economy.cap(t, resource)
	if not is_inf(cap):
		reserve = maxf(reserve, cap * float(cfg.get("reserve_cap_share", 0.25)))
	if resource == "grain":
		var minutes: float = float(cfg.get("grain_reserve_upkeep_minutes", 2.0))
		reserve = maxf(reserve, ceilf(Economy.upkeep(t) * minutes))
	return int(floorf(reserve))


## AI-only grain ask buffer. The player's 2-minute reserve plus the 25% cap
## kept almost every AI granary dry (163 dry of 266 sampled grain asks in
## Round 3), so an AI town now lists grain above this smaller buffer. Buyers
## keep the `default_reserve` target, so surplus and demand meet on the book.
static func ai_grain_reserve(t: Town) -> int:
	if t == null:
		return 0
	var cfg: Dictionary = config()
	var reserve: float = float(cfg.get("ai_grain_reserve", 30.0))
	reserve = maxf(reserve, ceilf(Economy.upkeep(t) * float(cfg.get("ai_grain_reserve_upkeep_minutes", 0.75))))
	return int(floorf(reserve))


## A sensible ask for a town's current surplus: a big pile is sold cheaply
## (4:1 or 5:1), a shortage is priced high (1:1 or 2:1), else 3:1. `reserve`
## overrides the default reserve (AI towns use their smaller buffer so the
## ask price matches the stock they are actually willing to sell).
static func suggested_ratio(t: Town, resource: String, reserve: int = -1) -> int:
	if t == null:
		return default_ratio()
	var cfg: Dictionary = config()
	var keep: float
	if reserve >= 0:
		keep = float(reserve)
	elif resource == "grain" and t.owner != Game.PLAYER_TOWN:
		keep = float(ai_grain_reserve(t))
	else:
		keep = float(default_reserve(t, resource))
	var surplus: float = maxf(0.0, float(t.stock.get(resource, 0.0)) - keep)
	if surplus >= float(cfg.get("ai_big_surplus", 200.0)):
		return 5
	if surplus >= float(cfg.get("ai_medium_surplus", 100.0)):
		return 4
	if surplus <= 0.0:
		return 1
	if surplus < float(cfg.get("ai_small_surplus", 40.0)):
		return 2
	return default_ratio()


## Sets a town's standing ask. `reserve` < 0 restores the automatic reserve;
## a value >= 0 is kept even when it is above the default.
func set_ask(town_id: String, resource: String, ratio: int, reserve: int = -1) -> Dictionary:
	var t: Town = Game.town(town_id)
	if t == null or not RESOURCES.has(resource):
		return {}
	ensure_town(town_id)
	var k: String = _key(town_id, resource)
	var row: Dictionary = asks[k]
	row["ratio"] = clamp_ratio(ratio)
	row["reserve"] = -1 if int(reserve) < 0 else maxi(0, int(reserve))
	row["updated_at"] = Game.clock
	asks[k] = row
	return ask_of(town_id, resource)


## The live ask for one town and resource, including the effective reserve and
## the units above it. Empty when the town/resource is unknown.
func ask_of(town_id: String, resource: String) -> Dictionary:
	var t: Town = Game.town(town_id)
	if t == null or not RESOURCES.has(resource):
		return {}
	ensure_town(town_id)
	var row: Dictionary = asks.get(_key(town_id, resource), {})
	if row.is_empty():
		return {}
	var auto_reserve: int = default_reserve(t, resource)
	var explicit: int = int(row.get("reserve", -1))
	if resource == "grain" and t.owner != Game.PLAYER_TOWN and explicit < 0:
		auto_reserve = ai_grain_reserve(t)
	var reserve: int = explicit if explicit >= 0 else auto_reserve
	var stock: float = float(t.stock.get(resource, 0.0))
	return {
		"town_id": town_id,
		"resource": resource,
		"ratio": clamp_ratio(int(row.get("ratio", default_ratio()))),
		"reserve": reserve,
		"automatic_reserve": explicit < 0,
		"default_reserve": auto_reserve,
		"stock": stock,
		"available": maxi(0, int(floorf(stock - float(reserve)))),
		"updated_at": float(row.get("updated_at", 0.0)),
	}


## Every ask for `resource` that currently has at least one unit above reserve.
func book(resource: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not RESOURCES.has(resource):
		return out
	for id: String in Game.town_order:
		var row: Dictionary = ask_of(id, resource)
		if not row.is_empty() and int(row["available"]) >= 1:
			out.append(row)
	return out


## Cheapest ask with stock: highest N, then the larger available pile, then
## the lower town id. `ratio` is 0 and the seller empty when the book is dry.
func market_rate(resource: String) -> Dictionary:
	var best: Dictionary = {}
	for row: Dictionary in book(resource):
		if best.is_empty():
			best = row
			continue
		var ratio: int = int(row["ratio"])
		var best_ratio: int = int(best["ratio"])
		if ratio > best_ratio:
			best = row
		elif ratio == best_ratio:
			var avail: int = int(row["available"])
			var best_avail: int = int(best["available"])
			if avail > best_avail or (avail == best_avail and String(row["town_id"]) < String(best["town_id"])):
				best = row
	if best.is_empty():
		return {
			"resource": resource,
			"ratio": 0,
			"seller_town_id": "",
			"seller_name": "",
			"available": 0,
			"reserve": 0,
		}
	var seller: Town = Game.town(String(best["town_id"]))
	return {
		"resource": resource,
		"ratio": int(best["ratio"]),
		"seller_town_id": String(best["town_id"]),
		"seller_name": seller.display_name if seller != null else String(best["town_id"]),
		"available": int(best["available"]),
		"reserve": int(best["reserve"]),
	}


## Gold value of `units` at the current market rate. With no available ask,
## the default 3:1 rate is used so a trade still has a stable value.
func value(resource: String, units: float) -> float:
	var ratio: int = int(market_rate(resource)["ratio"])
	if ratio <= 0:
		ratio = default_ratio()
	return maxf(0.0, units) / float(maxi(1, ratio))


## Gold per unit at the current market rate (default 3:1 when the book is dry).
func unit_gold(resource: String) -> float:
	var ratio: int = int(market_rate(resource)["ratio"])
	if ratio <= 0:
		ratio = default_ratio()
	return 1.0 / float(maxi(1, ratio))


## Units a buyer may still fit into its store.
static func room(t: Town, resource: String) -> float:
	if t == null:
		return 0.0
	var cap: float = Economy.cap(t, resource)
	if is_inf(cap):
		return INF
	# Issue #202: goods already on the road count against the store.
	return maxf(0.0, cap - float(t.stock.get(resource, 0.0)) - float(Game.trade_roads.incoming(t.id, resource)))


## Buys `amount` from the cheapest standing asks. `max_ratio_bid` is the
## buyer's limit L: a seller at N:1 is accepted while N >= L (because
## 1/N <= 1/L). 0 or less means any price and also allows the Bank's 1.5g/unit
## fallback once the book is empty.
##
## Fills are whole units and whole gold: each seller fill costs
## ceil(units / N) gold. Returns {bought, gold_spent, fills:[...]}.
func buy(buyer_id: String, resource: String, amount: float, max_ratio_bid: int) -> Dictionary:
	var result: Dictionary = {"bought": 0, "gold_spent": 0, "fills": []}
	var buyer: Town = Game.town(buyer_id)
	if buyer == null or not RESOURCES.has(resource) or amount < 1.0:
		return result
	var remaining: int = int(floorf(amount))
	var room_left: float = room(buyer, resource)
	if not is_inf(room_left):
		remaining = mini(remaining, int(floorf(room_left)))
	if remaining < 1:
		return result
	var bid: int = int(max_ratio_bid)
	var any_price: bool = bid <= 0
	if not any_price:
		bid = clampi(bid, ratio_min(), ratio_max())
	var rows: Array[Dictionary] = book(resource)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["ratio"]) != int(b["ratio"]):
			return int(a["ratio"]) > int(b["ratio"])
		if int(a["available"]) != int(b["available"]):
			return int(a["available"]) > int(b["available"])
		return String(a["town_id"]) < String(b["town_id"]))
	var gold_left: int = Treasury.gold(buyer)
	for row: Dictionary in rows:
		if remaining < 1:
			break
		var seller_id: String = String(row["town_id"])
		if seller_id == buyer_id:
			continue
		var ratio: int = int(row["ratio"])
		if not any_price and ratio < bid:
			continue
		var seller: Town = Game.town(seller_id)
		if seller == null:
			continue
		# Issue #202: no fills across an embargo or without an open road.
		if Game.trade_roads.ship_block_reason(seller_id, buyer_id) != "":
			Game.trade_roads.bump("skipped_embargo")
			continue
		var qty: int = mini(remaining, int(row["available"]))
		if not is_inf(room_left):
			qty = mini(qty, int(floorf(room_left)))
		if qty < 1:
			continue
		var cost: int = int(ceili(float(qty) / float(ratio)))
		if cost > gold_left:
			qty = mini(qty, gold_left * ratio)
			while qty > 0 and int(ceili(float(qty) / float(ratio))) > gold_left:
				qty -= 1
			cost = int(ceili(float(qty) / float(ratio))) if qty > 0 else 0
		if qty < 1 or cost <= 0:
			continue
		seller.stock[resource] = float(seller.stock.get(resource, 0.0)) - float(qty)
		# Issue #202: the goods travel by caravan; the gold moves now.
		Game.trade_roads.ship(seller_id, buyer_id, resource, qty, cost)
		Treasury.pay(buyer, cost)
		Treasury.add(seller, cost)
		gold_left -= cost
		remaining -= qty
		room_left -= float(qty)
		var fill: Dictionary = {
			"seller_town_id": seller_id,
			"seller_name": seller.display_name,
			"ratio": ratio,
			"units": qty,
			"gold": cost,
			"bank": false,
		}
		(result["fills"] as Array).append(fill)
		result["bought"] = int(result["bought"]) + qty
		result["gold_spent"] = int(result["gold_spent"]) + cost
		trade_filled.emit(buyer_id, seller_id, resource, qty, cost, false)
		if buyer.owner == Game.PLAYER_TOWN:
			Game.log_event("Bank matched: bought %d %s from %s for %s (caravan on the road)" % [
				qty, resource, seller.display_name, Currency.format(cost)])
		Game.resources_changed.emit(seller_id)
	# The Bank only sells when the buyer asked for any price. It is deliberately
	# bad: 1.5g per unit, the whole total rounded up.
	if remaining > 0 and any_price:
		var price: float = Bank.fallback_sell_gold_per_unit()
		var qty: int = remaining
		if not is_inf(room_left):
			qty = mini(qty, int(floorf(room_left)))
		var budget_units: int = int(floorf(float(gold_left) / price))
		qty = mini(qty, budget_units)
		while qty > 0 and int(ceili(float(qty) * price)) > gold_left:
			qty -= 1
		if qty > 0:
			var cost: int = maxi(1, int(ceili(float(qty) * price)))
			if Treasury.pay(buyer, cost):
				buyer.stock[resource] = float(buyer.stock.get(resource, 0.0)) + float(qty)
				var fill: Dictionary = {
					"seller_town_id": "",
					"seller_name": "the Bank",
					"ratio": 0,
					"units": qty,
					"gold": cost,
					"bank": true,
				}
				(result["fills"] as Array).append(fill)
				result["bought"] = int(result["bought"]) + qty
				result["gold_spent"] = int(result["gold_spent"]) + cost
				trade_filled.emit(buyer_id, "", resource, qty, cost, true)
				if buyer.owner == Game.PLAYER_TOWN:
					Game.log_event("Bank sold: bought %d %s for %s" % [qty, resource, Currency.format(cost)])
	Game.resources_changed.emit(buyer_id)
	return result
